import ColimaCore
import ColimaProcess

/// Runs `docker exec` inside the VM, so the Mac needs no Docker CLI.
enum ContainerShellCommand {
  /// Prefers bash for its line editing; every image that has a shell at all has `sh`.
  private static let shell =
    "sh -c 'if command -v bash >/dev/null 2>&1; then exec bash; else exec sh; fi'"

  static func ssh(_ invocation: ColimaSSHInvocation, container: ShellSafeContainerID) -> String {
    ([invocation.sshPath]
      + invocation.interactiveArguments(
        "docker exec -it \(container.rawValue) \(shell)"))
      .map(ShellCommandScript.quote).joined(separator: " ")
  }

  /// The window may close when the command ends, taking the error with it. The exit code alone cannot tell a shell that
  /// never started from one whose last command failed, so the time it ran decides; 255 is ssh itself failing.
  static func keepingFailureVisible(_ command: String, notice: String) -> String {
    """
    started=$(date +%s)
    \(command)
    code=$?
    if [ $code -eq 255 ] || { [ $code -ne 0 ] && [ $(($(date +%s) - started)) -lt 3 ]; }; then
      printf '\\n%s\\n' \(ShellCommandScript.quote(notice))
      read -r _
    fi
    exit $code
    """
  }
}
