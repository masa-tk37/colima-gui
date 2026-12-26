import Foundation
import Testing

@testable import ColimaCore

private let stamp = "2024-11-01T10:00:00.123456789Z "
private let instant = Date(timeIntervalSince1970: 1_730_455_200.123456789)

private func complete(_ text: String) -> LogLineContent { LogLineContent(line: Array(text.utf8)) }
private func pending(_ text: String) -> LogLineContent { LogLineContent(pending: Array(text.utf8)) }

private func isClose(_ date: Date?, to expected: Date) -> Bool {
  date.map { abs($0.timeIntervalSince(expected)) < 0.000_001 } ?? false
}

@Test func theEngineTimestampIsSeparatedFromTheText() {
  let line = complete(stamp + "GET / 200")
  #expect(line.text == "GET / 200")
  #expect(isClose(line.timestamp, to: instant))
}

@Test func aTimestampWithAnOffsetIsTheSameInstant() {
  let line = complete("2024-11-01T19:00:00.123456789+09:00 hello")
  #expect(line.text == "hello")
  #expect(isClose(line.timestamp, to: instant))
}

@Test func anEmptyLineKeepsItsTimestamp() {
  #expect(complete(stamp).text == "")
  #expect(isClose(complete(stamp).timestamp, to: instant))
}

@Test(arguments: [
  "plain", "", "2024-11-01 10:00:00 app", "2024-11-01T10:00:00Z short fraction",
  "2024-13-01T10:00:00.123456789Z bad month",
])
func textWithoutAnEngineTimestampIsKeptWhole(text: String) {
  #expect(complete(text) == LogLineContent(timestamp: nil, text: text))
}

@Test func onlyTheEnginesOwnTimestampIsRemoved() {
  let line = complete(stamp + stamp + "app prints its own")
  #expect(line.text == stamp + "app prints its own")
}

/// The engine stores a long line in 16 KiB parts and stamps each part.
@Test func theTimestampRepeatedInsideALongLineIsRemoved() {
  let part = String(repeating: "a", count: 16_384)
  let line = complete(stamp + part + stamp + part + stamp + "end")
  #expect(line.text == part + part + "end")
}

@Test func aPartiallyReceivedTimestampIsNotShown() {
  for length in 1..<stamp.count {
    #expect(pending(String(stamp.prefix(length))).text == "", "\(length) bytes")
  }
  #expect(pending(stamp + "par").text == "par")
  #expect(pending("par").text == "par")
}

@Test(arguments: [
  ("\u{1B}[31mred\u{1B}[0m plain", "red plain"),
  ("\u{1B}[38;5;196mx\u{1B}[K", "x"),
  ("\u{1B}]0;title\u{07}text", "text"),
  ("\u{1B}]8;;https://example.com\u{1B}\\link\u{1B}]8;;\u{1B}\\", "link"),
  ("\u{1B}(Bcharset", "charset"),
  ("日本\u{1B}[1m語", "日本語"),
])
func escapeSequencesAreRemoved(raw: String, expected: String) {
  #expect(complete(raw).text == expected)
}

@Test func anUnfinishedEscapeSequenceIsNotShown() {
  for tail in ["\u{1B}", "\u{1B}[", "\u{1B}[38;5", "\u{1B}]0;tit"] {
    #expect(pending("ok" + tail).text == "ok")
  }
}
