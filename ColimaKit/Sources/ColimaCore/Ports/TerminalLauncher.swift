import Foundation

public enum TerminalAvailability: Sendable, Equatable {
  case available
  case notFound
}

public enum ShellLaunchError: Error, Equatable {
  case applicationNotFound
  case automationDenied
  case failed(detail: String)
}

public protocol TerminalLauncher: Sendable {
  func availability(of choice: TerminalChoice) async -> TerminalAvailability
  /// `nil` when the URL is not an application bundle.
  func application(at url: URL) async -> CustomTerminalApp?
  /// `nil` leaves the starting directory to Lima.
  func openShell(for name: MachineName, workdir: String?, in choice: TerminalChoice) async
    -> Result<Void, ShellLaunchError>
  /// Opens a shell inside a running container of the `default` VM.
  func openContainerShell(_ id: ShellSafeContainerID, in choice: TerminalChoice) async
    -> Result<Void, ShellLaunchError>
}
