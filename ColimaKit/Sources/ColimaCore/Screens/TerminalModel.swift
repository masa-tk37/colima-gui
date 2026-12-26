import Foundation
import Observation

public enum CustomSelectionOutcome: Sendable, Equatable {
  case selected
  case rejectedNotApplication
}

public enum ShellTarget: Sendable, Equatable {
  case machine(MachineName)
  case container(name: String)
}

public struct ShellLaunchFailure: Sendable, Equatable, Identifiable {
  public let id: UUID
  public let target: ShellTarget
  public let error: ShellLaunchError

  public init(id: UUID = UUID(), target: ShellTarget, error: ShellLaunchError) {
    self.id = id
    self.target = target
    self.error = error
  }
}

@MainActor @Observable
public final class TerminalModel {
  static let defaultsKey = "terminalChoice"

  public internal(set) var choice: TerminalChoice
  /// `nil` until the first check completes.
  public internal(set) var availability: TerminalAvailability?
  public internal(set) var lastLaunchFailure: ShellLaunchFailure?

  // Machines and containers share this model; each screen shows only the failures it caused.
  public var machineShellFailure: ShellLaunchFailure? {
    guard let lastLaunchFailure, case .machine = lastLaunchFailure.target else { return nil }
    return lastLaunchFailure
  }

  public var containerShellFailure: ShellLaunchFailure? {
    guard let lastLaunchFailure, case .container = lastLaunchFailure.target else { return nil }
    return lastLaunchFailure
  }

  @ObservationIgnored private let launcher: any TerminalLauncher
  @ObservationIgnored private let defaults: UserDefaults
  /// Bumped on every choice change so a slow check for an earlier choice cannot overwrite a newer result.
  @ObservationIgnored private var availabilityGeneration = 0

  public init(launcher: any TerminalLauncher, defaults: UserDefaults) {
    self.launcher = launcher
    self.defaults = defaults
    choice = TerminalChoice(storedData: defaults.data(forKey: Self.defaultsKey))
  }

  public func select(_ choice: TerminalChoice) async {
    self.choice = choice
    availabilityGeneration += 1
    persist(choice)
    await refreshAvailability()
  }

  public func selectCustomApplication(at url: URL) async -> CustomSelectionOutcome {
    guard let app = await launcher.application(at: url) else { return .rejectedNotApplication }
    await select(.custom(app))
    return .selected
  }

  public func refreshAvailability() async {
    let generation = availabilityGeneration
    let checked = choice
    let result = await launcher.availability(of: checked)
    guard generation == availabilityGeneration, checked == choice else { return }
    availability = result
  }

  @discardableResult
  public func openShell(for name: MachineName, workdir: String?) async -> Bool {
    record(
      await launcher.openShell(for: name, workdir: workdir, in: choice), for: .machine(name))
  }

  public func openShell(in container: ContainerSummary) async {
    let target = ShellTarget.container(name: container.name)
    guard let id = ShellSafeContainerID(container.id) else {
      let detail = String(
        localized: "The engine returned an unexpected container ID.", bundle: #bundle)
      record(.failure(.failed(detail: detail)), for: target)
      return
    }
    record(await launcher.openContainerShell(id, in: choice), for: target)
  }

  @discardableResult
  private func record(_ result: Result<Void, ShellLaunchError>, for target: ShellTarget) -> Bool {
    switch result {
    case .success:
      lastLaunchFailure = nil
      return true
    case .failure(let error):
      lastLaunchFailure = ShellLaunchFailure(target: target, error: error)
      return false
    }
  }

  public func dismissLaunchFailure() {
    lastLaunchFailure = nil
  }

  private func persist(_ choice: TerminalChoice) {
    do {
      defaults.set(try choice.storedData, forKey: Self.defaultsKey)
    } catch {
      ColimaLog.machine.error(
        "terminal choice not saved: \(error.localizedDescription, privacy: .public)")
    }
  }
}
