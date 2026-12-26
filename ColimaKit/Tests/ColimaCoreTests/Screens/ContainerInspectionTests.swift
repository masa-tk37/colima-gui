import Testing

@testable import ColimaCore

private let web = ContainerID(rawValue: "web")

@MainActor
struct ContainerInspectionTests {
  @Test func refreshLoadsTheConfiguration() async {
    let engine = FakeDockerEngine()
    let configuration = ContainerConfiguration(command: ["nginx"], workingDirectory: "/srv")
    engine.configure {
      $0.containerDetails[web] = .success(
        ContainerDetail(
          id: web, hasTTY: false, isRunning: true, networkNames: [], configuration: configuration))
    }
    let inspection = ContainerSessionFactory(engine: engine).makeInspection(for: web)

    await inspection.refresh()

    #expect(inspection.configuration.value == configuration)
    #expect(engine.calls == [.inspectContainer(web)])
  }

  @Test func aFailedRefreshKeepsTheLastConfiguration() async {
    let engine = FakeDockerEngine()
    engine.configure {
      $0.containerDetails[web] = .success(
        ContainerDetail(id: web, hasTTY: false, isRunning: true, networkNames: []))
    }
    let inspection = ContainerSessionFactory(engine: engine).makeInspection(for: web)
    await inspection.refresh()
    engine.configure { $0.containerDetails[web] = .failure(.timedOut) }

    await inspection.refresh()

    #expect(inspection.configuration.value == ContainerConfiguration())
    #expect(inspection.configuration.error == .timedOut)
  }
}
