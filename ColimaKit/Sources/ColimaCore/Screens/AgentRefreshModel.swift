import Foundation
import Observation

/// Outlives the settings screen, so leaving it mid-update neither re-enables the button nor drops the result.
@MainActor @Observable
public final class AgentRefreshModel {
  public enum Status: Sendable, Equatable {
    case idle
    case updating
    case updated
    case failed(String)
  }

  public private(set) var status = Status.idle

  @ObservationIgnored private let refresh: @MainActor () async -> String?

  public init(refresh: @escaping @MainActor () async -> String?) {
    self.refresh = refresh
  }

  public func forceRefresh() async {
    guard status != .updating else { return }
    status = .updating
    status = await refresh().map(Status.failed) ?? .updated
  }
}
