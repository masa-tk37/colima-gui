import Observation

@MainActor @Observable
public final class ContainerInspection {
  public var configuration: ResourceSnapshot<ContainerConfiguration> { refresher.snapshot }

  @ObservationIgnored private let engine: any DockerEngine
  @ObservationIgnored private let container: ContainerID
  @ObservationIgnored private let refresher = ListRefresher<ContainerConfiguration>()

  init(engine: any DockerEngine, container: ContainerID) {
    self.engine = engine
    self.container = container
  }

  public func refresh() async {
    await refresher.refresh { () async throws(DockerError) -> ContainerConfiguration in
      try await engine.inspectContainer(id: container).configuration
    }
  }
}
