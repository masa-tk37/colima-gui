#if DEBUG
  import ColimaCore

  @MainActor
  enum DiskUsageStorePreviews {
    enum Scenario: Sendable, Equatable, CaseIterable {
      case loaded
      case failed
      case pendingPrune
      case pruned
    }

    static func make(
      _ scenario: Scenario, controller: VMController
    ) async -> DiskUsageStore {
      let engine = PreviewDockerEngine()
      if scenario == .failed { engine.configure { $0.diskUsage = .failure(.timedOut) } }
      let store = DiskUsageStore(engine: engine, controller: controller)
      await store.refresh()
      switch scenario {
      case .loaded, .failed: break
      case .pendingPrune: store.requestBuildCachePrune()
      case .pruned:
        store.requestBuildCachePrune()
        if let id = store.pendingConfirmation?.id { store.confirm(id: id) }
        await PreviewSettle.until("build cache prune finished") {
          store.lastBuildCachePrune != nil && !store.isPruningBuildCache
        }
      }
      return store
    }
  }
#endif
