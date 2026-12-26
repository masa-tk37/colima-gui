import ColimaCore
import ColimaProcess
import Foundation

public struct TerminalShellLauncher: TerminalLauncher {
  private static let terminalIdentifier = "com.apple.Terminal"
  private static let ghosttyIdentifier = "com.mitchellh.ghostty"

  /// Values reach AppleScript as `argv` items, never as source. Ghostty hands `command` to a shell, so the command
  /// arrives already quoted for one.
  private static let ghosttyScript = [
    "on run argv",
    "set limaHome to item 1 of argv",
    "set shellCommand to item 2 of argv",
    "tell application id \"\(ghosttyIdentifier)\"",
    "set cfg to new surface configuration from {command:shellCommand, environment variables:{\"LIMA_HOME=\" & limaHome}}",
    "new window with configuration cfg",
    "end tell",
    "end run",
  ]

  private let locateApplication: @Sendable (String) -> URL?
  private let invocation: LimaInvocation
  private let sshInvocation: ColimaSSHInvocation
  private let runner: ProcessRunner
  private let openPath: String
  private let osascriptPath: String
  private let temporaryDirectory: URL

  public init(locateApplication: @escaping @Sendable (String) -> URL?) {
    self.init(
      locateApplication: locateApplication,
      invocation: LimaInvocation(),
      sshInvocation: ColimaSSHInvocation(),
      runner: ProcessRunner(),
      openPath: "/usr/bin/open",
      osascriptPath: "/usr/bin/osascript",
      temporaryDirectory: FileManager.default.temporaryDirectory
    )
  }

  init(
    locateApplication: @escaping @Sendable (String) -> URL?, invocation: LimaInvocation,
    sshInvocation: ColimaSSHInvocation, runner: ProcessRunner, openPath: String,
    osascriptPath: String, temporaryDirectory: URL
  ) {
    self.locateApplication = locateApplication
    self.invocation = invocation
    self.sshInvocation = sshInvocation
    self.runner = runner
    self.openPath = openPath
    self.osascriptPath = osascriptPath
    self.temporaryDirectory = temporaryDirectory
  }

  public func availability(of choice: TerminalChoice) async -> TerminalAvailability {
    switch choice {
    case .terminal:
      locateApplication(Self.terminalIdentifier) == nil ? .notFound : .available
    case .ghostty:
      locateApplication(Self.ghosttyIdentifier) == nil ? .notFound : .available
    case .custom(let app):
      FileManager.default.fileExists(atPath: app.path) ? .available : .notFound
    }
  }

  public func application(at url: URL) async -> CustomTerminalApp? {
    guard url.pathExtension.lowercased() == "app",
      let bundle = Bundle(url: url),
      let identifier = bundle.bundleIdentifier, !identifier.isEmpty,
      bundle.object(forInfoDictionaryKey: "CFBundlePackageType") as? String == "APPL"
    else { return nil }

    let displayName =
      [
        bundle.object(forInfoDictionaryKey: "CFBundleDisplayName"),
        bundle.object(forInfoDictionaryKey: "CFBundleName"),
      ]
      .compactMap { $0 as? String }
      .first { !$0.isEmpty }
      ?? url.deletingPathExtension().lastPathComponent
    return CustomTerminalApp(path: url.path, bundleIdentifier: identifier, displayName: displayName)
  }

  public func openShell(for name: MachineName, workdir: String?, in choice: TerminalChoice) async
    -> Result<
      Void, ShellLaunchError
    >
  {
    await open(
      in: choice,
      script: ShellCommandScript.body(
        limactlPath: invocation.limactlPath, limaHome: invocation.limaHome,
        instanceName: name.instanceName, workdir: workdir),
      ghosttyCommand: Self.ghosttyCommand(
        limactlPath: invocation.limactlPath, instanceName: name.instanceName, workdir: workdir))
  }

  public func openContainerShell(_ id: ShellSafeContainerID, in choice: TerminalChoice) async
    -> Result<Void, ShellLaunchError>
  {
    let commands = ContainerShellCommand.keepingFailureVisible(
      ContainerShellCommand.ssh(sshInvocation, container: id),
      notice: String(
        localized:
          "The shell ended right away or lost its connection. Press Return to close this window.",
        bundle: #bundle))
    return await open(
      in: choice, script: ShellCommandScript.body(commands),
      ghosttyCommand: "/usr/bin/env sh -c " + ShellCommandScript.quote(commands))
  }

  private func open(in choice: TerminalChoice, script: String, ghosttyCommand: String) async
    -> Result<Void, ShellLaunchError>
  {
    guard await availability(of: choice) == .available else {
      return .failure(.applicationNotFound)
    }
    switch choice {
    case .terminal:
      return await openScript(script, openArguments: ["-b", Self.terminalIdentifier])
    case .custom(let app):
      return await openScript(script, openArguments: ["-a", app.path])
    case .ghostty:
      return await openGhostty(ghosttyCommand)
    }
  }

  private func openScript(_ body: String, openArguments: [String]) async
    -> Result<
      Void, ShellLaunchError
    >
  {
    let file: URL
    do {
      file = try ShellCommandScript.write(body, in: temporaryDirectory)
    } catch {
      return .failure(.failed(detail: error.localizedDescription))
    }

    let result = await run(openPath, openArguments + [file.path], tool: "open")
    if case .failure = result {
      // The script deletes itself only once it runs, which it never will after a failed hand-off.
      try? FileManager.default.removeItem(at: file)
    }
    return result
  }

  /// Ghostty runs `command` through `exec -l`, which prefixes `argv[0]` with `-`; limactl then cannot find its own
  /// executable and prints a warning, so `env` takes that `argv[0]` instead.
  static func ghosttyCommand(limactlPath: String, instanceName: String, workdir: String?) -> String
  {
    "/usr/bin/env "
      + ShellCommandScript.shellCommand(
        limactlPath: limactlPath, instanceName: instanceName, workdir: workdir)
  }

  private func openGhostty(_ command: String) async -> Result<Void, ShellLaunchError> {
    let scriptArguments = Self.ghosttyScript.flatMap { ["-e", $0] }
    let values = [invocation.limaHome, command]
    let result = await run(osascriptPath, scriptArguments + values, tool: "osascript")
    if case .failure(.failed(let detail)) = result, detail.contains("-1743") {
      return .failure(.automationDenied)
    }
    return result
  }

  private func run(_ executable: String, _ arguments: [String], tool: String) async -> Result<
    Void, ShellLaunchError
  > {
    let run = await runner.runCollecting(
      ProcessInvocation(
        executable: executable, arguments: arguments, environment: ChildEnvironment.current(),
        workingDirectory: invocation.homeDirectory, timeout: nil))

    switch run.termination {
    case .exited(code: 0):
      return .success(())
    case .exited(let code):
      let text = run.stderrText.trimmingCharacters(in: .whitespacesAndNewlines)
      let detail =
        text.isEmpty
        ? String(localized: "\(tool) exited with code \(code).", bundle: #bundle) : text
      return .failure(.failed(detail: detail))
    case .launchFailed(let reason):
      return .failure(.failed(detail: reason))
    case .cancelled, .timedOut:
      return .failure(
        .failed(detail: String(localized: "Opening the shell was cancelled.", bundle: #bundle)))
    }
  }
}
