public struct ContainerConfiguration: Sendable, Equatable {
  /// The entrypoint and its arguments, already merged by the engine.
  public let command: [String]
  public let workingDirectory: String?
  public let restartPolicy: ContainerRestartPolicy?
  public let mounts: [ContainerMount]
  public let environment: [EnvironmentVariable]

  public init(
    command: [String] = [], workingDirectory: String? = nil,
    restartPolicy: ContainerRestartPolicy? = nil, mounts: [ContainerMount] = [],
    environment: [EnvironmentVariable] = []
  ) {
    self.command = command
    self.workingDirectory = workingDirectory
    self.restartPolicy = restartPolicy
    self.mounts = mounts
    self.environment = environment
  }

  public var commandLine: String {
    command.map(Self.shellQuoted).joined(separator: " ")
  }

  private static func shellQuoted(_ argument: String) -> String {
    let isPlain =
      !argument.isEmpty
      && argument.allSatisfy { character in
        character.isASCII
          && (character.isLetter || character.isNumber || "_-./:=@%+,".contains(character))
      }
    return isPlain ? argument : "'" + argument.replacing("'", with: #"'\''"#) + "'"
  }
}

public struct ContainerRestartPolicy: Sendable, Equatable {
  /// Docker's own name: `no`, `always`, `unless-stopped`, or `on-failure`.
  public let name: String
  public let maximumRetryCount: Int

  public init(name: String, maximumRetryCount: Int) {
    self.name = name
    self.maximumRetryCount = maximumRetryCount
  }
}

public struct ContainerMount: Sendable, Equatable {
  /// Docker's own name: `bind`, `volume`, `tmpfs`, and so on.
  public let kind: String
  /// A volume's name, or the path in the VM for other kinds.
  public let source: String
  public let destination: String
  public let isWritable: Bool

  public init(kind: String, source: String, destination: String, isWritable: Bool) {
    self.kind = kind
    self.source = source
    self.destination = destination
    self.isWritable = isWritable
  }
}

/// Values often hold credentials, so none of the textual representations include them.
public struct EnvironmentVariable: Sendable, Equatable, CustomStringConvertible,
  CustomDebugStringConvertible, CustomReflectable
{
  public let name: String
  public let value: String

  public init(name: String, value: String) {
    self.name = name
    self.value = value
  }

  public init(entry: String) {
    let parts = entry.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
    self.init(name: String(parts[0]), value: parts.count > 1 ? String(parts[1]) : "")
  }

  public var description: String { "\(name)=<hidden>" }
  public var debugDescription: String { description }
  public var customMirror: Mirror { Mirror(self, children: ["name": name]) }
}
