import Testing

@testable import ColimaCore
@testable import ColimaUI

@MainActor
@Suite struct MenuBarContainersTests {
  @Test func onlyRunningContainersAreListed() {
    let shown = MenuBarContainers.shown(PreviewSampleData.containers, failures: [:])
    #expect(!shown.isEmpty)
    #expect(shown.allSatisfy { $0.state.isRunning })
  }

  @Test func aContainerWhoseRestartFailedStaysListedButOneThatFailedToStartDoesNot() throws {
    let stopped = try #require(PreviewSampleData.containers.first { !$0.state.isRunning })
    let restart = failure(of: .restart, on: stopped)
    #expect(
      MenuBarContainers.shown([stopped], failures: [stopped.id: restart]).map(\.id) == [stopped.id])
    let start = failure(of: .start, on: stopped)
    #expect(MenuBarContainers.shown([stopped], failures: [stopped.id: start]).isEmpty)
  }

  private func failure(of action: ContainerAction, on container: ContainerSummary)
    -> ContainerOperationFailure
  {
    ContainerOperationFailure(operation: .action(action), message: "boom")
  }
}
