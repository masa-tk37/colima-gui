import ColimaAdapters
import ColimaCore
import Foundation
import ServiceManagement
import os

/// Runs off the main actor: the login item's `SMAppService` calls are synchronous.
nonisolated enum BackgroundServices {
  private static let loginItemRegisteredKey = "loginItemRegistered"

  @concurrent static func register(agent: AgentClient) async {
    registerLoginItemOnce()
    await registerAgent(agent)
  }

  /// The flag is saved only once registration is confirmed, so a user who later disables the item is left alone.
  private static func registerLoginItemOnce() {
    let defaults = UserDefaults.standard
    guard !defaults.bool(forKey: loginItemRegisteredKey) else { return }
    let app = SMAppService.mainApp
    if app.status == .notRegistered {
      do {
        try app.register()
      } catch {
        ColimaLog.vm.error(
          "login item registration failed: \(error.localizedDescription, privacy: .public)")
      }
    }
    if app.status == .enabled || app.status == .requiresApproval {
      defaults.set(true, forKey: loginItemRegisteredKey)
    }
  }

  private static func registerAgent(_ agent: AgentClient) async {
    await agent.updater.ensureCurrent()
  }
}
