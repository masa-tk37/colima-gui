import Foundation

public struct SearchQuery: Sendable, Equatable {
  private let terms: [String]

  public init(_ text: String) {
    terms = text.split(whereSeparator: \.isWhitespace).map(String.init)
  }

  public var isEmpty: Bool { terms.isEmpty }

  public func matches(_ fields: [String]) -> Bool {
    terms.allSatisfy { term in fields.contains { $0.localizedStandardContains(term) } }
  }
}

public protocol SearchableRow {
  var searchableText: [String] { get }
}

extension Array where Element: SearchableRow {
  public func matching(_ query: SearchQuery) -> [Element] {
    query.isEmpty ? self : filter { query.matches($0.searchableText) }
  }
}
