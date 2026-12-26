import ColimaCore
import SwiftUI
import UniformTypeIdentifiers

enum LogTimestampFormat {
  static let style = Date.VerbatimFormatStyle(
    format:
      "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits).\(secondFraction: .fractional(3))",
    timeZone: .autoupdatingCurrent, calendar: Calendar(identifier: .gregorian))
}

struct LogExport: FileDocument {
  static let readableContentTypes = [UTType.plainText]

  let text: String

  init(lines: some Sequence<LogLine>, includesTimestamps: Bool) {
    var text = ""
    for line in lines {
      if includesTimestamps, let timestamp = line.timestamp {
        text += LogTimestampFormat.style.format(timestamp) + " "
      }
      text += line.text + "\n"
    }
    self.text = text
  }

  init(configuration: ReadConfiguration) throws {
    text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
  }

  func fileWrapper(configuration: WriteConfiguration) -> FileWrapper {
    FileWrapper(regularFileWithContents: Data(text.utf8))
  }
}
