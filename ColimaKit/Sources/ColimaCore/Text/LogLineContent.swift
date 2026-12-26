import Foundation

struct LogLineContent: Sendable, Equatable {
  let timestamp: Date?
  let text: String

  init(timestamp: Date?, text: String) {
    self.timestamp = timestamp
    self.text = text
  }

  init(line: [UInt8]) {
    guard case .complete(let length, let date) = EngineTimestamp.match(line) else {
      self.init(timestamp: nil, text: Self.text(line))
      return
    }
    let stamp = line[..<length]
    var body: [UInt8] = []
    body.reserveCapacity(line.count - length)
    var rest = line[length...]
    // The engine stores a longer line in parts and prefixes each one with the line's timestamp.
    while rest.count > Self.partLength, rest.dropFirst(Self.partLength).starts(with: stamp) {
      body += rest.prefix(Self.partLength)
      rest = rest.dropFirst(Self.partLength + length)
    }
    body += rest
    self.init(timestamp: date, text: Self.text(body))
  }

  init(pending line: [UInt8]) {
    if case .partial = EngineTimestamp.match(line) {
      self.init(timestamp: nil, text: "")
    } else {
      self.init(line: line)
    }
  }

  private static let partLength = 16_384

  private static func text(_ bytes: [UInt8]) -> String {
    String(decoding: TerminalEscapes.removed(from: bytes), as: UTF8.self)
  }
}

private enum EngineTimestamp {
  enum Match {
    case complete(length: Int, date: Date)
    case partial, none
  }

  private static let shapes = [
    Array("0000-00-00T00:00:00.000000000Z ".utf8),
    Array("0000-00-00T00:00:00.000000000+00:00 ".utf8),
    Array("0000-00-00T00:00:00.000000000-00:00 ".utf8),
  ]

  static func match(_ line: [UInt8]) -> Match {
    guard !line.isEmpty else { return .none }
    var isPartial = false
    for shape in shapes {
      let fits = zip(shape, line).allSatisfy { expected, byte in
        expected == UInt8(ascii: "0") ? isDigit(byte) : expected == byte
      }
      guard fits else { continue }
      if line.count < shape.count {
        isPartial = true
      } else if let date = date(line) {
        return .complete(length: shape.count, date: date)
      }
    }
    return isPartial ? .partial : .none
  }

  private static func isDigit(_ byte: UInt8) -> Bool {
    (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
  }

  private static func date(_ line: [UInt8]) -> Date? {
    func number(_ range: Range<Int>) -> Int {
      line[range].reduce(0) { $0 * 10 + Int($1 - UInt8(ascii: "0")) }
    }
    let (year, month, day) = (number(0..<4), number(5..<7), number(8..<10))
    guard (1...12).contains(month), (1...31).contains(day) else { return nil }
    var seconds =
      daysSinceEpoch(year, month, day) * 86_400
      + number(11..<13) * 3600 + number(14..<16) * 60 + number(17..<19)
    if line[29] != UInt8(ascii: "Z") {
      let offset = number(30..<32) * 3600 + number(33..<35) * 60
      seconds -= line[29] == UInt8(ascii: "-") ? -offset : offset
    }
    return Date(timeIntervalSince1970: Double(seconds) + Double(number(20..<29)) / 1e9)
  }

  /// Proleptic Gregorian day number. A calendar or format style per line is too slow for a busy log.
  private static func daysSinceEpoch(_ year: Int, _ month: Int, _ day: Int) -> Int {
    // Counting years from March puts the leap day last.
    let shifted = month > 2 ? year : year - 1
    let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
    return shifted * 365 + shifted / 4 - shifted / 100 + shifted / 400 + dayOfYear - 719_468
  }
}

private enum TerminalEscapes {
  private static let escape: UInt8 = 0x1B

  static func removed(from bytes: [UInt8]) -> [UInt8] {
    guard bytes.contains(escape) else { return bytes }
    var result: [UInt8] = []
    result.reserveCapacity(bytes.count)
    var index = 0
    while index < bytes.count {
      if bytes[index] == escape {
        index = end(ofSequenceAt: index, in: bytes)
      } else {
        result.append(bytes[index])
        index += 1
      }
    }
    return result
  }

  private static func end(ofSequenceAt start: Int, in bytes: [UInt8]) -> Int {
    var index = start + 1
    guard index < bytes.count else { return bytes.count }
    switch bytes[index] {
    case UInt8(ascii: "["):
      index += 1
      // Parameters and intermediates, then one final byte in @...~.
      while index < bytes.count, (0x20...0x3F).contains(bytes[index]) { index += 1 }
      return min(index + 1, bytes.count)
    case UInt8(ascii: "]"), UInt8(ascii: "P"), UInt8(ascii: "_"), UInt8(ascii: "^"):
      while index < bytes.count {
        if bytes[index] == 0x07 { return index + 1 }
        if bytes[index] == escape, index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "\\") {
          return index + 2
        }
        index += 1
      }
      return bytes.count
    default:
      while index < bytes.count, (0x20...0x2F).contains(bytes[index]) { index += 1 }
      return min(index + 1, bytes.count)
    }
  }
}
