import ColimaCore
import Foundation
import Synchronization
import Testing

@testable import ColimaProcess

private func key(_ displayName: String) -> MachineKey {
  MachineKey(unownedInstanceName: MachineName.instancePrefix + displayName)!
}

private func matches(_ line: String, instance: String) throws -> Bool {
  let regex = try NSRegularExpression(
    pattern: AgentMain.limactlPattern(instanceName: instance), options: [.caseInsensitive])
  return regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil
}

@Suite("External limactl detection")
struct AgentExternalCommandTests {
  @Test(arguments: [
    "/opt/homebrew/bin/limactl start --tty=false cg-dev",
    "limactl stop --tty=false cg-dev",
    "limactl delete --tty=false --force cg-dev",
    "limactl edit --tty=false cg-dev --cpus=2 --set=.mounts = []",
    "/opt/homebrew/bin/limactl create --tty=false --name=cg-dev --vm-type=vz --cpus=2 template:ubuntu-24.04",
    "limactl start cg-DEV",
    "limactl start cg-dev",
  ])
  func aMutatingCommandOnTheSameInstanceMatches(line: String) throws {
    #expect(try matches(line, instance: "cg-dev"))
  }

  @Test(arguments: [
    "limactl start --tty=false cg-webdev",
    "limactl start --tty=false cg-dev2",
    "limactl start --tty=false cg-dev-2",
    "limactl start --tty=false cg-dev.x",
    "limactl start --tty=false xcg-dev",
    "limactl create --tty=false --name=cg-webdev template:debian",
    "limactl hostagent --pidfile /Users/u/.lima/cg-dev/ha.pid --socket /Users/u/.lima/cg-dev/ha.sock cg-dev",
    "limactl shell cg-dev",
    "limactl list --json",
    "limactl start colima",
    "/Users/u/.lima/cg-dev/limactl-helper start cg-dev",
    "tail -f /Users/u/.lima/cg-dev/ha.stderr.log",
  ])
  func anythingElseDoesNotMatch(line: String) throws {
    #expect(try !matches(line, instance: "cg-dev"))
  }

  @Test func aDotInTheNameMatchesOnlyADot() throws {
    #expect(try matches("limactl start cg-a.b", instance: "cg-a.b"))
    #expect(try !matches("limactl start cg-axb", instance: "cg-a.b"))
  }

  @Test func theRealPgrepSeesAnExternalCommandOnTheSameMachineOnly() async throws {
    let id = UUID().uuidString.prefix(8).lowercased()
    let target = key("dev-\(id)")
    let other = key("webdev-\(id)")
    let scripts = try FakeBin()
    defer { scripts.remove() }
    try scripts.install(
      "limactl", script: "#!/bin/sh\nsleep 30 &\ntrap 'kill $!; exit 0' TERM\nwait\n")

    #expect(await AgentMain.machineCommandIsRunning(target) == false)

    let external = Process()
    external.executableURL = URL(fileURLWithPath: scripts.path("limactl"))
    external.arguments = ["start", "--tty=false", "cg-DEV-\(id)"]
    try external.run()
    defer { external.terminate() }

    #expect(await AgentMain.machineCommandIsRunning(target))
    #expect(await AgentMain.foreignCommandIsRunning(for: .machine(target)))
    #expect(await AgentMain.machineCommandIsRunning(other) == false)

    let hostagent = Process()
    hostagent.executableURL = URL(fileURLWithPath: scripts.path("limactl"))
    hostagent.arguments = ["hostagent", "--socket", "/x/cg-\(id)/ha.sock", "cg-webdev-\(id)"]
    try hostagent.run()
    defer { hostagent.terminate() }
    #expect(await AgentMain.machineCommandIsRunning(other) == false)

    external.terminate()
    external.waitUntilExit()
    #expect(await AgentMain.machineCommandIsRunning(target) == false)
  }
}

@Suite("External colima detection")
struct ColimaCommandCheckTests {
  @Test(arguments: [
    ["/opt/homebrew/opt/colima/bin/colima", "start", "-f"],
    ["colima", "start", "--foreground=true"],
    ["colima", "start", "-f=1"],
  ])
  func aForegroundStartIsRecognized(argv: [String]) {
    #expect(ColimaCommandCheck.isForegroundStart(argv: argv))
  }

  @Test(arguments: [
    ["colima", "start"],
    ["colima", "start", "--cpu", "4", "--foreground"],
    ["colima", "start", "-f", "work"],
    ["colima", "start", "-p", "work", "-f"],
    ["colima", "stop", "-f"],
    ["colima", "delete", "-f"],
    ["colima", "start", "--hostname", "dev -f"],
    ["colima", "start", "--foreground=false"],
    ["colima", "start", "-f=0"],
    ["colima", "start", "-f", "--foreground=false"],
    ["/usr/bin/tail", "start", "-f"],
  ])
  func anythingElseIsNotAForegroundStart(argv: [String]) {
    #expect(!ColimaCommandCheck.isForegroundStart(argv: argv))
  }

  private static let foreground = ["colima", "start", "-f"]

  private func isRunning(
    pids: [pid_t]?, argv: [pid_t: [String]], children: [pid_t: Bool?], vmRunning: Bool? = true
  ) async -> Bool {
    await ColimaCommandCheck.isRunning(
      pids: pids, arguments: { argv[$0] }, hasChildren: { children[$0] ?? nil },
      defaultVMIsRunning: { vmRunning })
  }

  @Test func nothingMatchingIsNotRunning() async {
    #expect(await isRunning(pids: [], argv: [:], children: [:]) == false)
  }

  @Test func anIdleForegroundStartIsNotRunning() async {
    #expect(
      await isRunning(pids: [10], argv: [10: Self.foreground], children: [10: false]) == false)
  }

  @Test func aBootingForegroundStartIsRunning() async {
    #expect(await isRunning(pids: [10], argv: [10: Self.foreground], children: [10: true]))
  }

  @Test func aChildlessForegroundStartWhoseVMIsNotRunningYetIsRunning() async {
    #expect(
      await isRunning(
        pids: [10], argv: [10: Self.foreground], children: [10: false], vmRunning: false))
    #expect(
      await isRunning(
        pids: [10], argv: [10: Self.foreground], children: [10: false], vmRunning: nil))
  }

  @Test func anUnreadableProcessCountsAsRunning() async {
    #expect(await isRunning(pids: nil, argv: [:], children: [:]))
    #expect(await isRunning(pids: [10], argv: [:], children: [10: false]))
    #expect(await isRunning(pids: [10], argv: [10: Self.foreground], children: [10: nil]))
  }

  @Test func aStopBesideAnIdleForegroundStartIsRunning() async {
    let argv: [pid_t: [String]] = [10: Self.foreground, 11: ["colima", "stop"]]
    #expect(await isRunning(pids: [10, 11], argv: argv, children: [10: false, 11: false]))
  }

  @Test func theArgumentsOfThisProcessKeepTheirBoundaries() {
    #expect(ColimaCommandCheck.arguments(of: getpid()) == CommandLine.arguments)
  }
}

@Suite("Homebrew Colima startup")
struct ColimaServiceStartTests {
  private final class Fixture: Sendable {
    let commands = Mutex<[[String]]>([])
    let retired = Mutex(false)
    let serviceAlive = Mutex(false)
    let dockerReady = Mutex(false)
    let pingCount = Mutex(0)
    let label = "sh.brew.colima"
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private static let previousReady = readyLine(at: "1970-01-01T00:00:02Z")
    static let ready = readyLine(at: "1970-01-01T00:00:04Z")

    static func readyLine(at time: String) -> String {
      "time=\"\(time)\" level=info msg=\"keeping Colima in the foreground, press ctrl+c to exit...\""
    }

    var plist: URL { home.appendingPathComponent("Library/LaunchAgents/\(label).plist") }
    var log: URL { home.appendingPathComponent("colima.log") }

    init(previousCompleted: Bool = true) throws {
      try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
      try Data((previousCompleted ? Self.previousReady + "\n" : "previous failure\n").utf8)
        .write(to: log)
    }

    deinit { try? FileManager.default.removeItem(at: home) }

    func append(_ line: String) throws {
      let handle = try FileHandle(forWritingTo: log)
      defer { try? handle.close() }
      try handle.seekToEnd()
      try handle.write(contentsOf: Data((line + "\n").utf8))
    }

    func installPlist() throws {
      try FileManager.default.createDirectory(
        at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
      let data = try PropertyListSerialization.data(
        fromPropertyList: ["Label": label, "ProgramArguments": ["/bin/colima", "start", "-f"]],
        format: .xml, options: 0)
      try data.write(to: plist)
    }

    func start(
      loaded: Bool = true, registered: Bool = false, pid: Int32? = 22, pids: [Int32] = [22],
      hasChildren: Bool = false, queryFails: Bool = false, launchFails: Bool = false,
      bootoutFails: Bool = false, completeImmediately: Bool = true
    ) async throws -> ColimaServiceStart.Route {
      let info = try JSONSerialization.data(withJSONObject: [
        [
          "name": "colima", "service_name": label, "loaded": loaded, "registered": registered,
          "pid": pid.map { $0 as Any } ?? NSNull(), "user": "tester", "file": plist.path,
          "log_path": log.path, "error_log_path": log.path,
        ]
      ])
      return await ColimaServiceStart(
        run: { invocation in
          switch invocation.executable {
          case "/opt/homebrew/bin/brew":
            return Self.result(bytes: Array(info), code: queryFails ? 1 : 0)
          case "/opt/homebrew/bin/colima":
            return Self.result(bytes: Array(#"{"runtime":"docker"}"#.utf8))
          case "/usr/bin/curl":
            self.pingCount.withLock { $0 += 1 }
            return Self.result(
              bytes: Array("OK".utf8), code: self.dockerReady.withLock { $0 } ? 0 : 1)
          default:
            self.commands.withLock { $0.append(invocation.arguments) }
            if launchFails { return Self.result(code: 1) }
            switch invocation.arguments.first {
            case "kickstart":
              self.serviceAlive.withLock { $0 = true }
              if completeImmediately {
                try? self.append("starting the runtime")
                try? self.append(Self.ready)
                self.dockerReady.withLock { $0 = true }
              }
              return Self.result(bytes: Array("33\n".utf8))
            case "bootout":
              if bootoutFails { return Self.result(code: 1) }
              self.serviceAlive.withLock { $0 = false }
              return Self.result()
            default: return Self.result()
            }
          }
        },
        status: { self.serviceAlive.withLock { $0 } ? "Running" : "Stopped" },
        matchingPIDs: { pids },
        arguments: { _ in ["/bin/colima", "start", "-f"] },
        hasChildren: { _ in hasChildren },
        processStartedAt: { pid in
          switch pid {
          case 22: return self.retired.withLock { $0 } ? nil : Date(timeIntervalSince1970: 1)
          case 33: return self.serviceAlive.withLock { $0 } ? Date(timeIntervalSince1970: 3) : nil
          default: return nil
          }
        },
        terminateProcess: { pid in
          guard pid == 22 else { return false }
          self.retired.withLock { $0 = true }
          return true
        },
        pollInterval: .milliseconds(5), home: home.path, user: "tester", uid: 501
      ).route()
    }

    private static func result(bytes: [UInt8] = [], code: Int32 = 0) -> CollectedRun {
      CollectedRun(stdout: bytes, stderr: [], termination: .exited(code: code))
    }
  }

  @Test func aCompletedLingeringServiceIsRetiredByPIDAndTheNewOutputIsForwarded() async throws {
    let fixture = try Fixture()
    try fixture.installPlist()
    let run = try #require(try await fixture.start(registered: true).serviceRun)
    let events = await collectEvents(run)
    #expect(events.last == .exited(code: 0))
    #expect(events.filter { $0 == .output(Fixture.ready) }.count == 1)
    #expect(events.contains(.output("starting the runtime")))
    #expect(
      !events.contains {
        if case .output(let line) = $0 { line.contains("00:00:02Z") } else { false }
      })
    #expect(fixture.retired.withLock { $0 })
    #expect(fixture.commands.withLock { $0 } == [["kickstart", "-p", "gui/501/sh.brew.colima"]])
  }

  @Test func childlessStartupWithoutCurrentCompletionEvidenceIsBusy() async throws {
    let fixture = try Fixture(previousCompleted: false)
    try fixture.append(Fixture.readyLine(at: "1970-01-01T00:00:00Z"))
    try #require(try await fixture.start().isBusy)
    #expect(!fixture.retired.withLock { $0 })
    #expect(fixture.commands.withLock { $0 }.isEmpty)
  }

  @Test func childrenOrACompetingCLICommandAreBusy() async throws {
    let fixture = try Fixture()
    try #require(try await fixture.start(hasChildren: true).isBusy)
    try #require(try await fixture.start(pids: [22, 44]).isBusy)
    #expect(fixture.commands.withLock { $0 }.isEmpty)
  }

  @Test func aRegisteredUnloadedServiceUsesItsExistingPlist() async throws {
    let fixture = try Fixture()
    try fixture.installPlist()
    let run = try #require(
      try await fixture.start(loaded: false, registered: true, pid: nil, pids: []).serviceRun)
    #expect(await collectEvents(run).last == .exited(code: 0))
    #expect(
      fixture.commands.withLock { $0 } == [
        ["bootstrap", "gui/501", fixture.plist.path],
        ["kickstart", "-p", "gui/501/sh.brew.colima"],
      ])
  }

  @Test func anUnregisteredCLIInstallationUsesTheOrdinaryCommand() async throws {
    let fixture = try Fixture()
    try #require(try await fixture.start(loaded: false, pid: nil, pids: []).isCommand)
    #expect(fixture.commands.withLock { $0 }.isEmpty)
  }

  @Test func aServiceQueryOrLaunchFailureDoesNotFallBackToCLI() async throws {
    let fixture = try Fixture()
    let query = try #require(try await fixture.start(queryFails: true).serviceRun)
    let launch = try #require(try await fixture.start(launchFails: true).serviceRun)
    #expect(await collectEvents(query).last == .exited(code: 1))
    #expect(await collectEvents(launch).last == .exited(code: 1))
  }

  @Test func runningLimaStillWaitsForColimaAndTheDockerSocket() async throws {
    let fixture = try Fixture()
    let run = try #require(try await fixture.start(completeImmediately: false).serviceRun)
    #expect(await waitUntil { fixture.serviceAlive.withLock { $0 } })
    #expect(fixture.pingCount.withLock { $0 } == 0)
    try fixture.append(Fixture.ready)
    #expect(await waitUntil { fixture.pingCount.withLock { $0 } >= 2 })
    fixture.dockerReady.withLock { $0 = true }
    #expect(await collectEvents(run).last == .exited(code: 0))
  }

  @Test func aServiceExitReportsItsLastColimaError() async throws {
    let fixture = try Fixture()
    let run = try #require(try await fixture.start(completeImmediately: false).serviceRun)
    #expect(await waitUntil { fixture.serviceAlive.withLock { $0 } })
    try fixture.append("fatal: runtime initialization failed")
    fixture.serviceAlive.withLock { $0 = false }
    let events = await collectEvents(run)
    #expect(events.contains(.output("fatal: runtime initialization failed")))
    #expect(events.last == .exited(code: 1))
  }

  @Test func serviceLogContinuesAcrossPartialWritesAndRotation() throws {
    let fixture = try Fixture()
    var log = ColimaServiceLog(path: fixture.log.path)
    var lines: [String] = []
    let handle = try FileHandle(forWritingTo: fixture.log)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: Data("starting ".utf8))
    log.read { lines.append($0) }
    #expect(lines.isEmpty)
    try fixture.append("Docker")
    log.read { lines.append($0) }
    try FileManager.default.moveItem(
      at: fixture.log, to: fixture.home.appendingPathComponent("old.log"))
    try Data("fatal: startup failed".utf8).write(to: fixture.log)
    log.finish { lines.append($0) }
    #expect(lines == ["starting Docker", "fatal: startup failed"])
  }

  @Test func abortRequiresLaunchdToAcceptStoppingTheStartupJob() async throws {
    for refuses in [false, true] {
      let fixture = try Fixture()
      let run = try #require(
        try await fixture.start(bootoutFails: refuses, completeImmediately: false).serviceRun)
      #expect(await waitUntil { fixture.serviceAlive.withLock { $0 } })
      // A ready marker gets the watcher into its socket check, while an unready socket keeps it active.
      try fixture.append(Fixture.ready)
      #expect(await waitUntil { fixture.pingCount.withLock { $0 } > 0 })
      #expect(await run.terminate() == !refuses)
      #expect(fixture.serviceAlive.withLock { $0 } == refuses)
      #expect(fixture.commands.withLock { $0.last } == ["bootout", "gui/501/sh.brew.colima"])
      if refuses { fixture.dockerReady.withLock { $0 = true } }
      #expect(await collectEvents(run).last == .exited(code: refuses ? 0 : 1))
    }
  }
}

extension ColimaServiceStart.Route {
  fileprivate var serviceRun: VMCommandRun? {
    if case .service(let run) = self { run } else { nil }
  }

  fileprivate var isBusy: Bool {
    if case .busy = self { true } else { false }
  }

  fileprivate var isCommand: Bool {
    if case .command = self { true } else { false }
  }
}
