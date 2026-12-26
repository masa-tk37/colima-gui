extension ImageStore {
  @discardableResult
  public func requestPrune() async -> PruneRequestResult {
    guard controller.isDockerReady, !isPruning else { return .nothingToPrune }
    pruneRequestError = nil
    lastPruneReport = nil
    let plan: ImagePrunePlan
    do {
      let images = try await engine.listImages()
      let danglingIDs = try await engine.danglingImageIDs()
      // Read last, so a container created meanwhile protects its image.
      let usedIDs = Set(try await engine.listContainers().map(\.imageID))
      plan = ImagePrunePlan(images: images, danglingIDs: danglingIDs, usedIDs: usedIDs)
    } catch {
      if error != .cancelled { pruneRequestError = error.displayMessage }
      return .nothingToPrune
    }
    guard !plan.isEmpty, controller.isDockerReady, !isPruning else { return .nothingToPrune }
    pendingPrune = plan
    return .confirmationRequested
  }

  public func dismissPrune() {
    pendingPrune = nil
  }

  @discardableResult
  public func confirmPrune(id: ImagePrunePlan.ID, includingOthers: Bool) -> ConfirmationOutcome {
    guard let plan = pendingPrune, plan.id == id else { return .notPending }
    pendingPrune = nil
    let rows = plan.targets(includingOthers: includingOthers)
    let references = rows.map(\.reference)
    guard controller.isDockerReady else {
      ColimaLog.docker.info("image prune discarded: Docker is not ready")
      return .dockerNotReady(.delete)
    }
    guard !isPruning, removing.isDisjoint(with: references) else {
      ColimaLog.docker.info("image prune discarded: another deletion is running")
      return .anotherDeletionInProgress
    }
    guard !references.isEmpty else { return .notPending }
    removing.formUnion(references)
    isPruning = true
    operations.track { [self] in
      await prune(rows)
      isPruning = false
      await refresh()
    }
    return .started
  }

  /// Never forces, so an image that a container started using after the confirmation fails at the engine and is
  /// reported on its own.
  private func prune(_ rows: [ImageRow]) async {
    let before = await imageBytes()
    var failures: [ImageReference: String] = [:]
    for reference in rows.map(\.reference) {
      do throws(DockerError) {
        try await engine.removeImage(reference)
      } catch {
        failures[reference] = error.displayMessage
      }
      removing.remove(reference)
    }
    let after = await imageBytes()
    // An image with several tags has several rows and is gone only when all of them are.
    let kept = Set(rows.filter { failures[$0.reference] != nil }.map(\.imageID))
    let deletedCount = Set(rows.map(\.imageID)).subtracting(kept).count
    let reclaimed = before.flatMap { before in after.map { max(0, before - $0) } }
    lastPruneReport = ImagePruneReport(
      deletedCount: deletedCount, reclaimedBytes: reclaimed, failures: failures)
  }

  private func imageBytes() async -> Int64? {
    do throws(DockerError) {
      return try await engine.imageDiskUsage().totalBytes
    } catch {
      ColimaLog.docker.info("image disk usage unavailable for the prune report")
      return nil
    }
  }
}
