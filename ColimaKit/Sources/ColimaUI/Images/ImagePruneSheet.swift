import ColimaCore
import SwiftUI

struct ImagePruneSheet: View {
  let plan: ImagePrunePlan
  let approve: (_ includingOthers: Bool) -> Void
  let cancel: () -> Void
  @State private var includesOthers = false

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Text(
            "Deleted images can't be recovered; pull or build them again when you need them. Images any container uses, even a stopped one, are not listed.",
            bundle: #bundle)
        }
        Section(LocalizedStringResource("Untagged images", bundle: #bundle)) {
          if plan.untagged.isEmpty {
            Text("None", bundle: #bundle).foregroundStyle(.secondary)
          }
          ForEach(plan.untagged) { row($0) }
        }
        if !plan.others.isEmpty {
          Section {
            Toggle(isOn: $includesOthers) {
              Text("Also delete other unused images", bundle: #bundle)
            }
            ForEach(plan.others) { image in
              row(image).opacity(includesOthers ? 1 : 0.5)
            }
          } header: {
            Text("Other unused images", bundle: #bundle)
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle(LocalizedStringResource("Delete unused images?", bundle: #bundle))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(LocalizedStringResource("Cancel", bundle: #bundle), role: .cancel, action: cancel)
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(LocalizedStringResource("Delete", bundle: #bundle), role: .destructive) {
            approve(includesOthers)
          }
          .disabled(plan.targets(includingOthers: includesOthers).isEmpty)
        }
      }
    }
    .presentationSizing(.form)
  }

  private func row(_ image: ImageRow) -> some View {
    LabeledContent {
      Text(image.size, format: .byteCount(style: .file)).monospacedDigit()
    } label: {
      Text(verbatim: image.reference.displayName).lineLimit(1).truncationMode(.middle)
    }
  }
}

extension ImageReference {
  var displayName: String {
    switch self {
    case .tag: value
    case .imageID(let id):
      String((id.hasPrefix("sha256:") ? id.dropFirst("sha256:".count) : id[...]).prefix(12))
    }
  }
}
