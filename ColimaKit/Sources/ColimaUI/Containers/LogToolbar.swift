import ColimaCore
import SwiftUI

struct LogToolbar: View {
  @Binding var query: String
  @Binding var showsMatchesOnly: Bool
  @Binding var wrapsLines: Bool
  @Binding var showsTimestamps: Bool
  let search: LogSearch
  let currentMatch: LogLine.ID?
  let step: (LogSearch.Direction) -> Void
  let copy: () -> Void
  let save: () -> Void

  var body: some View {
    HStack(spacing: 6) {
      searchField
      toggle(
        LocalizedStringResource("Show matching lines only", bundle: #bundle),
        systemImage: "line.3.horizontal.decrease", isOn: $showsMatchesOnly)
      Divider().frame(height: 16)
      toggle(
        LocalizedStringResource("Wrap lines", bundle: #bundle), systemImage: "text.append",
        isOn: $wrapsLines)
      toggle(
        LocalizedStringResource("Show timestamps", bundle: #bundle), systemImage: "clock",
        isOn: $showsTimestamps)
      Divider().frame(height: 16)
      button(
        LocalizedStringResource("Copy the lines shown", bundle: #bundle), systemImage: "doc.on.doc",
        action: copy)
      button(
        LocalizedStringResource("Save the lines shown…", bundle: #bundle),
        systemImage: "square.and.arrow.down", action: save)
    }
    .labelStyle(.iconOnly)
    .toggleStyle(.button)
    .buttonStyle(.borderless)
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
  }

  private var searchField: some View {
    // ⌘F belongs to the container list beside this view.
    InlineSearchField(
      prompt: LocalizedStringResource("Search log", bundle: #bundle), text: $query,
      focusModifiers: [.command, .option]
    ) {
      if search.isActive {
        Text(verbatim: "\(position)/\(search.matches.count)")
          .font(.caption)
          .monospacedDigit()
          .foregroundStyle(.secondary)
          .fixedSize()
          .accessibilityLabel(
            LocalizedStringResource("\(search.matches.count) matching lines", bundle: #bundle))
        stepButton(
          LocalizedStringResource("Previous match", bundle: #bundle), systemImage: "chevron.up",
          .previous)
        stepButton(
          LocalizedStringResource("Next match", bundle: #bundle), systemImage: "chevron.down", .next
        )
      }
    }
    .onSubmit { step(.previous) }
  }

  private var position: String {
    search.matches.firstIndex { $0.id == currentMatch }.map { String($0 + 1) } ?? "–"
  }

  private func toggle(
    _ title: LocalizedStringResource, systemImage: String, isOn: Binding<Bool>
  ) -> some View {
    Toggle(title, systemImage: systemImage, isOn: isOn).help(title)
  }

  private func button(
    _ title: LocalizedStringResource, systemImage: String, action: @escaping () -> Void
  ) -> some View {
    Button(title, systemImage: systemImage, action: action).help(title)
  }

  private func stepButton(
    _ title: LocalizedStringResource, systemImage: String, _ direction: LogSearch.Direction
  ) -> some View {
    button(title, systemImage: systemImage) { step(direction) }
      .disabled(search.matches.isEmpty)
  }
}
