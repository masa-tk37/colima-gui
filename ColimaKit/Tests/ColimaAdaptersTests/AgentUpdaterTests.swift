import ColimaCore
import Foundation
import Synchronization
import Testing

@testable import ColimaAdapters
@testable import ColimaProcess

private struct Failure: LocalizedError {
  var errorDescription: String? { "launchd said no" }
}

final class FakeRegistrar: Sendable {
  struct State {
    var status = AgentRegistration.enabled
    var registerFails = false
    var unregisterFails = false
    var calls: [String] = []
  }

  let state: Mutex<State>

  init(_ status: AgentRegistration) { state = Mutex(State(status: status)) }

  var calls: [String] { state.withLock { $0.calls } }

  var registrar: AgentUpdater.Registrar {
    AgentUpdater.Registrar(
      status: { self.state.withLock { $0.status } },
      register: {
        try self.state.withLock { state in
          state.calls.append("register")
          if state.registerFails { throw Failure() }
          state.status = .enabled
        }
      },
      unregister: {
        try self.state.withLock { state in
          state.calls.append("unregister")
          if state.unregisterFails { throw Failure() }
          state.status = .notRegistered
        }
      })
  }
}

private final class Probe: Sendable {
  let answers: Mutex<[RunningAgent]>

  init(_ answers: [RunningAgent]) { self.answers = Mutex(answers) }

  func next() -> RunningAgent {
    answers.withLock { answers in answers.count > 1 ? answers.removeFirst() : answers[0] }
  }
}

private func updater(
  _ registrar: FakeRegistrar, probe: Probe, readiness: AgentClient.UpdateReadiness = .idle
) -> AgentUpdater {
  AgentUpdater(
    registrar: registrar.registrar, probe: { probe.next() }, prepareForUpdate: { readiness },
    replacementMustWait: { false }, retryInterval: .milliseconds(10))
}

@Suite("Agent registration and replacement")
struct AgentUpdaterTests {
  @Test func aCurrentAgentIsLeftAlone() async {
    let registrar = FakeRegistrar(.enabled)
    let updater = updater(registrar, probe: Probe([.current]))

    #expect(await updater.step() == .done)
    #expect(registrar.calls.isEmpty)
  }

  @Test(arguments: [RunningAgent.stale, .unreachable])
  func anotherBuildIsReplacedAndOnlyDoneOnceThisBuildAnswers(running: RunningAgent) async {
    let registrar = FakeRegistrar(.enabled)
    let updater = updater(registrar, probe: Probe([running, .current]))

    #expect(await updater.step() != .done)
    #expect(registrar.calls == ["unregister", "register"])
    #expect(await updater.step() == .done)
  }

  @Test func anUnreachableAgentIsOnlyReplacedAfterItHasNoChildren() async {
    let registrar = FakeRegistrar(.enabled)
    let mustWait = Mutex(true)
    let probe = Probe([.unreachable, .unreachable, .current])
    let updater = AgentUpdater(
      registrar: registrar.registrar, probe: { probe.next() },
      prepareForUpdate: { .unreachable },
      replacementMustWait: { mustWait.withLock { $0 } },
      resetConnection: { registrar.state.withLock { $0.calls.append("disconnect") } },
      retryInterval: .milliseconds(10))

    #expect(await updater.step() != .done)
    #expect(registrar.calls.isEmpty)
    mustWait.withLock { $0 = false }
    #expect(await updater.step() != .done)
    #expect(registrar.calls == ["unregister", "disconnect", "register"])
    #expect(await updater.step() == .done)
  }

  @Test func aBusyAgentIsNotReplacedYet() async {
    let registrar = FakeRegistrar(.enabled)
    let updater = updater(registrar, probe: Probe([.stale]), readiness: .busy)

    #expect(await updater.step() != .done)
    #expect(registrar.calls.isEmpty)
  }

  @Test func forceRefreshReplacesTheSameBuildWithoutWaitingForIdle() async {
    let registrar = FakeRegistrar(.enabled)
    let updater = updater(registrar, probe: Probe([.current]), readiness: .busy)
    async let first = updater.forceRefresh()
    async let second = updater.forceRefresh()

    #expect(await first == .updated)
    #expect(await second == .updated)
    #expect(registrar.calls == ["unregister", "register"])
  }

  @Test func forceRefreshWakesAnAutomaticRetryThatIsWaitingForIdle() async {
    let registrar = FakeRegistrar(.enabled)
    let checked = Mutex(false)
    let probe = Probe([.stale, .current])
    let updater = AgentUpdater(
      registrar: registrar.registrar, probe: { probe.next() },
      prepareForUpdate: {
        checked.withLock { $0 = true }
        return .busy
      },
      retryInterval: .seconds(60))
    await updater.ensureCurrent()
    #expect(await waitUntil { checked.withLock { $0 } })

    #expect(await updater.forceRefresh() == .updated)
    #expect(registrar.calls == ["unregister", "register"])
  }

  @Test func forceRefreshRespectsSystemApproval() async {
    let registrar = FakeRegistrar(.requiresApproval)
    let updater = updater(registrar, probe: Probe([.unreachable]))
    guard case .failed = await updater.forceRefresh() else {
      Issue.record("Expected an approval failure")
      return
    }
    #expect(registrar.calls.isEmpty)
  }

  @Test func forceRefreshJoinsAReplacementAlreadyInProgress() async {
    let registrar = FakeRegistrar(.enabled)
    let didEnter = Mutex(false)
    let forceBegan = Mutex(false)
    let (release, continuation) = AsyncStream<Void>.makeStream()
    let probe = Probe([.stale, .current])
    let updater = AgentUpdater(
      registrar: .init(
        status: registrar.registrar.status, register: registrar.registrar.register,
        unregister: {
          didEnter.withLock { $0 = true }
          for await _ in release { break }
          try await registrar.registrar.unregister()
        }),
      probe: { probe.next() }, prepareForUpdate: { .idle },
      setForceUpdating: { value in forceBegan.withLock { $0 = value } },
      retryInterval: .seconds(60))
    await updater.ensureCurrent()
    #expect(await waitUntil { didEnter.withLock { $0 } })
    async let result = updater.forceRefresh()
    #expect(await waitUntil { forceBegan.withLock { $0 } })
    continuation.yield(())
    continuation.finish()

    #expect(await result == .updated)
    #expect(registrar.calls == ["unregister", "register"])
  }

  @Test func forceRefreshReportsIfTheReplacementNeverConnects() async {
    let registrar = FakeRegistrar(.enabled)
    let updater = updater(registrar, probe: Probe([.unreachable]))
    #expect(await updater.forceRefresh() == .failed(AgentMessages.helperUnreachable))
    #expect(registrar.calls == ["unregister", "register"])
  }

  @Test func afterARegisterThatFailedPastUnregisterTheNextStepRegistersAgain() async {
    let registrar = FakeRegistrar(.enabled)
    registrar.state.withLock { $0.registerFails = true }
    let updater = updater(registrar, probe: Probe([.stale, .current]))

    #expect(await updater.step() != .done)
    #expect(registrar.state.withLock { $0.status } == .notRegistered)
    #expect(await updater.lastFailure == "launchd said no")

    registrar.state.withLock { $0.registerFails = false }
    #expect(await updater.step() != .done)
    #expect(await updater.step() == .done)
    #expect(registrar.calls == ["unregister", "register", "register"])
    #expect(await updater.lastFailure == nil)
  }

  @Test func aHelperTurnedOffInSystemSettingsIsNeverRegistered() async {
    let registrar = FakeRegistrar(.requiresApproval)
    let updater = updater(registrar, probe: Probe([.stale]))

    #expect(await updater.step() == .done)
    #expect(registrar.calls.isEmpty)
  }

  @Test func replacementsStopAtTheLimitWithAReason() async {
    let registrar = FakeRegistrar(.enabled)
    let updater = updater(registrar, probe: Probe([.stale]))

    await updater.ensureCurrent()
    await updater.settled()

    #expect(registrar.calls.filter { $0 == "unregister" }.count == AgentUpdater.replacementLimit)
    #expect(await updater.lastFailure != nil)
  }
}

private final class BuildAgent: NSObject, NSXPCListenerDelegate, ColimaAgentProtocol,
  @unchecked Sendable
{
  let listener = NSXPCListener.anonymous()
  private let build: String
  private let starts = Mutex(0)

  init(build: String) {
    self.build = build
    super.init()
    listener.delegate = self
    listener.resume()
  }

  var startsReceived: Int { starts.withLock { $0 } }

  func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection)
    -> Bool
  {
    connection.exportedInterface = NSXPCInterface(with: ColimaAgentProtocol.self)
    connection.exportedObject = self
    connection.remoteObjectInterface = NSXPCInterface(with: ColimaAgentClientProtocol.self)
    connection.resume()
    return true
  }

  func identify(reply: @escaping @Sendable (String?) -> Void) { reply(build) }
  func hello(reply: @escaping @Sendable (Int) -> Void) { reply(AgentXPC.protocolVersion) }

  func start(runID: UUID, command: Data, reply: @escaping @Sendable (Int) -> Void) {
    starts.withLock { $0 += 1 }
    reply(AgentStartReply.accepted.rawValue)
  }

  func terminate(runID: UUID, reply: @escaping @Sendable (Bool) -> Void) { reply(false) }
  func prepareForUpdate(reply: @escaping @Sendable (Bool) -> Void) { reply(true) }
  func activeRuns(reply: @escaping @Sendable (Data) -> Void) { reply(Data("[]".utf8)) }
}

@Suite("Agent client build check")
struct AgentClientBuildTests {
  private func client(_ agent: BuildAgent, expecting build: String, registrar: FakeRegistrar)
    -> AgentClient
  {
    AgentClient(
      makeConnection: { NSXPCConnection(listenerEndpoint: agent.listener.endpoint) },
      acceptTimeout: .seconds(10), expectedBuild: { build },
      registrar: registrar.registrar, updateRetryInterval: .milliseconds(10))
  }

  @Test func anAgentOfAnotherBuildGetsNoRunAndIsReplacedOnce() async {
    let agent = BuildAgent(build: "old")
    let registrar = FakeRegistrar(.enabled)
    let client = client(agent, expecting: "new", registrar: registrar)

    let first = await collectEvents(await client.run(.start))
    let second = await collectEvents(await client.run(.start))
    await client.updater.settled()

    #expect(first == [.launchFailed(reason: AgentMessages.staleHelper)])
    #expect(second.count == 1)
    #expect(agent.startsReceived == 0)
    #expect(registrar.calls.filter { $0 == "unregister" }.count == AgentUpdater.replacementLimit)
  }

  @Test func aReplacementIsProbedOnANewConnectionBeforeCommandsCanRun() async {
    let old = BuildAgent(build: "old")
    let new = BuildAgent(build: "new")
    let registrar = FakeRegistrar(.enabled)
    let client = AgentClient(
      makeConnection: {
        let agent = registrar.calls.contains("register") ? new : old
        return NSXPCConnection(listenerEndpoint: agent.listener.endpoint)
      },
      acceptTimeout: .seconds(10), expectedBuild: { "new" },
      registrar: registrar.registrar)

    #expect(
      await collectEvents(await client.run(.start)) == [
        .launchFailed(reason: AgentMessages.staleHelper)
      ])
    await client.updater.settled()
    #expect(registrar.calls == ["unregister", "register"])
    #expect(await client.runningBuild() == .current)
    _ = await client.run(.start)
    #expect(await waitUntil { new.startsReceived == 1 })
    #expect(old.startsReceived == 0)
  }

  @Test func anUnreadableBundledBuildSkipsReplacementAndIsReadAgainOnRetry() async {
    let agent = BuildAgent(build: "new")
    let bundledBuild = Mutex<String?>(nil)
    let registrar = FakeRegistrar(.enabled)
    let client = AgentClient(
      makeConnection: { NSXPCConnection(listenerEndpoint: agent.listener.endpoint) },
      acceptTimeout: .seconds(10), expectedBuild: { bundledBuild.withLock { $0 } },
      registrar: registrar.registrar)

    await client.updater.ensureCurrent()
    await client.updater.settled()
    #expect(
      await collectEvents(await client.run(.start)) == [
        .launchFailed(reason: AgentMessages.bundledBuildUnreadable)
      ])
    await client.updater.settled()
    #expect(registrar.calls.isEmpty)
    #expect(agent.startsReceived == 0)

    bundledBuild.withLock { $0 = "new" }
    _ = await client.run(.start)
    #expect(await waitUntil { agent.startsReceived == 1 })
    #expect(registrar.calls.isEmpty)
  }

  @Test func theSameBuildRuns() async {
    let agent = BuildAgent(build: "new")
    let registrar = FakeRegistrar(.enabled)
    let client = client(agent, expecting: "new", registrar: registrar)

    #expect(await client.runningBuild() == .current)
    _ = await client.run(.start)
    #expect(await waitUntil { agent.startsReceived == 1 })
    #expect(registrar.calls.isEmpty)
  }
}
