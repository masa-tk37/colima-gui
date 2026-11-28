import ColimaProcess
import Foundation
import ServiceManagement

public enum AgentRegistration: Sendable, Equatable {
  case enabled
  /// The user turned the agent off in System Settings > General > Login Items & Extensions.
  case requiresApproval
  case notRegistered
  /// The plist is missing from the bundle or the signature does not match it.
  case notFound

  private static var service: SMAppService { SMAppService.agent(plistName: AgentXPC.plistName) }

  public static var current: AgentRegistration { AgentRegistration(service.status) }

  static func register() throws {
    try service.register()
  }

  /// Ends the running agent, so call it only once that agent is idle or cannot be reached.
  static func unregister() async throws {
    try await service.unregister()
  }

  public init(_ status: SMAppService.Status) {
    switch status {
    case .enabled: self = .enabled
    case .requiresApproval: self = .requiresApproval
    case .notRegistered: self = .notRegistered
    case .notFound: self = .notFound
    @unknown default: self = .notFound
    }
  }

  static func bundledAgentBuild() -> String? {
    Bundle.main.url(forAuxiliaryExecutable: "ColimaGUIAgent").flatMap(CodeSignature.cdhash(of:))
  }
}
