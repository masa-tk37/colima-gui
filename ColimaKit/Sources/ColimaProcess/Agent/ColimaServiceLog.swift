import ColimaCore
import Darwin
import Foundation

struct ColimaServiceLog {
  private struct FileIdentity: Equatable {
    let device: dev_t
    let inode: ino_t
  }

  private let path: String
  private var identity: FileIdentity?
  private var offset: UInt64 = 0
  private var assembler = LineAssembler()
  private var skipsPartialLine = false

  init(path: String, fromEnd: Bool = true) {
    self.path = path
    guard let (file, identity) = open() else { return }
    defer { try? file.close() }
    self.identity = identity
    guard let end = try? file.seekToEnd(), end > 0 else { return }
    offset = fromEnd ? end : end - min(end, 256 * 1024)
    if offset > 0, (try? file.seek(toOffset: offset - 1)) != nil {
      skipsPartialLine = (try? file.read(upToCount: 1)) != Data([0x0A])
    }
  }

  mutating func read(emit: (String) -> Void) {
    guard let (file, identity) = open() else { return }
    defer { try? file.close() }
    guard let end = try? file.seekToEnd() else { return }
    if identity != self.identity || end < offset {
      self.identity = identity
      offset = 0
      assembler = LineAssembler()
      skipsPartialLine = false
    }
    guard (try? file.seek(toOffset: offset)) != nil else { return }
    while offset < end,
      let data = try? file.read(upToCount: Int(min(end - offset, 64 * 1024))), !data.isEmpty
    {
      offset += UInt64(data.count)
      for line in assembler.append(data) {
        if skipsPartialLine {
          skipsPartialLine = false
        } else {
          emit(line)
        }
      }
    }
  }

  mutating func finish(emit: (String) -> Void) {
    read(emit: emit)
    if !skipsPartialLine, let tail = assembler.finish() { emit(tail) }
  }

  private func open() -> (FileHandle, FileIdentity)? {
    let descriptor = Darwin.open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
    guard descriptor >= 0 else { return nil }
    let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    var info = stat()
    guard fstat(file.fileDescriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
      try? file.close()
      return nil
    }
    return (file, FileIdentity(device: info.st_dev, inode: info.st_ino))
  }

  /// Colima prints this when app.Start has returned successfully and foreground signal handling is active.
  static func foregroundReadyAt(_ line: String) -> Date? {
    guard line.hasPrefix("time=\""),
      line.hasSuffix(
        " level=info msg=\"keeping Colima in the foreground, press ctrl+c to exit...\""),
      let timestamp = line.dropFirst(6).split(separator: "\"", maxSplits: 1).first
    else { return nil }
    return try? Date(timestamp, strategy: .iso8601)
  }
}
