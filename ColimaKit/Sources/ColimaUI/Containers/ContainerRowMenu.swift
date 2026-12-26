import ColimaCore
import SwiftUI

struct ContainerRowMenu: View {
  @Environment(\.openURL) private var openURL
  let container: ContainerSummary
  let canStart: Bool
  let canStop: Bool
  let canDelete: Bool
  let actions: ContainerListActions

  var body: some View {
    let urls = container.ports.compactMap(\.browserURL)
    Button(LocalizedStringResource("Start", bundle: #bundle), systemImage: "play.fill") {
      actions.perform(.start, container.id)
    }
    .disabled(!canStart)
    Button(LocalizedStringResource("Stop", bundle: #bundle), systemImage: "stop.fill") {
      actions.perform(.stop, container.id)
    }
    .disabled(!canStop)
    Button(LocalizedStringResource("Restart", bundle: #bundle), systemImage: "arrow.clockwise") {
      actions.perform(.restart, container.id)
    }
    .disabled(!canStop)
    Divider()
    Button(LocalizedStringResource("Open shell", bundle: #bundle), systemImage: "terminal") {
      actions.openShell(container)
    }
    .disabled(!container.state.isRunning)
    if !urls.isEmpty {
      BrowserMenu(urls: urls) { openURL($0) }
    }
    Menu(LocalizedStringResource("Copy", bundle: #bundle), systemImage: "doc.on.doc") {
      Button(LocalizedStringResource("Name", bundle: #bundle)) { Clipboard.copy(container.name) }
      Button(LocalizedStringResource("Container ID", bundle: #bundle)) {
        Clipboard.copy(container.id.rawValue)
      }
      Button(LocalizedStringResource("Image", bundle: #bundle)) { Clipboard.copy(container.image) }
      if !urls.isEmpty {
        Divider()
        ForEach(urls, id: \.self) { url in
          Button(url.absoluteString) { Clipboard.copy(url.absoluteString) }
        }
      }
    }
    Divider()
    Button(
      LocalizedStringResource("Delete", bundle: #bundle), systemImage: "trash", role: .destructive
    ) { actions.delete(container.id) }
    .disabled(!canDelete)
  }
}
