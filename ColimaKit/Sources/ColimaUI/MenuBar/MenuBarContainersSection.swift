import ColimaCore
import SwiftUI

struct MenuBarContainersSection: View {
  let store: ContainerStore
  let slots: ContainerOperationSlots
  let openURL: (URL) -> Void

  var body: some View {
    let shown = MenuBarContainers.shown(
      store.containers.value ?? [], failures: store.operationFailures)
    VStack(alignment: .leading, spacing: 0) {
      MenuBarSectionHeader(title: LocalizedStringResource("Running containers", bundle: #bundle))
      if !shown.isEmpty {
        MenuBarRowList(rows: shown) { container in
          MenuBarContainerRow(
            container: container, isOperating: slots.isBusy(container.id),
            failure: store.operationFailures[container.id],
            perform: { store.perform($0, on: container.id) }, openURL: openURL)
        }
      } else if let error = store.containers.error {
        MenuBarSectionNote(text: Text(verbatim: error.displayMessage))
      } else if store.containers.value != nil {
        MenuBarSectionNote(text: Text("No running containers", bundle: #bundle))
      } else {
        MenuBarSectionNote(text: Text("Loading…", bundle: #bundle))
      }
    }
    .padding(.vertical, 6)
  }
}

enum MenuBarContainers {
  static func shown(
    _ containers: [ContainerSummary], failures: [ContainerID: ContainerOperationFailure]
  ) -> [ContainerSummary] {
    containers.filter { container in
      if container.state.isRunning { return true }
      return failures[container.id]?.operation == .action(.restart)
    }
  }
}

private struct MenuBarContainerRow: View {
  let container: ContainerSummary
  let isOperating: Bool
  let failure: ContainerOperationFailure?
  let perform: (ContainerAction) -> Void
  let openURL: (URL) -> Void

  var body: some View {
    let isRunning = container.state.isRunning
    MenuBarResourceRow(
      name: container.name, detail: detail,
      dot: isRunning ? (container.health == .unhealthy ? .red : .green) : .secondary,
      failure: failure?.message
    ) {
      if isOperating { ProgressView().controlSize(.small) }
      openControl
      CircleActionButton(
        title: LocalizedStringResource("Stop", bundle: #bundle), systemImage: "stop.fill",
        isEnabled: isRunning && !isOperating
      ) { perform(.stop) }
      CircleActionButton(
        title: LocalizedStringResource("Restart", bundle: #bundle), systemImage: "arrow.clockwise",
        isEnabled: !isOperating
      ) { perform(.restart) }
    }
  }

  private var detail: String {
    let ports = container.ports.filter { $0.publicPort != nil }.map(\.displayText)
    return ([container.status?.text].compactMap(\.self) + ports).joined(separator: " · ")
  }

  @ViewBuilder
  private var openControl: some View {
    let urls = container.ports.compactMap(\.browserURL)
    let title = LocalizedStringResource("Open in browser", bundle: #bundle)
    if urls.count == 1 {
      CircleActionButton(title: title, systemImage: "safari", isEnabled: true) { openURL(urls[0]) }
    } else if !urls.isEmpty {
      BrowserMenu(urls: urls, open: openURL)
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(CircleButtonStyle())
        .help(title)
    }
  }
}
