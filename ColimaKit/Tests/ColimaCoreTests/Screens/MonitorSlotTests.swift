import Observation
import Testing

@testable import ColimaCore

@MainActor @Observable
private final class Probe {
  var running: [String] = []
  var log: [String] = []

  func body(_ name: String) async {
    running.append(name)
    log.append("run \(name)")
    try? await Task.sleep(for: .seconds(3600))
    running.removeAll { $0 == name }
  }

  func wait(until condition: @escaping @MainActor @Sendable () -> Bool) async {
    for await holds in Observations({ condition() }) where holds { return }
  }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MonitorSlotTests {
  private func start(_ slot: MonitorSlot, _ probe: Probe, _ name: String) -> Task<Void, Never> {
    Task {
      await slot.run {
        await probe.body(name)
      } onJoin: {
        probe.log.append("join \(name)")
      }
    }
  }

  @Test func aSecondCallerCatchesUpOnceAndTakesOverWhenTheFirstEnds() async {
    let slot = MonitorSlot()
    let probe = Probe()
    let first = start(slot, probe, "window")
    await probe.wait { probe.running == ["window"] }
    let second = start(slot, probe, "menu")
    await probe.wait { probe.log.contains("join menu") }
    #expect(probe.running == ["window"])

    first.cancel()
    await probe.wait { probe.running == ["menu"] }
    #expect(probe.log == ["run window", "join menu", "run menu"])
    second.cancel()
    await second.value
  }

  @Test func aCallerCancelledWhileWaitingNeverRuns() async {
    let slot = MonitorSlot()
    let probe = Probe()
    let first = start(slot, probe, "window")
    await probe.wait { probe.running == ["window"] }
    let second = start(slot, probe, "menu")
    await probe.wait { probe.log.contains("join menu") }
    second.cancel()
    await second.value

    first.cancel()
    await first.value
    let third = start(slot, probe, "again")
    await probe.wait { probe.running == ["again"] }
    #expect(probe.log == ["run window", "join menu", "run again"])
    third.cancel()
    await third.value
  }
}
