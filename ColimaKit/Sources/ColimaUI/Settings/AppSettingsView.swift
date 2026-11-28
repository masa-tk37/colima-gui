import ColimaCore
import SwiftUI

/// VM settings are a sidebar screen (`VMSettingsView`), not here.
public struct AppSettingsView: View {
  private enum RefreshStatus: Equatable {
    case idle
    case updating
    case updated
    case failed(String)
  }

  @AppStorage(OperationLogWindow.opensOnStartKey) private var opensLogOnStart = false
  @State private var confirmsRefresh = false
  @State private var refreshStatus = RefreshStatus.idle

  private let terminal: TerminalModel
  private let forceRefreshAgent: (@MainActor () async -> String?)?

  public init(
    terminal: TerminalModel, forceRefreshAgent: (@MainActor () async -> String?)? = nil
  ) {
    self.terminal = terminal
    self.forceRefreshAgent = forceRefreshAgent
  }

  public var body: some View {
    Form {
      Toggle(
        LocalizedStringResource(
          "Open the operation log when a VM operation starts", bundle: #bundle),
        isOn: $opensLogOnStart)
      Text("colima's output is always available from Window › Operation log.", bundle: #bundle)
        .font(.callout)
        .foregroundStyle(.secondary)
      TerminalSettingsSection(model: terminal)
      if let forceRefreshAgent {
        Section {
          Button {
            confirmsRefresh = true
          } label: {
            Text("Force Update Helper", bundle: #bundle)
          }
          .disabled(refreshStatus == .updating)
          .confirmationDialog(
            Text("Force update the background helper?", bundle: #bundle),
            isPresented: $confirmsRefresh,
            titleVisibility: .visible
          ) {
            Button(role: .destructive) {
              refreshStatus = .updating
              Task {
                let failure = await forceRefreshAgent()
                refreshStatus = failure.map(RefreshStatus.failed) ?? .updated
              }
            } label: {
              Text("Force Update Helper", bundle: #bundle)
            }
          } message: {
            Text(
              "This can interrupt VM or machine operations that are in progress.",
              bundle: #bundle)
          }
          switch refreshStatus {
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
    }
    .formStyle(.grouped)
    .frame(width: 460)
    .fixedSize(horizontal: false, vertical: true)
  }
}

#if DEBUG
  #Preview("App settings") {
    PreviewHost {
      await TerminalModelPreviews.make(.available).model
    } content: { terminal in
      AppSettingsView(terminal: terminal)
    }
  }
#endif
