import Foundation

public enum ContainerState: Sendable, Equatable {
  case running
  case other(rawState: String)

  public init(dockerState: String) {
    self = dockerState == "running" ? .running : .other(rawState: dockerState)
  }

  public var isRunning: Bool { self == .running }
}

public struct ContainerPort: Sendable, Hashable {
  public let ip: String?
  public let privatePort: Int
  public let publicPort: Int?
  public let protocolName: String

  public init(ip: String?, privatePort: Int, publicPort: Int?, protocolName: String) {
    self.ip = ip
    self.privatePort = privatePort
    self.publicPort = publicPort
    self.protocolName = protocolName
  }

  public var boundAddress: String? {
    switch ip {
    case nil, "", "0.0.0.0", "::": nil
    case let address?: address
    }
  }

  public var browserURL: URL? {
    guard let publicPort, protocolName == "tcp" else { return nil }
    let host: String =
      switch boundAddress {
      case nil, "127.0.0.1", "::1": "localhost"
      case let address? where address.contains(":"): "[\(address)]"
      case let address?: address
      }
    return URL(string: "\(privatePort == 443 ? "https" : "http")://\(host):\(publicPort)")
  }
}

public struct ContainerSummary: Sendable, Equatable, Identifiable {
  public let id: ContainerID
  public let name: String
  public let image: String
  public let state: ContainerState
  public let ports: [ContainerPort]
  public let labels: [String: String]
  public let networkNames: [String]
  /// The image's full ID (`sha256:…`), which tags and short IDs both resolve to; empty when the engine did not send it.
  public let imageID: String
  public let status: ContainerStatus?
  public let health: ContainerHealth?

  public init(
    id: ContainerID,
    name: String,
    image: String,
    state: ContainerState,
    ports: [ContainerPort],
    labels: [String: String],
    networkNames: [String],
    imageID: String = "",
    status: ContainerStatus? = nil,
    health: ContainerHealth? = nil
  ) {
    self.id = id
    self.name = name
    self.image = image
    self.state = state
    self.ports = ports
    self.labels = labels
    self.networkNames = networkNames
    self.imageID = imageID
    self.status = status
    self.health = health
  }
}

public struct ContainerDetail: Sendable, Equatable {
  public let id: ContainerID
  public let hasTTY: Bool
  public let isRunning: Bool
  public let networkNames: [String]
  public let configuration: ContainerConfiguration

  public init(
    id: ContainerID, hasTTY: Bool, isRunning: Bool, networkNames: [String],
    configuration: ContainerConfiguration = ContainerConfiguration()
  ) {
    self.id = id
    self.hasTTY = hasTTY
    self.isRunning = isRunning
    self.networkNames = networkNames
    self.configuration = configuration
  }
}

public enum ContainerAction: Sendable, Equatable, CaseIterable {
  case start, stop, restart
}
