import Testing

@testable import ColimaCore

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AgentRefreshModelTests {
  @Test func aSecondRequestWhileUpdatingDoesNotRefreshAgain() async {
    let gate = ArrivalGate()
    let model = AgentRefreshModel(refresh: {
      await gate.pass()
      return nil
    })

    let first = Task { await model.forceRefresh() }
    await gate.waitForArrivals(1)
    #expect(model.status == .updating)

    await model.forceRefresh()
    #expect(gate.arrivals == 1)
    #expect(model.status == .updating)

    gate.open()
    await first.value
    #expect(model.status == .updated)
  }

  @Test func aReturnedMessageIsReportedAsFailure() async {
    let model = AgentRefreshModel(refresh: { "could not register" })

    await model.forceRefresh()

    #expect(model.status == .failed("could not register"))
  }

  @Test func startsIdle() {
    let model = AgentRefreshModel(refresh: { nil })
    #expect(model.status == .idle)
  }
}
