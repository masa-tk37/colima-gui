import ColimaCore
import SwiftUI

struct ContainerPortLinks: View {
  let ports: [ContainerPort]
  var limit = 2

  var body: some View {
    ViewThatFits(in: .horizontal) {
      ForEach((0...min(limit, ports.count)).reversed(), id: \.self) { count in
        row(showing: count)
      }
    }
    .monospacedDigit()
  }

  private func row(showing count: Int) -> some View {
    HStack(spacing: 8) {
      ForEach(Array(ports.prefix(count).enumerated()), id: \.offset) { _, port in
        if let url = port.browserURL {
          Link(port.displayText, destination: url)
            .help(
              LocalizedStringResource("Open \(url.absoluteString) in the browser", bundle: #bundle)
            )
        } else {
          Text(verbatim: port.displayText)
            .foregroundStyle(.tertiary)
            .help(LocalizedStringResource("Published ports", bundle: #bundle))
        }
      }
      if ports.count > count {
        Text(verbatim: "+\(ports.count - count)")
          .foregroundStyle(.tertiary)
          .help(ports.dropFirst(count).map(\.displayText).joined(separator: "\n"))
      }
    }
    .fixedSize()
  }
}

struct BrowserMenu: View {
  let urls: [URL]
  let open: (URL) -> Void

  var body: some View {
    Menu(LocalizedStringResource("Open in browser", bundle: #bundle), systemImage: "safari") {
      ForEach(urls, id: \.self) { url in
        Button(url.absoluteString) { open(url) }
      }
    }
  }
}
