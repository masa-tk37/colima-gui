import Foundation
import Testing

@testable import ColimaCore

private func image(_ id: String, _ tags: [String] = []) -> ImageSummary {
  ImageSummary(id: id, repoTags: tags, size: 10, created: Date(timeIntervalSince1970: 0))
}

@MainActor
private struct Harness {
  let cli = FakeColimaCLI()
  let engine = FakeDockerEngine()
  let controller: VMController
  let store: ImageStore

  init() async {
    controller = VMController(cli: cli, files: InMemoryColimaFileStore())
    cli.configure { $0.listDefault = [.success(.present(instance(running: true)))] }
    engine.configure {
      $0.images = .success([image("dangling"), image("web", ["web:1", "web:2"])])
      $0.danglingImageIDs = .success(["dangling"])
    }
    store = ImageStore(engine: engine, controller: controller)
    await controller.redetectToolchain()
  }

  func stopVM() async {
    cli.configure { $0.listDefault = [.success(.present(instance(running: false)))] }
    await controller.refreshNow()
  }

  var removed: [ImageReference] {
    engine.calls.compactMap { if case .removeImage(let reference) = $0 { reference } else { nil } }
  }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ImageStorePruneTests {
  @Test func requestingAsksWithoutDeletingAnything() async throws {
    let harness = await Harness()
    #expect(await harness.store.requestPrune() == .confirmationRequested)
    let plan = try #require(harness.store.pendingPrune)
    #expect(plan.untagged.map(\.imageID) == ["dangling"])
    #expect(plan.others.count == 2)
    #expect(harness.removed.isEmpty)
  }

  @Test func onlyUntaggedImagesAreDeletedUnlessTheRestIsChosen() async throws {
    let harness = await Harness()
    await harness.store.requestPrune()
    let id = try #require(harness.store.pendingPrune?.id)
    #expect(harness.store.confirmPrune(id: id, includingOthers: false) == .started)
    await harness.store.awaitOperations()
    #expect(harness.removed == [.imageID("dangling")])
    #expect(harness.store.lastPruneReport?.deletedCount == 1)
  }

  @Test func oneApprovalDeletesOnce() async throws {
    let harness = await Harness()
    await harness.store.requestPrune()
    let id = try #require(harness.store.pendingPrune?.id)
    #expect(harness.store.confirmPrune(id: id, includingOthers: false) == .started)
    #expect(harness.store.confirmPrune(id: id, includingOthers: true) == .notPending)
    await harness.store.awaitOperations()
    #expect(harness.removed.count == 1)
  }

  @Test func aDismissedPlanCannotBeConfirmed() async throws {
    let harness = await Harness()
    await harness.store.requestPrune()
    let id = try #require(harness.store.pendingPrune?.id)
    harness.store.dismissPrune()
    #expect(harness.store.confirmPrune(id: id, includingOthers: true) == .notPending)
    #expect(harness.removed.isEmpty)
  }

  @Test func theReportCarriesTheMeasuredSpaceAndCountsAPartlyFailedImageAsKept() async throws {
    let harness = await Harness()
    let failing = ImageReference.tag(repository: "web", tag: "2")
    harness.engine.configure {
      $0.imageRemovalFailures[failing] = .api(status: 409, message: "in use")
      $0.imageDiskUsage = [.success(900), .success(650)]
    }
    await harness.store.requestPrune()
    let id = try #require(harness.store.pendingPrune?.id)
    harness.store.confirmPrune(id: id, includingOthers: true)
    await harness.store.awaitOperations()

    let report = try #require(harness.store.lastPruneReport)
    #expect(report.deletedCount == 1)
    #expect(report.reclaimedBytes == 250)
    #expect(report.failures.keys.map(\.value) == ["web:2"])
    #expect(harness.store.removing.isEmpty)
    #expect(!harness.store.isPruning)
  }

  @Test func unreadableDiskUsageLeavesTheSpaceUnknownButStillDeletes() async throws {
    let harness = await Harness()
    harness.engine.configure { $0.imageDiskUsage = [.failure(.timedOut)] }
    await harness.store.requestPrune()
    let id = try #require(harness.store.pendingPrune?.id)
    harness.store.confirmPrune(id: id, includingOthers: false)
    await harness.store.awaitOperations()
    #expect(harness.store.lastPruneReport?.reclaimedBytes == nil)
    #expect(harness.removed.count == 1)
  }

  @Test func nothingUnusedAsksNothing() async {
    let harness = await Harness()
    harness.engine.configure { $0.images = .success([]) }
    #expect(await harness.store.requestPrune() == .nothingToPrune)
    #expect(harness.store.pendingPrune == nil)
    #expect(harness.store.pruneRequestError == nil)
  }

  @Test func anUnreadableContainerListBlocksThePruneInsteadOfTreatingEveryImageAsUnused() async {
    let harness = await Harness()
    harness.engine.configure { $0.containers = .failure(.timedOut) }
    #expect(await harness.store.requestPrune() == .nothingToPrune)
    #expect(harness.store.pendingPrune == nil)
    #expect(harness.store.pruneRequestError != nil)
  }

  @Test func anApprovalAfterTheVMStoppedDeletesNothing() async throws {
    let harness = await Harness()
    await harness.store.requestPrune()
    let id = try #require(harness.store.pendingPrune?.id)
    await harness.stopVM()
    #expect(harness.store.confirmPrune(id: id, includingOthers: true) == .dockerNotReady(.delete))
    #expect(harness.removed.isEmpty)
  }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DiskUsageStoreTests {
  private func makeStore(_ harness: Harness) -> DiskUsageStore {
    DiskUsageStore(engine: harness.engine, controller: harness.controller)
  }

  @Test func pruningNeedsAnApprovalAndReportsWhatTheEngineReclaimed() async throws {
    let harness = await Harness()
    harness.engine.configure { $0.buildCachePrune = .success(2_000) }
    let store = makeStore(harness)

    #expect(store.requestBuildCachePrune())
    #expect(!harness.engine.calls.contains(.pruneBuildCache))
    let request = try #require(store.pendingConfirmation)
    #expect(request.intent == .pruneBuildCache)
    #expect(store.confirm(id: request.id) == .started)
    #expect(store.confirm(id: request.id) == .notPending)
    #expect(!store.requestBuildCachePrune())
    await store.awaitOperations()

    #expect(store.lastBuildCachePrune == .reclaimed(bytes: 2_000))
    #expect(!store.isPruningBuildCache)
    #expect(harness.engine.calls.filter { $0 == .pruneBuildCache }.count == 1)
    #expect(harness.engine.calls.last == .diskUsage)
  }

  @Test func aFailedPruneKeepsTheEngineMessage() async throws {
    let harness = await Harness()
    harness.engine.configure { $0.buildCachePrune = .failure(.api(status: 500, message: "busy")) }
    let store = makeStore(harness)
    store.requestBuildCachePrune()
    store.confirm(id: try #require(store.pendingConfirmation?.id))
    await store.awaitOperations()
    guard case .failed(let message) = store.lastBuildCachePrune else {
      Issue.record("expected a failure")
      return
    }
    #expect(message.contains("busy"))
  }

  @Test func nothingIsReadOrPrunedWhileDockerIsNotReady() async throws {
    let harness = await Harness()
    let store = makeStore(harness)
    store.requestBuildCachePrune()
    let id = try #require(store.pendingConfirmation?.id)
    await harness.stopVM()
    #expect(store.confirm(id: id) == .dockerNotReady(.delete))
    await store.refresh()
    #expect(!store.requestBuildCachePrune())
    #expect(!harness.engine.calls.contains(.diskUsage))
    #expect(!harness.engine.calls.contains(.pruneBuildCache))
  }
}
