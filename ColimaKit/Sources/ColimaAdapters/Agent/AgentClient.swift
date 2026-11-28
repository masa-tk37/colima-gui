import ColimaCore
import ColimaProcess
import Foundation
import Synchronization

/// Every run ends with exactly one terminal event, whichever arrives first:
/// the agent's own `exited`/`launchFailed`, a rejected `start`, a lost connection, or no answer to `start` in time.
public final class AgentClient: VMCommandLauncher, MachineCommandLauncher, Sendable {
  private enum RunRegistration {
    case registered
    case updating
    case linkLost
  }

  private struct PendingRun {
    let continuation: AsyncStream<ProcessEvent>.Continuation
    let generation: Int
    var accepted = false

    var lostEvent: ProcessEvent {
      .launchFailed(reason: accepted ? AgentMessages.helperStopped : AgentMessages.resultUnknown)
    }
  }

  private struct Link {
    let connection: NSXPCConnection
    let generation: Int
  }

  private struct State {
    var forceUpdating = false
    var link: Link?
    var nextGeneration = 0
    var runs: [UUID: PendingRun] = [:]
  }

  private let state = Mutex(State())
  private let makeConnection: @Sendable () -> NSXPCConnection
  private let acceptTimeout: Duration
  /// Anonymous XPC fixtures can omit the build check.
  private let readExpectedBuild: (@Sendable () -> String?)?
  private let expectedBuildCache = Mutex<String?>(nil)
  private let updaterStorage = Mutex<AgentUpdater?>(nil)
  private let registrar: AgentUpdater.Registrar
  private let updateRetryInterval: Duration

  init(
    makeConnection: @escaping @Sendable () -> NSXPCConnection,
    acceptTimeout: Duration,
    expectedBuild: (@Sendable () -> String?)?,
    registrar: AgentUpdater.Registrar,
    updateRetryInterval: Duration = .seconds(60)
  ) {
    self.makeConnection = makeConnection
    self.acceptTimeout = acceptTimeout
    self.readExpectedBuild = expectedBuild
    self.registrar = registrar
    self.updateRetryInterval = updateRetryInterval
  }

  public var updater: AgentUpdater {
    updaterStorage.withLock { stored in
      if let stored { return stored }
      let updater = AgentUpdater(
        registrar: registrar,
        probe: { [weak self] in await self?.runningBuild() ?? .unreachable },
        prepareForUpdate: { [weak self] in await self?.prepareForUpdate() ?? .unreachable },
        resetConnection: { [weak self] in self?.resetConnection() },
        setForceUpdating: { [weak self] updating in
          self?.state.withLock { $0.forceUpdating = updating }
        },
        bundledBuildIsReadable: { [weak self] in self?.bundledBuildIsUnreadable != true },
        retryInterval: updateRetryInterval)
      stored = updater
      return updater
    }
  }

  package func run(_ command: VMCommand) async -> VMCommandRun {
    await send(.colima(command))
  }

  package func run(_ command: MachineCommand) async -> VMCommandRun {
    await send(.machine(command))
  }

  /// An older agent would drop the connection and fail every run on it, so one that does not speak this protocol version is not asked.
  package func activeRuns() async -> [AgentRunSummary]? {
    guard let connection = await currentVersionConnection() else { return nil }
    let data = await call(connection, onError: nil as Data?) { proxy, reply in
      proxy.activeRuns { reply($0) }
    }
    return data.flatMap { try? JSONDecoder().decode([AgentRunSummary].self, from: $0) }
  }

  /// Absent from `state.runs`, so the agent finds the run by `runID`.
  package func terminateEarlierRun(runID: UUID) async -> Bool {
    guard let connection = await currentVersionConnection() else { return false }
    return await call(connection, onError: false) { proxy, reply in
      proxy.terminate(runID: runID) { reply($0) }
    }
  }

  public func runningBuild() async -> RunningAgent {
    await runningBuild(on: currentLink().connection)
  }

  private func runningBuild(on connection: NSXPCConnection) async -> RunningAgent {
    if bundledBuildIsUnreadable { return .bundledBuildUnreadable }
    let expectedBuild = cachedExpectedBuild()

    let version = await call(connection, onError: nil) { proxy, reply in
      proxy.hello { reply($0) }
    }
    guard let version else { return .unreachable }
    guard version == AgentXPC.protocolVersion else { return .stale }
    guard let expectedBuild else { return .current }
    let build = await call(connection, onError: nil as String?) { proxy, reply in
      proxy.identify { reply($0) }
    }
    guard let build else { return .unreachable }
    return build == expectedBuild ? .current : .stale
  }

  private var bundledBuildIsUnreadable: Bool {
    readExpectedBuild != nil && cachedExpectedBuild() == nil
  }

  /// Read outside the lock: hashing the agent takes a disk read, and racing reads produce the same value.
  private func cachedExpectedBuild() -> String? {
    guard let readExpectedBuild else { return nil }
    if let cached = expectedBuildCache.withLock({ $0 }) { return cached }
    guard let build = readExpectedBuild() else { return nil }
    expectedBuildCache.withLock { $0 = build }
    return build
  }

  private func currentVersionConnection() async -> NSXPCConnection? {
    guard AgentMessages.refusal(for: registrar.status()) == nil else { return nil }
    let connection = currentLink().connection
    let version = await call(connection, onError: nil) { proxy, reply in
      proxy.hello { reply($0) }
    }
    return version == AgentXPC.protocolVersion ? connection : nil
  }

  private func send(_ agentCommand: AgentCommand) async -> VMCommandRun {
    let runID = UUID()
    let (events, continuation) = AsyncStream.makeStream(of: ProcessEvent.self)
    // The run keeps the client alive: callbacks reach it only through weak references held by the connection.
    let run = VMCommandRun(events: events, terminate: { await self.terminate(runID) })

    let fail = { (reason: String) -> VMCommandRun in
      continuation.yield(.launchFailed(reason: reason))
      continuation.finish()
      return run
    }
    let failAndUpdate = { (message: String, update: Bool) async -> VMCommandRun in
      if update { await self.updater.ensureCurrent() }
      return fail(AgentMessages.explained(message, failure: await self.updater.lastFailure))
    }
    if state.withLock({ $0.forceUpdating }) {
      return fail(AgentMessages.rejected(.updating))
    }
    let registration = registrar.status()
    if let refusal = AgentMessages.refusal(for: registration) {
      return await failAndUpdate(refusal, registration == .notRegistered)
    }
    guard let payload = try? JSONEncoder().encode(agentCommand) else {
      return fail(AgentMessages.rejected(.undecodableCommand))
    }

    // A stale agent would run old code, and one that rejects this app answers nothing; both are replaced first.
    let link = currentLink()
    switch await runningBuild(on: link.connection) {
    case .current:
      break
    case .stale:
      return await failAndUpdate(AgentMessages.staleHelper, true)
    case .unreachable:
      return await failAndUpdate(AgentMessages.helperUnreachable, true)
    case .bundledBuildUnreadable:
      return fail(AgentMessages.bundledBuildUnreadable)
    }

    let runRegistration = state.withLock { state -> RunRegistration in
      guard !state.forceUpdating else { return .updating }
      guard state.link?.generation == link.generation else { return .linkLost }
      state.runs[runID] = PendingRun(continuation: continuation, generation: link.generation)
      return .registered
    }
    switch runRegistration {
    case .registered: break
    case .updating: return fail(AgentMessages.rejected(.updating))
    case .linkLost: return await failAndUpdate(AgentMessages.helperUnreachable, true)
    }
    let proxy =
      link.connection.remoteObjectProxyWithErrorHandler { [weak self] _ in
        self?.finish(runID) { $0.lostEvent }
      } as? any ColimaAgentProtocol
    let target = agentCommand.target
    proxy?.start(runID: runID, command: payload) { [weak self] raw in
      self?.startReplied(
        runID, reply: AgentStartReply(rawValue: raw) ?? .undecodableCommand, target: target)
    }
    Task {
      try? await Task.sleep(for: acceptTimeout)
      expireIfUnaccepted(runID)
    }
    return run
  }

  public func prepareForUpdate() async -> UpdateReadiness {
    await call(currentLink().connection, onError: .unreachable) { proxy, reply in
      proxy.prepareForUpdate { reply($0 ? .idle : .busy) }
    }
  }

  private func terminate(_ runID: UUID) async -> Bool {
    let connection = state.withLock { state -> NSXPCConnection? in
      guard let run = state.runs[runID], let link = state.link, link.generation == run.generation
      else { return nil }
      return link.connection
    }
    guard let connection else { return false }
    return await call(connection, onError: false) { proxy, reply in
      proxy.terminate(runID: runID) { reply($0) }
    }
  }

  private func currentLink() -> Link {
    state.withLock { state in
      if let link = state.link { return link }
      let generation = state.nextGeneration
      state.nextGeneration += 1
      let connection = makeConnection()
      connection.remoteObjectInterface = NSXPCInterface(with: ColimaAgentProtocol.self)
      connection.exportedInterface = NSXPCInterface(with: ColimaAgentClientProtocol.self)
      connection.exportedObject = CallbackReceiver { [weak self] runID, event in
        self?.deliver(runID, event)
      }
      connection.interruptionHandler = { [weak self] in self?.connectionLost(generation) }
      connection.invalidationHandler = { [weak self] in self?.connectionLost(generation) }
      connection.resume()
      let link = Link(connection: connection, generation: generation)
      state.link = link
      return link
    }
  }

  private func resetConnection() {
    if let generation = state.withLock({ $0.link?.generation }) {
      connectionLost(generation)
    }
  }

  /// The agent may have died mid-run; whatever it was doing to the VM may still be under way, so runs fail rather than retry.
  private func connectionLost(_ generation: Int) {
    let (lost, connection) = state.withLock { state in
      let lost = state.runs.values.filter { $0.generation == generation }
        .map { ($0.continuation, $0.lostEvent) }
      state.runs = state.runs.filter { $0.value.generation != generation }
      guard state.link?.generation == generation else { return (lost, nil as NSXPCConnection?) }
      defer { state.link = nil }
      return (lost, state.link?.connection)
    }
    for (continuation, event) in lost {
      continuation.yield(event)
      continuation.finish()
    }
    connection?.invalidate()
  }

  /// Falls back after `acceptTimeout` too: an agent that never answers (a stale build, a hung process) gets no error.
  private func call<Reply: Sendable>(
    _ connection: NSXPCConnection,
    onError fallback: Reply,
    _ body:
      @escaping @Sendable (any ColimaAgentProtocol, @escaping @Sendable (Reply) -> Void) -> Void
  ) async -> Reply {
    let timeout = acceptTimeout
    return await withCheckedContinuation { continuation in
      let once = ResumeOnce(continuation)
      Task {
        try? await Task.sleep(for: timeout)
        once.resume(fallback)
      }
      let proxy = connection.remoteObjectProxyWithErrorHandler { _ in once.resume(fallback) }
      guard let proxy = proxy as? any ColimaAgentProtocol else {
        once.resume(fallback)
        return
      }
      body(proxy) { once.resume($0) }
    }
  }

  private func deliver(_ runID: UUID, _ event: ProcessEvent) {
    guard case .output = event else {
      finish(runID, with: event)
      return
    }
    state.withLock { state in
      guard state.runs[runID] != nil else { return }
      state.runs[runID]?.accepted = true
      state.runs[runID]?.continuation.yield(event)
    }
  }

  private func startReplied(_ runID: UUID, reply: AgentStartReply, target: AgentTarget) {
    guard reply == .accepted else {
      finish(runID, with: .launchFailed(reason: AgentMessages.rejected(reply, for: target)))
      return
    }
    state.withLock { $0.runs[runID]?.accepted = true }
  }

  private func expireIfUnaccepted(_ runID: UUID) {
    let unaccepted = state.withLock { $0.runs[runID].map { !$0.accepted } ?? false }
    if unaccepted { finish(runID, with: .launchFailed(reason: AgentMessages.resultUnknown)) }
  }

  private func finish(_ runID: UUID, with event: ProcessEvent) {
    finish(runID) { _ in event }
  }

  /// Yields under the lock so a terminal event can never overtake an output line of the same run.
  private func finish(_ runID: UUID, with makeEvent: (PendingRun) -> ProcessEvent) {
    state.withLock { state in
      guard let run = state.runs.removeValue(forKey: runID) else { return }
      run.continuation.yield(makeEvent(run))
      run.continuation.finish()
    }
  }
}
