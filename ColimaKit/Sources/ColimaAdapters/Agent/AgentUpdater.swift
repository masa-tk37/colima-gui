import ColimaCore
import ColimaProcess
import Darwin
import Foundation

/// Which build the agent answering on the Mach service runs, compared with the one inside this app.
public enum RunningAgent: Sendable, Equatable {
  case current
  case stale
  case unreachable
  case bundledBuildUnreadable
}

public actor AgentUpdater {
  public enum ForceResult: Sendable, Equatable {
    case updated
    case failed(String)
  }

  struct Registrar: Sendable {
    let status: @Sendable () -> AgentRegistration
    let register: @Sendable () throws -> Void
    let unregister: @Sendable () async throws -> Void

    static let live = Registrar(
      status: { AgentRegistration.current },
      register: { try AgentRegistration.register() },
      unregister: { try await AgentRegistration.unregister() })

    static let inert = Registrar(status: { .enabled }, register: {}, unregister: {})
  }

  enum Step: Equatable {
    case done
    case retry(after: Duration)
  }

  /// Replacements that did not bring up this build before the updater gives up until the next `ensureCurrent()`:
  /// each one pauses the agent, so an endless loop would keep refusing commands.
  static let replacementLimit = 3
  private static let verificationAttempts = 3

  private let registrar: Registrar
  private let probe: @Sendable () async -> RunningAgent
  private let prepareForUpdate: @Sendable () async -> AgentClient.UpdateReadiness
  private let replacementMustWait: @Sendable () async -> Bool
  private let resetConnection: @Sendable () -> Void
  private let setForceUpdating: @Sendable (Bool) -> Void
  private let bundledBuildIsReadable: @Sendable () -> Bool
  private let retryInterval: Duration
  private var task: Task<Void, Never>?
  private var retrySleep: Task<Void, Never>?
  private var forceTask: Task<ForceResult, Never>?
  private var replacedWhileForceWasWaiting = false
  private var replacements = 0
  private var loggedPostponement = false
  private var loggedFailure = false
  public private(set) var lastFailure: String?

  init(
    registrar: Registrar,
    probe: @escaping @Sendable () async -> RunningAgent,
    prepareForUpdate: @escaping @Sendable () async -> AgentClient.UpdateReadiness,
    replacementMustWait: @escaping @Sendable () async -> Bool = {
      await AgentUpdater.replacementMustWait()
    },
    resetConnection: @escaping @Sendable () -> Void = {},
    setForceUpdating: @escaping @Sendable (Bool) -> Void = { _ in },
    bundledBuildIsReadable: @escaping @Sendable () -> Bool = { true },
    retryInterval: Duration
  ) {
    self.registrar = registrar
    self.probe = probe
    self.prepareForUpdate = prepareForUpdate
    self.replacementMustWait = replacementMustWait
    self.resetConnection = resetConnection
    self.setForceUpdating = setForceUpdating
    self.bundledBuildIsReadable = bundledBuildIsReadable
    self.retryInterval = retryInterval
  }

  public func ensureCurrent() {
    guard task == nil, forceTask == nil else { return }
    replacements = 0
    loggedPostponement = false
    loggedFailure = false
    task = Task { await self.run() }
  }

  func settled() async {
    await task?.value
  }

  private func run() async {
    while forceTask == nil, case .retry(let delay) = await step(), forceTask == nil {
      let sleep = Task<Void, Never> { try? await Task.sleep(for: delay) }
      retrySleep = sleep
      await sleep.value
      retrySleep = nil
    }
    task = nil
  }

  public func forceRefresh() async -> ForceResult {
    if let forceTask { return await forceTask.value }
    setForceUpdating(true)
    retrySleep?.cancel()
    let automaticTask = task
    let refresh = Task {
      defer {
        self.setForceUpdating(false)
        self.replacedWhileForceWasWaiting = false
        self.forceTask = nil
      }
      await automaticTask?.value
      let result =
        if self.replacedWhileForceWasWaiting {
          await self.verifyReplacement()
        } else {
          await self.replaceOnRequest()
        }
      switch result {
      case .updated: self.lastFailure = nil
      case .failed(let message): self.lastFailure = message
      }
      return result
    }
    forceTask = refresh
    return await refresh.value
  }

  private func replaceOnRequest() async -> ForceResult {
    let status = registrar.status()
    if let message = replacementRefusal(for: status) {
      return .failed(message)
    }
    if !bundledBuildIsReadable() {
      return .failed(AgentMessages.bundledBuildUnreadable)
    }
    do {
      if status == .enabled, registrar.status() == .enabled {
        try await unregisterAndResetConnection()
      } else {
        resetConnection()
      }
      if let message = replacementRefusal(for: registrar.status()) {
        return .failed(message)
      }
      try registrar.register()
    } catch {
      return .failed(error.localizedDescription)
    }
    return await verifyReplacement()
  }

  private func replacementRefusal(for status: AgentRegistration) -> String? {
    switch status {
    case .requiresApproval, .notFound: AgentMessages.refusal(for: status)
    case .enabled, .notRegistered: nil
    }
  }

  private func unregisterAndResetConnection() async throws {
    try await registrar.unregister()
    resetConnection()
  }

  private func verifyReplacement() async -> ForceResult {
    for _ in 0..<Self.verificationAttempts {
      try? await Task.sleep(for: .seconds(1))
      let status = registrar.status()
      if status == .requiresApproval, let message = AgentMessages.refusal(for: status) {
        return .failed(message)
      }
      resetConnection()
      if await probe() == .current { return .updated }
    }
    return .failed(AgentMessages.helperUnreachable)
  }

  func step() async -> Step {
    switch registrar.status() {
    case .requiresApproval:
      return .done
    case .notFound:
      ColimaLog.process.error(
        "agent plist not found in the app bundle or its signature does not match")
      return .done
    case .notRegistered:
      // Also reached after a replacement whose unregister succeeded and whose register failed.
      do {
        try registrar.register()
      } catch {
        return fail("agent registration failed", error)
      }
      return .retry(after: .seconds(1))
    case .enabled:
      return await replaceIfNeeded()
    }
  }

  private func replaceIfNeeded() async -> Step {
    switch await probe() {
    case .current:
      lastFailure = nil
      return .done
    case .bundledBuildUnreadable:
      ColimaLog.process.error("could not read the signature of the bundled agent")
      return .done
    case .stale, .unreachable:
      break
    }
    guard forceTask == nil else { return .done }
    guard replacements < Self.replacementLimit else {
      lastFailure = String(
        localized:
          "The background helper still runs another build after being replaced. Restart your Mac.",
        bundle: #bundle)
      ColimaLog.process.error(
        "agent still from another build after \(Self.replacementLimit) replacements")
      return .done
    }
    let mustWait =
      switch await prepareForUpdate() {
      case .idle: false
      case .busy: true
      case .unreachable: await replacementMustWait()
      }
    if mustWait {
      if !loggedPostponement {
        ColimaLog.process.info("agent update postponed: the old agent could not be confirmed idle")
        loggedPostponement = true
      }
      return .retry(after: retryInterval)
    }
    guard forceTask == nil else { return .done }
    guard registrar.status() == .enabled else { return .retry(after: .zero) }
    replacements += 1
    do {
      try await unregisterAndResetConnection()
      guard registrar.status() != .requiresApproval else { return .done }
      try registrar.register()
      replacedWhileForceWasWaiting = forceTask != nil
    } catch {
      return fail("agent update failed", error)
    }
    ColimaLog.process.info("agent re-registered for this build")
    return .retry(after: .seconds(1))
  }

  /// When XPC cannot quiesce the old agent, keep it alive while it owns a child or another GUI
  /// could submit work to it.
  static func replacementMustWait() async -> Bool {
    await replacementMustWait(
      appPID: getpid(), processIDs: ForeignCommandCheck.processIDs(named:),
      hasChildren: ForeignCommandCheck.hasChildren)
  }

  static func replacementMustWait(
    appPID: pid_t, processIDs: @Sendable (String) async -> [pid_t]?,
    hasChildren: @Sendable (pid_t) async -> Bool?
  ) async -> Bool {
    guard let apps = await processIDs("ColimaGUI"), apps.allSatisfy({ $0 == appPID }),
      let agents = await processIDs("ColimaGUIAgent")
    else { return true }
    for agent in agents {
      if await hasChildren(agent) != false { return true }
    }
    return false
  }

  private func fail(_ context: String, _ error: any Error) -> Step {
    lastFailure = error.localizedDescription
    if !loggedFailure {
      ColimaLog.process.error(
        "\(context, privacy: .public): \(error.localizedDescription, privacy: .public)")
      loggedFailure = true
    }
    return .retry(after: retryInterval)
  }
}
