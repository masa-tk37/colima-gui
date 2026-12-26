import ColimaCore
import SwiftUI

extension View {
  func listSearch(_ text: Binding<String>, prompt: LocalizedStringResource) -> some View {
    modifier(ListSearch(text: text, prompt: prompt))
  }
}

private struct ListSearch: ViewModifier {
  @Binding var text: String
  let prompt: LocalizedStringResource
  @FocusState private var isFocused: Bool

  func body(content: Content) -> some View {
    content
      .searchable(text: $text, placement: .toolbar, prompt: Text(prompt))
      .searchFocused($isFocused)
      .background {
        Button(LocalizedStringResource("Find", bundle: #bundle)) { isFocused = true }
          .keyboardShortcut("f", modifiers: .command)
          .opacity(0)
          .accessibilityHidden(true)
      }
  }
}

struct SearchedRows<Row: SearchableRow, Content: View, Empty: View>: View {
  let rows: [Row]
  let searchText: String
  @ViewBuilder let content: ([Row]) -> Content
  @ViewBuilder let empty: Empty

  var body: some View {
    let matches = rows.matching(SearchQuery(searchText))
    Group {
      if rows.isEmpty {
        empty
      } else if matches.isEmpty {
        ContentUnavailableView.search(text: searchText)
      } else {
        content(matches)
      }
    }
    // An empty-state view is only as tall as its text, so a status strip above it would sit mid-screen.
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
