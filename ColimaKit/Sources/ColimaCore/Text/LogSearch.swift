import Foundation

/// Each update scans only new lines: a busy container adds lines many times a second to a log of tens of
/// thousands.
public struct LogSearch: Sendable {
  public enum Direction: Sendable { case previous, next }

  public private(set) var query = ""
  public private(set) var matches: [LogLine] = []
  private var positions: [Int] = []
  private var scannedCount = 0

  public init() {}

  public var isActive: Bool { !query.isEmpty }

  public mutating func update(query: String, lines: [LogLine], discarded: Int) {
    if query != self.query {
      // A full scan of a full log takes long enough to delay the typing.
      let narrows = isActive && query.hasPrefix(self.query)
      self.query = query
      if narrows {
        let kept = matches.indices.filter { Self.range(of: query, in: matches[$0].text) != nil }
        matches = kept.map { matches[$0] }
        positions = kept.map { positions[$0] }
      } else {
        matches = []
        positions = []
        scannedCount = 0
      }
    }
    guard isActive else { return }
    let gone = positions.prefix { $0 < discarded }.count
    if gone > 0 {
      matches.removeFirst(gone)
      positions.removeFirst(gone)
    }
    for index in max(0, scannedCount - discarded)..<max(lines.count, scannedCount - discarded) {
      guard Self.range(of: query, in: lines[index].text) != nil else { continue }
      matches.append(lines[index])
      positions.append(discarded + index)
    }
    scannedCount = discarded + lines.count
  }

  public func step(_ direction: Direction, from current: LogLine.ID?) -> LogLine.ID? {
    guard let index = matches.firstIndex(where: { $0.id == current }) else {
      return matches.last?.id
    }
    let offset = direction == .next ? 1 : matches.count - 1
    return matches[(index + offset) % matches.count].id
  }

  public static func range(of query: String, in text: some StringProtocol) -> Range<String.Index>? {
    text.range(of: query, options: .caseInsensitive)
  }
}
