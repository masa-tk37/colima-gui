import Foundation
import Synchronization
import Testing

@testable import ColimaCore

private final class StubAddressSource: GuestAddressSource {
  let leases: [String: String]
  let reads = Mutex(0)

  init(_ leases: [String: String]) { self.leases = leases }

  func leasedIPv4ByMAC() async -> [String: String] {
    reads.withLock { $0 += 1 }
    return leases
  }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MachineControllerAddressTests {
  private func instance(
    _ name: String, _ runState: MachineRunState, mac: String?
  ) throws -> MachineInstance {
    MachineInstance(
      name: try MachineName.parse(name, limaHomeUTF8Count: 20).get(), runState: runState, cpus: 2,
      memoryBytes: 4 << 30, diskBytes: 10 << 30, mounts: [], templateID: "ubuntu",
      vzNAT: mac.map { VZNATNetwork(macAddress: $0) })
  }

  private func controller(
    _ instances: [MachineInstance], source: StubAddressSource
  ) async -> MachineController {
    let cli = FakeLimaCLI()
    cli.configure {
      $0.listInstances = [.success(LimaListing(machines: instances, unownedMachineKeys: []))]
    }
    let controller = MachineController(cli: cli, addressSource: source)
    await controller.refreshNow()
    return controller
  }

  @Test func onlyARunningMachineWithAVZNATLeaseShowsAnAddress() async throws {
    let source = StubAddressSource([
      "52:55:55:0a:0b:0c": "192.168.64.3", "52:55:55:0a:0b:0d": "192.168.64.4",
    ])
    let machines = [
      try instance("up", .running, mac: "52:55:55:0A:0B:0C"),
      try instance("down", .stopped, mac: "52:55:55:0a:0b:0d"),
      try instance("plain", .running, mac: nil),
    ]

    let rows = await controller(machines, source: source).rows()

    #expect(rows.map(\.ipAddress) == ["192.168.64.3", nil, nil])
  }

  @Test func leasesAreNotReadWhenNoRunningMachineHasVZNAT() async throws {
    let source = StubAddressSource(["52:55:55:0a:0b:0c": "192.168.64.3"])

    _ = await controller([try instance("down", .stopped, mac: "52:55:55:0a:0b:0c")], source: source)

    #expect(source.reads.withLock { $0 } == 0)
  }
}
