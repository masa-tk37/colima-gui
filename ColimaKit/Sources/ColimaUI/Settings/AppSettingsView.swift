import ColimaCore
import SwiftUI

struct AppSettingsView: View {
  @AppStorage(OperationLogWindow.opensOnStartKey) private var opensLogOnStart = false
  @State private var confirmsRefresh = false

  let terminal: TerminalModel
  let agentRefresh: AgentRefreshModel

  var body: some View {
    Form {
      Section {
        Toggle(
          LocalizedStringResource(
            "Open the operation log when a VM operation starts", bundle: #bundle),
          isOn: $opensLogOnStart)
        Text("colima's output is always available from Window › Operation log.", bundle: #bundle)
          .font(.callout)
          .foregroundStyle(.secondary)
      } header: {
        Text("Operation log", bundle: #bundle)
      }
      TerminalSettingsSection(model: terminal)
      Section {
        Button {
          confirmsRefresh = true
        } label: {
          Text("Force Update Helper", bundle: #bundle)
        }
        .disabled(agentRefresh.status == .updating)
        .confirmationDialog(
          Text("Force update the background helper?", bundle: #bundle),
          isPresented: $confirmsRefresh,
          titleVisibility: .visible
        ) {
          Button(role: .destructive) {
            Task { await agentRefresh.forceRefresh() }
          } label: {
            Text("Force Update Helper", bundle: #bundle)
          }
        } message: {
          Text(
            "This can interrupt VM or machine operations that are in progress.",
            bundle: #bundle)
        }
        switch agentRefresh.status {
        case .idle:
          EmptyView()
        case .updating:
          ProgressView {
            Text("Updating the background helper…", bundle: #bundle)
          }
        case .updated:
          Text("The background helper was updated.", bundle: #bundle)
            .foregroundStyle(.secondary)
        case .failed(let message):
          Text(message).foregroundStyle(.red)
        }
      } header: {
        Text("Background Helper", bundle: #bundle)
      }
    }
    .formStyle(.grouped)
  }
}

#if DEBUG
  #Preview("App settings") {
    PreviewHost {
      await TerminalModelPreviews.make(.available).model
    } content: { terminal in
      AppSettingsView(terminal: terminal, agentRefresh: AgentRefreshModel(refresh: { nil }))
        .frame(width: 520)
    }
  }
#endif
