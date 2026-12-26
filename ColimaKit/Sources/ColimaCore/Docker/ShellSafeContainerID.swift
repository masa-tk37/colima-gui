public struct ShellSafeContainerID: Sendable, Equatable {
  public let rawValue: String

  public init?(_ id: ContainerID) {
    let digits = id.rawValue.utf8
    guard digits.count == 64,
      digits.allSatisfy({ (0x30...0x39).contains($0) || (0x61...0x66).contains($0) })
    else { return nil }
    rawValue = id.rawValue
  }
}
