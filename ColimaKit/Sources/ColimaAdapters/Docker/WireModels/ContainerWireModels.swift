import ColimaCore
import Foundation

struct ContainerListItemWire: Decodable {
  struct Port: Decodable {
    let ip: String?
    let privatePort: Int
    let publicPort: Int?
    let type: String

    private enum CodingKeys: String, CodingKey {
      case ip = "IP"
      case privatePort = "PrivatePort"
      case publicPort = "PublicPort"
      case type = "Type"
    }
  }

  struct NetworkSettings: Decodable {
    let networks: [String: EmptyObject]?

    private enum CodingKeys: String, CodingKey { case networks = "Networks" }
  }

  struct Health: Decodable {
    let status: String?

    private enum CodingKeys: String, CodingKey { case status = "Status" }
  }

  let id: String
  let names: [String]?
  let image: String
  let imageID: String?
  let state: String
  let status: String?
  let health: Health?
  let ports: [Port]?
  let labels: [String: String]?
  let networkSettings: NetworkSettings?

  private enum CodingKeys: String, CodingKey {
    case id = "Id"
    case names = "Names"
    case image = "Image"
    case imageID = "ImageID"
    case state = "State"
    case status = "Status"
    case health = "Health"
    case ports = "Ports"
    case labels = "Labels"
    case networkSettings = "NetworkSettings"
  }

  func toDomain() -> ContainerSummary {
    ContainerSummary(
      id: ContainerID(rawValue: id),
      name: displayName,
      image: image,
      state: ContainerState(dockerState: state),
      ports: distinctPorts,
      labels: labels ?? [:],
      networkNames: (networkSettings?.networks ?? [:]).keys.sorted(),
      imageID: imageID ?? "",
      status: ContainerStatus(engineText: status ?? ""),
      health: ContainerHealth(dockerHealth: health?.status ?? "")
    )
  }

  /// The engine lists one port's IPv4 and IPv6 wildcard publications separately.
  private var distinctPorts: [ContainerPort] {
    var seen: Set<ContainerPort> = []
    return (ports ?? []).map {
      ContainerPort(
        ip: $0.ip, privatePort: $0.privatePort, publicPort: $0.publicPort, protocolName: $0.type)
    }.filter { port in
      let mapping = ContainerPort(
        ip: port.boundAddress, privatePort: port.privatePort, publicPort: port.publicPort,
        protocolName: port.protocolName)
      return seen.insert(mapping).inserted
    }
  }

  /// `Names` holds "/name" plus "/other/alias" entries for legacy links; the container's own name has one slash.
  private var displayName: String {
    let all = names ?? []
    let own = all.first { $0.hasPrefix("/") && !$0.dropFirst().contains("/") }
    guard let chosen = own ?? all.first else { return String(id.prefix(12)) }
    return chosen.hasPrefix("/") ? String(chosen.dropFirst()) : chosen
  }
}

/// `GET /containers/{id}/json`. `Config.Tty` decides how logs are framed, so it is required: a response
/// without it fails to decode rather than being read as a non-TTY container.
struct ContainerInspectWire: Decodable {
  struct State: Decodable {
    let running: Bool

    private enum CodingKeys: String, CodingKey { case running = "Running" }
  }

  struct Config: Decodable {
    let tty: Bool
    let environment: [String]?
    let workingDirectory: String?

    private enum CodingKeys: String, CodingKey {
      case tty = "Tty"
      case environment = "Env"
      case workingDirectory = "WorkingDir"
    }
  }

  struct HostConfig: Decodable {
    struct RestartPolicy: Decodable {
      let name: String?
      let maximumRetryCount: Int?

      private enum CodingKeys: String, CodingKey {
        case name = "Name"
        case maximumRetryCount = "MaximumRetryCount"
      }
    }

    let restartPolicy: RestartPolicy?

    private enum CodingKeys: String, CodingKey { case restartPolicy = "RestartPolicy" }
  }

  struct Mount: Decodable {
    let type: String?
    let name: String?
    let source: String?
    let destination: String
    let isWritable: Bool?

    private enum CodingKeys: String, CodingKey {
      case type = "Type"
      case name = "Name"
      case source = "Source"
      case destination = "Destination"
      case isWritable = "RW"
    }

    func toDomain() -> ContainerMount {
      let volumeName = type == "volume" ? name.nonEmpty : nil
      return ContainerMount(
        kind: type ?? "", source: volumeName ?? source ?? "", destination: destination,
        isWritable: isWritable ?? true)
    }
  }

  struct NetworkSettings: Decodable {
    let networks: [String: EmptyObject]?

    private enum CodingKeys: String, CodingKey { case networks = "Networks" }
  }

  let id: String
  let state: State
  let config: Config
  let path: String?
  let arguments: [String]?
  let hostConfig: HostConfig?
  let mounts: [Mount]?
  let networkSettings: NetworkSettings?

  private enum CodingKeys: String, CodingKey {
    case id = "Id"
    case state = "State"
    case config = "Config"
    case path = "Path"
    case arguments = "Args"
    case hostConfig = "HostConfig"
    case mounts = "Mounts"
    case networkSettings = "NetworkSettings"
  }

  func toDomain() -> ContainerDetail {
    ContainerDetail(
      id: ContainerID(rawValue: id),
      hasTTY: config.tty,
      isRunning: state.running,
      networkNames: (networkSettings?.networks ?? [:]).keys.sorted(),
      configuration: configuration
    )
  }

  private var configuration: ContainerConfiguration {
    ContainerConfiguration(
      command: [path.nonEmpty].compactMap(\.self) + (arguments ?? []),
      workingDirectory: config.workingDirectory.nonEmpty,
      restartPolicy: hostConfig?.restartPolicy?.name.flatMap { name in
        // The engine leaves the name empty when no policy was requested.
        ContainerRestartPolicy(
          name: name.isEmpty ? "no" : name,
          maximumRetryCount: hostConfig?.restartPolicy?.maximumRetryCount ?? 0)
      },
      mounts: (mounts ?? []).map { $0.toDomain() },
      environment: (config.environment ?? []).map(EnvironmentVariable.init(entry:)))
  }
}

struct EmptyObject: Decodable {
  init(from decoder: any Decoder) throws {}
}
