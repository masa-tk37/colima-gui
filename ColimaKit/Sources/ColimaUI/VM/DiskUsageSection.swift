import ColimaCore
import SwiftUI

struct DiskUsageSection: View {
  let store: DiskUsageStore
  let isDockerReady: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      // Always mounted: a confirmation left open when the VM stops would otherwise reappear on the next start.
      ConfirmationPresenter(
        origin: .window,
        request: store.pendingConfirmation,
        confirm: { store.confirm(id: $0) },
        dismiss: { store.dismissConfirmation() })
      if isDockerReady {
        header
        details
      }
    }
  }

  private var header: some View {
    HStack(spacing: 8) {
      Text("Disk usage", bundle: #bundle)
        .font(.headline)
      Button(LocalizedStringResource("Refresh", bundle: #bundle), systemImage: "arrow.clockwise") {
        Task { await store.refresh() }
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      .disabled(store.usage.isRefreshing)
      if store.usage.isRefreshing { ProgressView().controlSize(.small) }
    }
  }

  private var details: some View {
    GroupBox {
      VStack(alignment: .leading, spacing: 10) {
        if let usage = store.usage.value {
          DiskUsageBreakdown(usage: usage, store: store)
        } else if store.usage.error == nil {
          Text("Loading…", bundle: #bundle).foregroundStyle(.secondary)
        }
        if let error = store.usage.error {
          let reason = error.displayMessage
          InlineErrorRow(
            summary: LocalizedStringResource(
              "Couldn't load the disk usage: \(reason)", bundle: #bundle),
            reason: reason)
        }
        pruneStatus
      }
      .padding(4)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  @ViewBuilder
  private var pruneStatus: some View {
    if store.isPruningBuildCache {
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("Deleting the build cache…", bundle: #bundle)
      }
    } else if let outcome = store.lastBuildCachePrune {
      switch outcome {
      case .reclaimed(let bytes):
        Label {
          Text(
            "Deleted the build cache. Space reclaimed: \(bytes, format: .byteCount(style: .file)).",
            bundle: #bundle)
        } icon: {
          Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        }
      case .failed(let message):
        Label {
          Text("Couldn't delete the build cache: \(message)", bundle: #bundle)
            .textSelection(.enabled)
        } icon: {
          Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
        }
      }
    }
  }
}
