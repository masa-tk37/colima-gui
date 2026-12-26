import SwiftUI

/// For a column of a window: `searchable` always puts its field in the window toolbar, above another column.
struct InlineSearchField<Accessory: View>: View {
  let prompt: LocalizedStringResource
  @Binding var text: String
  let focusModifiers: EventModifiers
  @ViewBuilder let accessory: Accessory
  @FocusState private var isFocused: Bool

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
      TextField(prompt, text: $text)
        .textFieldStyle(.plain)
        .focused($isFocused)
        .onExitCommand { text = "" }
      accessory
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 4)
    .background(.fill.tertiary, in: .capsule)
    .background {
      Button(prompt) { isFocused = true }
        .keyboardShortcut("f", modifiers: focusModifiers)
        .opacity(0)
        .accessibilityHidden(true)
    }
  }
}
