import ColimaCore
import Darwin
import Foundation
import Synchronization

package struct ColimaServiceStart: Sendable {
  package enum Route {
    case command
    case busy
    case service(VMCommandRun)
  }

  private struct Service: Decodable, Sendable {
    let name: String
    let serviceName: String?
    let loaded: Bool
    let registered: Bool
    let pid: pid_t?
    let user: String?
    let file: String?
    let logPath: String?
    let errorLogPath: String?

    var logPaths: [String] {
      Set([logPath, errorLogPath].compactMap { $0 }.filter { $0.hasPrefix("/") }).sorted()
    }
  }

  private struct ProcessIdentity: Sendable {
    let pid: pid_t
    let startedAt: Date
  }

  private enum Startup {
    case idle
    case watching(ProcessIdentity)
    case stopping
  }

  private struct ColimaStatus: Decodable {
    let runtime: String
  }

  private struct LaunchAgent: Decodable {
    let label: String
    let programArguments: [String]

    enum CodingKeys: String, CodingKey {
      case label = "Label"
      case programArguments = "ProgramArguments"
    }
  }

  private static let labels = ["sh.brew.colima", "homebrew.mxcl.colima"]
  private let run: @Sendable (ProcessInvocation) async -> CollectedRun
  private let status: @Sendable () async -> String?
  private let matchingPIDs: @Sendable () async -> [pid_t]?
  private let arguments: @Sendable (pid_t) -> [String]?
  private let hasChildren: @Sendable (pid_t) async -> Bool?
  private let processStartedAt: @Sendable (pid_t) -> Date?
  private let terminateProcess: @Sendable (pid_t) -> Bool
  private let pollInterval: Duration
  private let home: String
  private let user: String
  private let uid: uid_t

  init(
    run: @escaping @Sendable (ProcessInvocation) async -> CollectedRun,
    status: @escaping @Sendable () async -> String?,
    matchingPIDs: @escaping @Sendable () async -> [pid_t]?,
    arguments: @escaping @Sendable (pid_t) -> [String]?,
    hasChildren: @escaping @Sendable (pid_t) async -> Bool?,
    processStartedAt: @escaping @Sendable (pid_t) -> Date? = Self.startedAt,
    terminateProcess: @escaping @Sendable (pid_t) -> Bool = { kill($0, SIGTERM) == 0 },
    pollInterval: Duration = .seconds(1),
    home: String = NSHomeDirectory(), user: String = NSUserName(), uid: uid_t = getuid()
  ) {
    self.run = run
    self.status = status
    self.matchingPIDs = matchingPIDs
    self.arguments = arguments
    self.hasChildren = hasChildren
    self.processStartedAt = processStartedAt
    self.terminateProcess = terminateProcess
    self.pollInterval = pollInterval
    self.home = home
    self.user = user
    self.uid = uid
  }

  static let live: Self = {
    let runner = ProcessRunner()
    return Self(
      run: { await runner.runCollecting($0) }, status: ColimaCommandCheck.defaultVMStatus,
      matchingPIDs: { await ForeignCommandCheck.matchingPIDs(ColimaCommandCheck.pattern) },
      arguments: ColimaCommandCheck.arguments(of:), hasChildren: ForeignCommandCheck.hasChildren)
  }()

  func route() async -> Route {
    let brew = ColimaInvocation(homeDirectory: home).homebrewDirectory + "/brew"
    let info = await run(
      invocation(brew, ["services", "info", "colima", "--json"], timeout: .seconds(10)))
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard info.termination == .exited(code: 0),
      let services = try? decoder.decode([Service].self, from: Data(info.stdout))
    else { return await routeWithoutServiceInfo(info) }

    let candidates = services.filter {
      $0.name == "colima" && ($0.loaded || $0.registered) && ($0.user == user || $0.user == nil)
    }
    guard !candidates.isEmpty else { return .command }
    guard candidates.count == 1, let service = candidates.first,
      let label = service.serviceName, Self.labels.contains(label)
    else { return .busy }

    let plist = plistPath(label)
    if service.registered {
      guard service.file == plist, let data = FileManager.default.contents(atPath: plist),
        let job = try? PropertyListDecoder().decode(LaunchAgent.self, from: data),
        job.label == label, ColimaCommandCheck.isForegroundStart(argv: job.programArguments)
      else { return .busy }
    }
    guard !service.logPaths.isEmpty else {
      return .service(
        serviceRun { events in
          events.yield(.output("Homebrew did not report a Colima startup log path."))
          return 1
        })
    }
    let vmStatus = await status()
    guard let pids = await matchingPIDs() else { return .busy }
    let previousProcess: ProcessIdentity?
    if let pid = service.pid {
      guard service.loaded, pids == [pid], let process = identity(of: pid),
        await hasChildren(pid) == false, loggedForegroundReady(process, paths: service.logPaths)
      else { return .busy }
      previousProcess = process
    } else if !pids.isEmpty {
      return .busy
    } else {
      previousProcess = nil
    }
    if vmStatus == "Running" {
      guard previousProcess != nil, await runtimeIsReady() else { return .busy }
      return .service(serviceRun { _ in 0 })
    }
    guard vmStatus == "Stopped" else { return .busy }

    return .service(startService(service, label: label, plist: plist, replacing: previousProcess))
  }

  private func routeWithoutServiceInfo(_ info: CollectedRun) async -> Route {
    let hasPlist = Self.labels.contains { FileManager.default.fileExists(atPath: plistPath($0)) }
    if !hasPlist, await !foregroundStartIsRunning() { return .command }
    return .service(
      serviceRun { events in
        Self.log(info, to: events)
        events.yield(.output("Could not determine the Homebrew service status."))
        return 1
      })
  }

  private func foregroundStartIsRunning() async -> Bool {
    let pids = await matchingPIDs() ?? []
    return pids.lazy.compactMap(arguments).contains {
      ColimaCommandCheck.isForegroundStart(argv: $0)
    }
  }

  private func startService(
    _ service: Service, label: String, plist: String, replacing previous: ProcessIdentity?
  ) -> VMCommandRun {
    let domain = "gui/\(uid)"
    let target = "\(domain)/\(label)"
    let startup = Mutex<Startup>(.idle)
    let terminate: @Sendable () async -> Bool = {
      let process = startup.withLock { state -> ProcessIdentity? in
        guard case .watching(let process) = state else { return nil }
        state = .stopping
        return process
      }
      guard let process else { return false }
      if identity(of: process.pid)?.startedAt == process.startedAt {
        // Unload this job for the session so KeepAlive cannot launch it again. Its plist remains installed.
        let result = await run(
          invocation("/bin/launchctl", ["bootout", target], timeout: .seconds(15)))
        if result.termination == .exited(code: 0) { return true }
      }
      startup.withLock { state in
        if case .stopping = state { state = .watching(process) }
      }
      return false
    }
    return serviceRun(terminate: terminate) { events in
      defer { startup.withLock { $0 = .idle } }
      var logs = service.logPaths.map { ColimaServiceLog(path: $0) }
      defer {
        for index in logs.indices { logs[index].finish { events.yield(.output($0)) } }
      }
      if let previous, await !retire(previous, events: events) {
        return 1
      }
      if !service.loaded {
        let bootstrap = await launchctl(["bootstrap", domain, plist], events: events)
        guard bootstrap.termination == .exited(code: 0) else { return 1 }
      }
      let start = await launchctl(["kickstart", "-p", target], events: events)
      guard start.termination == .exited(code: 0),
        let pid = pid_t(start.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 0,
        let startedAt = processStartedAt(pid)
      else {
        events.yield(.output("The Homebrew service exited or did not report its Colima process."))
        return 1
      }
      let process = ProcessIdentity(pid: pid, startedAt: startedAt)
      startup.withLock { $0 = .watching(process) }
      var finishedInitializing = false
      while isAlive(process) {
        for index in logs.indices {
          logs[index].read { line in
            events.yield(.output(line))
            if let readyAt = ColimaServiceLog.foregroundReadyAt(line),
              readyAt.timeIntervalSince1970 >= floor(startedAt.timeIntervalSince1970)
            {
              finishedInitializing = true
            }
          }
        }
        if finishedInitializing, await status() == "Running", await runtimeIsReady(),
          isAlive(process),
          startup.withLock({ state in
            guard case .watching = state else { return false }
            state = .idle
            return true
          })
        {
          return 0
        }
        try? await Task.sleep(for: pollInterval)
      }
      if startup.withLock({ state in
        if case .stopping = state { return false }
        return true
      }) {
        events.yield(.output("Colima exited before the runtime was ready."))
      }
      return 1
    }
  }

  private func retire(
    _ process: ProcessIdentity, events: AsyncStream<ProcessEvent>.Continuation
  ) async -> Bool {
    guard await status() == "Stopped", await matchingPIDs() == [process.pid],
      await hasChildren(process.pid) == false, isAlive(process), terminateProcess(process.pid)
    else {
      events.yield(.output("The previous Homebrew Colima process could not be safely stopped."))
      return false
    }
    let deadline = ContinuousClock.now + .seconds(15)
    while isAlive(process) {
      guard ContinuousClock.now < deadline else {
        events.yield(.output("The previous Homebrew Colima process did not exit."))
        return false
      }
      try? await Task.sleep(for: pollInterval)
    }
    return true
  }

  private func loggedForegroundReady(_ process: ProcessIdentity, paths: [String]) -> Bool {
    paths.contains { path in
      var log = ColimaServiceLog(path: path, fromEnd: false)
      var ready = false
      log.read { line in
        if let time = ColimaServiceLog.foregroundReadyAt(line), time > process.startedAt {
          ready = true
        }
      }
      return ready
    }
  }

  private func runtimeIsReady() async -> Bool {
    let colima = ColimaInvocation(homeDirectory: home)
    let result = await run(colima.make(["status", "--json"], timeout: .seconds(5)))
    guard result.termination == .exited(code: 0),
      let status = try? JSONDecoder().decode(ColimaStatus.self, from: Data(result.stdout))
    else { return false }
    guard status.runtime == "docker" else { return true }
    let ping = await run(
      invocation(
        "/usr/bin/curl",
        [
          "--fail", "--silent", "--max-time", "2", "--unix-socket",
          "\(home)/.colima/default/docker.sock", "http://localhost/_ping",
        ], timeout: .seconds(3)))
    return ping.termination == .exited(code: 0)
      && ping.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines) == "OK"
  }

  private func identity(of pid: pid_t) -> ProcessIdentity? {
    guard pid > 0, let argv = arguments(pid), ColimaCommandCheck.isForegroundStart(argv: argv),
      let startedAt = processStartedAt(pid)
    else { return nil }
    return ProcessIdentity(pid: pid, startedAt: startedAt)
  }

  private func isAlive(_ process: ProcessIdentity) -> Bool {
    processStartedAt(process.pid) == process.startedAt
  }

  private static func startedAt(_ pid: pid_t) -> Date? {
    var info = proc_bsdinfo()
    let size = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
    return Date(
      timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1e6)
  }

  private func plistPath(_ label: String) -> String {
    "\(home)/Library/LaunchAgents/\(label).plist"
  }

  private func invocation(
    _ executable: String, _ arguments: [String], timeout: Duration
  ) -> ProcessInvocation {
    var environment = ChildEnvironment.current()
    environment["HOMEBREW_NO_AUTO_UPDATE"] = "1"
    environment["HOMEBREW_NO_ANALYTICS"] = "1"
    return ProcessInvocation(
      executable: executable, arguments: arguments, environment: environment,
      workingDirectory: home, timeout: timeout)
  }

  private func launchctl(
    _ arguments: [String], events: AsyncStream<ProcessEvent>.Continuation
  ) async -> CollectedRun {
    events.yield(.output("launchctl " + arguments.joined(separator: " ")))
    let result = await run(invocation("/bin/launchctl", arguments, timeout: .seconds(15)))
    Self.log(result, to: events)
    return result
  }

  private static func log(_ run: CollectedRun, to events: AsyncStream<ProcessEvent>.Continuation) {
    for output in [run.stdoutText, run.stderrText] {
      for line in output.split(whereSeparator: \.isNewline) {
        events.yield(.output(String(line)))
      }
    }
    if run.termination != .exited(code: 0) {
      events.yield(.output(String(describing: run.termination)))
    }
  }

  private func serviceRun(
    terminate: @escaping @Sendable () async -> Bool = { false },
    _ operation: @escaping @Sendable (AsyncStream<ProcessEvent>.Continuation) async -> Int32
  ) -> VMCommandRun {
    let (events, continuation) = AsyncStream.makeStream(of: ProcessEvent.self)
    Task {
      continuation.yield(.exited(code: await operation(continuation)))
      continuation.finish()
    }
    return VMCommandRun(events: events, terminate: terminate)
  }
}
