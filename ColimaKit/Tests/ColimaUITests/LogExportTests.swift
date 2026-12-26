import ColimaCore
import Foundation
import Testing

@testable import ColimaUI

@Suite struct LogExportTests {
  private let lines = [
    LogLine(id: 0, stream: .stdout, timestamp: Date(timeIntervalSince1970: 0.25), text: "a"),
    LogLine(id: 1, stream: .stderr, text: "b"),
  ]

  @Test func linesAreWrittenAsShown() {
    #expect(LogExport(lines: lines, includesTimestamps: false).text == "a\nb\n")
  }

  @Test func timestampsPrecedeTheLinesThatHaveOne() {
    let text = LogExport(lines: lines, includesTimestamps: true).text
    #expect(text.hasSuffix(".250 a\nb\n"))
    #expect(text.prefixMatch(of: /\d{4}-\d\d-\d\d \d\d:\d\d:00\.250 a/) != nil)
  }
}
