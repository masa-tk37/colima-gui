import SwiftUI

struct ErrorDetailsButton: View {
  let reason: String?
  var output: [String] = []
  @State private var showsDetails = false

  var body: some View {
    Button(LocalizedStringResource("Details", bundle: #bundle)) { showsDetails = true }
      .sheet(isPresented: $showsDetails) {
        VStack(alignment: .leading, spacing: 12) {
          Text("Details", bundle: #bundle).font(.headline)
          ScrollView {
            VStack(alignment: .leading, spacing: 12) {
              if let reason, !reason.isEmpty {
                Text(verbatim: reason)
              }
              if !output.isEmpty {
                Text("End of output", bundle: #bundle).font(.headline)
                Text(verbatim: output.joined(separator: "\n")).font(.callout.monospaced())
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
          }
          Button(LocalizedStringResource("Done", bundle: #bundle)) { showsDetails = false }
            .keyboardShortcut(.defaultAction)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .multilineTextAlignment(.leading)
        .padding()
        .frame(width: 460, height: 280)
      }
  }
}

struct InlineErrorRow: View {
  let summary: LocalizedStringResource
  let reason: String

  var body: some View {
    HStack {
      Label {
        Text(summary).lineLimit(2)
      } icon: {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
      }
      Spacer(minLength: 8)
      ErrorDetailsButton(reason: reason)
    }
  }
}
