import ColimaCore
import SwiftUI

enum SettingsTab: Hashable, CaseIterable {
  case colima
  case app

  var title: LocalizedStringResource {
    switch self {
    case .colima: LocalizedStringResource("Colima", bundle: #bundle)
    case .app: LocalizedStringResource("App", bundle: #bundle)
    }
  }
}

/// One sidebar screen for both kinds of settings, split into tabs because Colima values wait for Save while the
/// app's apply at once.
struct SettingsView: View {
  @Binding var tab: SettingsTab
  let model: VMSettingsModel
  let controller: VMController
  let terminal: TerminalModel
  let agentRefresh: AgentRefreshModel

  var body: some View {
    Group {
      switch tab {
      case .colima: VMSettingsView(model: model, controller: controller)
      case .app: AppSettingsView(terminal: terminal, agentRefresh: agentRefresh)
      }
    }
    .navigationTitle(LocalizedStringResource("Settings", bundle: #bundle))
    .toolbar {
      ToolbarItem(placement: .principal) {
        Picker(LocalizedStringResource("Settings", bundle: #bundle), selection: $tab) {
          ForEach(SettingsTab.allCases, id: \.self) { tab in
            Text(tab.title).tag(tab)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
      }
    }
    // Here rather than in the Colima tab: `onAppear()` rereads `colima.yaml` and would discard unsaved input on every
    // tab switch.
    .task { await model.onAppear() }
    .onChange(of: controller.observation.isPresent) { _, isPresent in
      if isPresent { model.refreshInstanceVMType() }
    }
  }
}
