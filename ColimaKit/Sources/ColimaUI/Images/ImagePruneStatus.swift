import ColimaCore
import SwiftUI

struct ImagePruneStatus: View {
  let store: ImageStore
  let pruneRequestResult: PruneRequestResult?

  var body: some View {
    PruneStatusStrip(
      isPruning: store.isPruning,
      runningText: LocalizedStringResource("Deleting unused images…", bundle: #bundle),
      requestError: store.pruneRequestError,
      outcome: store.lastPruneReport.map { ImagePruneReportCard(report: $0) },
      showsNothingToPrune: pruneRequestResult == .nothingToPrune,
      nothingToPruneDetail: LocalizedStringResource("There are no unused images.", bundle: #bundle)
    )
  }
}

private struct ImagePruneReportCard: View {
  let report: ImagePruneReport

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Label {
        if let bytes = report.reclaimedBytes {
          Text(
            "Deleted \(report.deletedCount) images. Space reclaimed: \(bytes, format: .byteCount(style: .file)).",
            bundle: #bundle)
        } else {
          Text(
            "Deleted \(report.deletedCount) images. The space reclaimed could not be measured.",
            bundle: #bundle)
        }
      } icon: {
        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
      }
      if !report.failures.isEmpty {
        PruneFailureList(
          failures: report.failures.map { (name: $0.key.displayName, message: $0.value) }
            .sorted { $0.name < $1.name })
      }
    }
  }
}
