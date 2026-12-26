import Foundation

public struct ContainerStatus: Sendable, Equatable {
  public let text: String
  public let exitCode: Int?

  /// The health suffix is dropped because the engine also reports it in a field of its own.
  public init?(engineText: String) {
    // "Up 2 hours (healthy)", "Up 3 seconds (health: starting)"
    let text = engineText.replacing(/\ \((?:healthy|unhealthy|health: starting)\)$/, with: "")
    guard !text.isEmpty, text != "Created" else { return nil }
    self.text = text
    // "Exited (137) 8 seconds ago", "Restarting (1) 5 seconds ago"
    exitCode = text.prefixMatch(of: /(?:Exited|Restarting) \((-?\d+)\)/).flatMap { Int($0.1) }
  }
}

public enum ContainerHealth: Sendable, Equatable {
  case starting, healthy, unhealthy

  /// `nil` for `none`, which the engine reports for a container without a health check.
  public init?(dockerHealth: String) {
    switch dockerHealth {
    case "starting": self = .starting
    case "healthy": self = .healthy
    case "unhealthy": self = .unhealthy
    default: return nil
    }
  }
}
