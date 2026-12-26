import Foundation

/// Runs a command in the `default` VM over plain ssh instead of `colima ssh`.
package struct ColimaSSHInvocation: Sendable {
  package let homeDirectory: String
  package let sshPath: String

  package init(homeDirectory: String = NSHomeDirectory(), sshPath: String = "/usr/bin/ssh") {
    self.homeDirectory = homeDirectory
    self.sshPath = sshPath
  }

  /// Lima writes this for `ssh -F` when it starts the `default` VM (Lima instance `colima`).
  package var configPath: String { homeDirectory + "/.colima/_lima/colima/ssh.config" }

  /// `ControlMaster=no`: with Lima's master gone, `auto` would leave a persistent master as a child of the caller.
  private var options: [String] {
    ["-F", configPath, "-o", "ControlMaster=no", "-o", "BatchMode=yes"]
  }

  /// The VM's shell interprets `remoteCommand`.
  package func interactiveArguments(_ remoteCommand: String) -> [String] {
    options + ["-t", "lima-colima", remoteCommand]
  }

  package func make(_ command: [String], timeout: Duration?) -> ProcessInvocation {
    ProcessInvocation(
      executable: sshPath,
      arguments: options + ["lima-colima"] + command,
      environment: ChildEnvironment.current(),
      workingDirectory: homeDirectory,
      timeout: timeout
    )
  }
}
