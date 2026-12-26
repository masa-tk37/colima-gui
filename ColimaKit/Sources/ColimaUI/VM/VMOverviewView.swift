import ColimaCore
import SwiftUI

public struct VMOverviewView: View {
  private nonisolated static let sideBySideMinWidth: CGFloat = 720

  private let controller: VMController
  private let usageMonitor: VMUsageMonitor
  private let diskUsage: DiskUsageStore
  @State private var retryRecreateResult: RecreateRequestResult?
  @State private var dismissedFailureID: VMOperationFailure.ID?
  @State private var isWide = true

  /// - Parameter retryRecreateResult: initial value of what `requestRetryRecreate()` returned, so a static preview
  ///   can show it.
  public init(
    controller: VMController, usageMonitor: VMUsageMonitor, diskUsage: DiskUsageStore,
    retryRecreateResult: RecreateRequestResult? = nil
  ) {
    self.controller = controller
    self.usageMonitor = usageMonitor
    self.diskUsage = diskUsage
    _retryRecreateResult = State(initialValue: retryRecreateResult)
  }

  public var body: some View {
    let availability = controller.dockerAvailability
    Group {
      if case .colimaMissing(let searched) = availability {
        ColimaMissingView(searched: searched) {
          Task { await controller.redetectToolchain() }
        }
      } else {
        overview(availability: availability)
          .toolbar { toolbar }
      }
    }
    .navigationTitle(LocalizedStringResource("VM", bundle: #bundle))
  }

  private func overview(availability: DockerAvailability) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        VMStatusSummary(controller: controller, refresh: controller.refreshState)
        if let operation = controller.activeOperation {
          GroupBox {
            OperationOutputView(
              operation: operation, record: controller.latestRecord, showsLogButton: false,
              abort: { controller.abortOperation() })
          }
        }
        if let failure = controller.lastFailure, failure.id != dismissedFailureID {
          OperationFailureView(failure: failure, onDismiss: { dismissedFailureID = failure.id })
        }
        if controller.dataDiskMayRemain, availability.isAwaitingUserAction {
          DataDiskRecoveryView(
            canRetry: controller.canRetryRecreate,
            retryResult: retryRecreateResult,
            retry: requestRetryRecreate)
        }
        VMUsageCharts(monitor: usageMonitor, isSideBySide: isWide)
        DiskUsageSection(store: diskUsage, isDockerReady: controller.isDockerReady)
      }
      .padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .task(id: availability) { await diskUsage.refresh() }
    .onGeometryChange(for: Bool.self) {
      $0.size.width >= Self.sideBySideMinWidth
    } action: {
      isWide = $0
    }
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      ShowOperationLogButton()
    }
  }

  private func requestRetryRecreate() {
    Task { retryRecreateResult = await controller.requestRetryRecreate() }
  }
}

extension VMObservation {
  var isRunning: Bool {
    if case .present(let instance) = self { instance.runState.isRunning } else { false }
  }
}

extension VMRunState {
  var isBroken: Bool {
    if case .stopped(let rawStatus) = self { rawStatus == "Broken" } else { false }
  }
}
