import SwiftUI

struct MenuBarSectionHeader: View {
  let title: LocalizedStringResource

  var body: some View {
    Text(title)
      .font(.caption.weight(.semibold))
      .foregroundStyle(.secondary)
      .padding(.horizontal, 12)
      .padding(.vertical, 2)
      .accessibilityAddTraits(.isHeader)
  }
}

struct MenuBarSectionNote: View {
  let text: Text

  var body: some View {
    text
      .font(.callout)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 12)
      .padding(.vertical, 4)
  }
}

/// The panel sizes itself to its content, so a long list gets a fixed height and scrolls.
struct MenuBarRowList<Row: Identifiable, Content: View>: View {
  private static var visibleRows: Int { 5 }

  let rows: [Row]
  @ViewBuilder let content: (Row) -> Content

  var body: some View {
    if rows.count <= Self.visibleRows {
      stack
    } else {
      ScrollView { stack }
        .frame(height: 230)
    }
  }

  private var stack: some View {
    VStack(alignment: .leading, spacing: 0) { ForEach(rows, content: content) }
  }
}

struct MenuBarResourceRow<Controls: View>: View {
  let name: String
  let detail: String
  let dot: Color
  let failure: String?
  @ViewBuilder let controls: Controls

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 8) {
        Image(systemName: "circle.fill")
          .font(.system(size: 7))
          .foregroundStyle(dot)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 1) {
          Text(verbatim: name)
          if !detail.isEmpty {
            Text(verbatim: detail).font(.caption).foregroundStyle(.secondary)
          }
        }
        .lineLimit(1)
        .truncationMode(.middle)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(detail)
        HStack(spacing: 5) { controls }
          .controlSize(.small)
          .fixedSize()
      }
      if let failure {
        Text(verbatim: failure)
          .font(.caption)
          .foregroundStyle(.red)
          .lineLimit(3)
          .help(failure)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 5)
  }
}
