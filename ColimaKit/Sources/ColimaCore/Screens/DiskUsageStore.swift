import Foundation
import Observation

@MainActor @Observable
public final class DiskUsageStore {
  public var usage: ResourceSnapshot<DiskUsage> { refresher.snapshot }
  public private(set) var pendingConfirmation: ConfirmationRequest?
  public private(set) var isPruningBuildCache = false
  public private(set) var lastBuildCachePrune: BuildCachePruneOutcome?

  @ObservationIgnored private let engine: any DockerEngine
  @ObservationIgnored private let controller: VMController
  @ObservationIgnored private let refresher = ListRefresher<DiskUsage>()
  @ObservationIgnored private let operations = OperationTracker()

  public init(engine: any DockerEngine, controller: VMController) {
    self.engine = engine
    self.controller = controller
  }

  public func refresh() async {
    guard controller.isDockerReady else { return }
    let engine = engine
    await refresher.refresh { () async throws(DockerError) -> DiskUsage in
      try await engine.diskUsage()
    }
  }

  @discardableResult
  public func requestBuildCachePrune() -> Bool {
    guard controller.isDockerReady, !isPruningBuildCache else { return false }
    pendingConfirmation = ConfirmationRequest(
      intent: .pruneBuildCache,
      origin: .window,
      title: String(localized: "Delete the build cache?", bundle: #bundle),
      message: String(
        localized:
          "All build cache not in use is deleted and cannot be recovered. The next image builds run every step again and take longer. Images and containers are not affected.",
        bundle: #bundle),
      itemGroups: [],
      confirmLabel: String(localized: "Delete", bundle: #bundle))
    return true
  }

  public func dismissConfirmation() {
    pendingConfirmation = nil
  }

  @discardableResult
  public func confirm(id: ConfirmationRequest.ID) -> ConfirmationOutcome {
    guard let request = pendingConfirmation, request.id == id, request.intent == .pruneBuildCache
    else { return .notPending }
    pendingConfirmation = nil
    guard controller.isDockerReady else {
      ColimaLog.docker.info("build cache deletion discarded: Docker is not ready")
      return .dockerNotReady(.delete)
    }
    isPruningBuildCache = true
    lastBuildCachePrune = nil
    operations.track { [self] in
      do throws(DockerError) {
        lastBuildCachePrune = .reclaimed(bytes: try await engine.pruneBuildCache())
      } catch {
        lastBuildCachePrune = .failed(error.displayMessage)
      }
      isPruningBuildCache = false
      await refresh()
    }
    return .started
  }

  func awaitOperations() async {
    await operations.awaitAll()
  }
}
