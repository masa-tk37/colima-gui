import ColimaCore
import SwiftUI

public struct ContainerLogView: View {
  private let session: LogSession
  private let containerName: String
  @AppStorage("logs.wrapsLines") private var wrapsLines = true
  @AppStorage("logs.showsTimestamps") private var showsTimestamps = false
  @State private var isPinnedToBottom: Bool
  @State private var position: ScrollPosition
  @State private var query = ""
  @State private var showsMatchesOnly = false
  @State private var currentMatch: LogLine.ID?
  @State private var lineWidth: CGFloat = 0
  @State private var export: LogExport?
  @State private var saveFailure: String?

  public init(session: LogSession, containerName: String, isPinnedToBottom: Bool = true) {
    self.session = session
    self.containerName = containerName
    _isPinnedToBottom = State(initialValue: isPinnedToBottom)
    _position = State(initialValue: ScrollPosition(edge: isPinnedToBottom ? .bottom : .top))
  }

  private struct Tail: Equatable {
    let count: Int
    let lastID: Int?
    let provisional: [LogLine]
    let state: LogSessionState
    let mode: LogSessionMode
    let isFiltering: Bool
    let wrapsLines: Bool
    let showsTimestamps: Bool
  }

  private var search: LogSearch { session.search }
  private var isFiltering: Bool { showsMatchesOnly && search.isActive }

  private var rows: LogRows {
    guard isFiltering else {
      return LogRows(confirmed: session.lines, provisional: session.provisionalLines)
    }
    return LogRows(
      confirmed: search.matches,
      provisional: session.provisionalLines.filter {
        LogSearch.range(of: search.query, in: $0.text) != nil
      })
  }

  public var body: some View {
    VStack(spacing: 0) {
      toolbar
      Divider()
      scroll(rows)
    }
    // Initially too: the session outlives this view and may still hold the query of an earlier one.
    .onChange(of: query, initial: true) {
      currentMatch = nil
      session.search(for: query)
    }
    .fileExporter(
      isPresented: Binding(get: { export != nil }, set: { if !$0 { export = nil } }),
      document: export, contentType: .plainText, defaultFilename: "\(containerName).log"
    ) { result in
      if case .failure(let error) = result { saveFailure = error.localizedDescription }
    }
    .fileDialogMessage(
      Text(
        "Saves the lines shown here, not the container's full log. The app reads the last 500 lines when the log opens and keeps up to 50,000.",
        bundle: #bundle)
    )
    .alert(
      Text("Couldn't save the log", bundle: #bundle),
      isPresented: Binding(get: { saveFailure != nil }, set: { if !$0 { saveFailure = nil } })
    ) {
    } message: {
      Text(verbatim: saveFailure ?? "")
    }
    .task { await session.run() }
  }

  private func scroll(_ rows: LogRows) -> some View {
    ScrollView(wrapsLines ? .vertical : [.vertical, .horizontal]) {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(rows) { line in
          LogLineRow(
            line: line, showsStreamColumn: session.mode == .separated, wraps: wrapsLines,
            showsTimestamp: showsTimestamps, query: search.query,
            isCurrentMatch: line.id == currentMatch
          )
          .onGeometryChange(for: CGFloat.self) { [wrapsLines] in
            wrapsLines ? 0 : $0.size.width
          } action: {
            lineWidth = max(lineWidth, $0)
          }
        }
      }
      .scrollTargetLayout()
      .textSelection(.enabled)
      .padding(.vertical, 6)
      // A lazy stack is only as wide as its first line, and longer lines could not be scrolled into view.
      .frame(minWidth: wrapsLines ? nil : lineWidth, alignment: .leading)
    }
    .accessibilityLabel(LocalizedStringResource("Container logs", bundle: #bundle))
    .overlay {
      if isFiltering, rows.isEmpty {
        ContentUnavailableView.search(text: query)
      } else {
        EmptyLogOverlay(state: session.state, isEmpty: rows.isEmpty)
      }
    }
    .modifier(
      LogTailFollowing(
        isPinnedToBottom: $isPinnedToBottom, position: $position,
        trigger: Tail(
          count: rows.confirmed.count, lastID: rows.confirmed.last?.id,
          provisional: session.provisionalLines,
          state: session.state, mode: session.mode, isFiltering: isFiltering,
          wrapsLines: wrapsLines, showsTimestamps: showsTimestamps))
    )
    // A system bar, so the scroll edge effect separates it from the lines instead of a drawn background.
    .safeAreaBar(edge: .bottom, spacing: 0) {
      LogStatusBar(state: session.state, mode: session.mode, isPinnedToBottom: isPinnedToBottom)
    }
    .scrollEdgeEffectStyle(.hard, for: .bottom)
  }

  private var toolbar: some View {
    LogToolbar(
      query: $query, showsMatchesOnly: $showsMatchesOnly, wrapsLines: $wrapsLines,
      showsTimestamps: $showsTimestamps, search: search, currentMatch: currentMatch, step: step,
      copy: { Clipboard.copy(snapshot().text) },
      save: { export = snapshot() })
  }

  private func snapshot() -> LogExport {
    LogExport(lines: rows, includesTimestamps: showsTimestamps)
  }

  private func step(_ direction: LogSearch.Direction) {
    guard let match = search.step(direction, from: currentMatch) else { return }
    currentMatch = match
    isPinnedToBottom = false
    // Centers vertically only: a horizontal center could move a short line out of view.
    position.scrollTo(id: match, anchor: .leading)
  }
}

private struct LogLineRow: View {
  let line: LogLine
  let showsStreamColumn: Bool
  let wraps: Bool
  let showsTimestamp: Bool
  let query: String
  let isCurrentMatch: Bool

  private var isStandardError: Bool { line.stream == .stderr }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      if showsStreamColumn {
        // Drawn for every row: an empty text has no baseline to align to and makes the row taller.
        Text(verbatim: "ERR")
          .font(.system(.caption2, design: .monospaced, weight: .bold))
          .foregroundStyle(.red)
          .opacity(isStandardError ? 1 : 0)
          .frame(width: 28, alignment: .leading)
          .accessibilityHidden(true)
      }
      if showsTimestamp, let timestamp = line.timestamp {
        Text(timestamp, format: LogTimestampFormat.style)
          .font(.system(.caption, design: .monospaced))
          .foregroundStyle(.secondary)
          .fixedSize()
      }
      Text(highlighted)
        .font(.system(.body, design: .monospaced))
        .foregroundStyle(isStandardError ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
        .lineLimit(wraps ? nil : 1)
        .fixedSize(horizontal: !wraps, vertical: false)
        .frame(maxWidth: wraps ? .infinity : nil, alignment: .leading)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 1)
    .background(background)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      isStandardError
        ? Text("Standard error: \(line.text)", bundle: #bundle)
        : Text(verbatim: line.text))
  }

  private var background: Color {
    if isCurrentMatch { return .accentColor.opacity(0.25) }
    return isStandardError ? .red.opacity(0.08) : .clear
  }

  private var highlighted: AttributedString {
    guard !line.text.isEmpty else { return " " }
    var result = AttributedString(line.text)
    guard !query.isEmpty else { return result }
    var rest = line.text[...]
    while let match = LogSearch.range(of: query, in: rest) {
      if let range = Range(match, in: result) {
        result[range].backgroundColor = .yellow.opacity(0.45)
      }
      rest = rest[match.upperBound...]
    }
    return result
  }
}

private struct EmptyLogOverlay: View {
  let state: LogSessionState
  let isEmpty: Bool

  var body: some View {
    if isEmpty {
      switch state {
      case .loading:
        ProgressView(LocalizedStringResource("Loading logs", bundle: #bundle))
      case .following:
        ContentUnavailableView(
          LocalizedStringResource("No logs yet", bundle: #bundle), systemImage: "text.alignleft",
          description: Text("Output from the container appears here.", bundle: #bundle))
      case .history, .ended:
        ContentUnavailableView(
          LocalizedStringResource("No logs", bundle: #bundle), systemImage: "text.alignleft")
      }
    }
  }
}

private struct LogStatusBar: View {
  let state: LogSessionState
  let mode: LogSessionMode
  let isPinnedToBottom: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      statusLabel
      if mode == .singleStream {
        Label(
          LocalizedStringResource(
            "Standard output and standard error can't be told apart (TTY)", bundle: #bundle),
          systemImage: "info.circle"
        )
        .foregroundStyle(.secondary)
      }
    }
    .font(.callout)
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private var statusLabel: some View {
    switch state {
    case .loading:
      Label(LocalizedStringResource("Loading logs", bundle: #bundle), systemImage: "hourglass")
        .foregroundStyle(.secondary)
    case .following:
      if isPinnedToBottom {
        Label(
          LocalizedStringResource("Following", bundle: #bundle),
          systemImage: "dot.radiowaves.left.and.right"
        )
        .foregroundStyle(.secondary)
      } else {
        Label(
          LocalizedStringResource("Auto-scroll paused", bundle: #bundle),
          systemImage: "pause.circle"
        )
        .foregroundStyle(.secondary)
      }
    case .history:
      Label(
        LocalizedStringResource(
          "Past logs of a stopped container (not following)", bundle: #bundle),
        systemImage: "clock.arrow.circlepath"
      )
      .foregroundStyle(.secondary)
    case .ended(.streamClosed):
      Label(
        LocalizedStringResource("Log streaming ended normally", bundle: #bundle),
        systemImage: "checkmark.circle"
      )
      .foregroundStyle(.secondary)
    case .ended(.containerGone):
      Label(
        LocalizedStringResource(
          "The container was removed, so log streaming ended", bundle: #bundle),
        systemImage: "trash"
      )
      .foregroundStyle(.orange)
    case .ended(.failed(let message)):
      Label(
        LocalizedStringResource("Couldn't load logs: \(message)", bundle: #bundle),
        systemImage: "exclamationmark.triangle"
      )
      .foregroundStyle(.orange)
    }
  }
}
