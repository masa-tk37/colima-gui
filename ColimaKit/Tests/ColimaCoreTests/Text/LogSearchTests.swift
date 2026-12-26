import Testing

@testable import ColimaCore

private func lines(_ texts: [String], from first: Int = 0) -> [LogLine] {
  texts.enumerated().map { LogLine(id: first + $0.offset, stream: .stdout, text: $0.element) }
}

@Test func anEmptyQueryIsInactive() {
  var search = LogSearch()
  search.update(query: "", lines: lines(["a"]), discarded: 0)
  #expect(!search.isActive)
  #expect(search.matches.isEmpty)
}

@Test func thePhraseIsMatchedAsWrittenIgnoringCase() {
  var search = LogSearch()
  search.update(
    query: "conn refused", lines: lines(["Conn Refused by db", "refused conn", "ok"]), discarded: 0)
  #expect(search.matches.map(\.id) == [0])
}

@Test func addedLinesAreFoundAndDiscardedOnesForgotten() {
  var search = LogSearch()
  let all = lines(["hit 0", "miss", "hit 2", "miss", "hit 4"])
  search.update(query: "hit", lines: Array(all[0..<3]), discarded: 0)
  #expect(search.matches.map(\.id) == [0, 2])
  search.update(query: "hit", lines: Array(all[1..<5]), discarded: 1)
  #expect(search.matches.map(\.id) == [2, 4])
}

@Test func aNewQueryStartsOver() {
  var search = LogSearch()
  let all = lines(["alpha", "beta"])
  search.update(query: "alpha", lines: all, discarded: 0)
  search.update(query: "beta", lines: all, discarded: 0)
  #expect(search.matches.map(\.id) == [1])
}

@Test func extendingTheQueryNarrowsTheMatchesAndKeepsFollowingTheLog() {
  var search = LogSearch()
  let all = lines(["era", "error 1", "ok", "Error 2", "error 3"])
  search.update(query: "er", lines: Array(all[0..<4]), discarded: 0)
  #expect(search.matches.map(\.id) == [0, 1, 3])
  search.update(query: "error", lines: Array(all[0..<4]), discarded: 0)
  #expect(search.matches.map(\.id) == [1, 3])
  search.update(query: "error", lines: Array(all[2..<5]), discarded: 2)
  #expect(search.matches.map(\.id) == [3, 4])
  search.update(query: "er", lines: Array(all[2..<5]), discarded: 2)
  #expect(search.matches.map(\.id) == [3, 4])
}

@Test func steppingWrapsAroundAndStartsFromTheNewestMatch() {
  var search = LogSearch()
  search.update(query: "x", lines: lines(["x", "-", "x", "x"]), discarded: 0)
  #expect(search.step(.previous, from: nil) == 3)
  #expect(search.step(.previous, from: 3) == 2)
  #expect(search.step(.previous, from: 0) == 3)
  #expect(search.step(.next, from: 3) == 0)
  #expect(search.step(.next, from: 0) == 2)
  search.update(query: "none", lines: lines(["x"]), discarded: 0)
  #expect(search.step(.next, from: 0) == nil)
}
