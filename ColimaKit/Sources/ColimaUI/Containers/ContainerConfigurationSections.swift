import ColimaCore
import SwiftUI

struct ContainerConfigurationSections: View {
  let snapshot: ResourceSnapshot<ContainerConfiguration>

  var body: some View {
    if let configuration = snapshot.value {
      ContainerCommandSection(configuration: configuration)
      ContainerMountsSection(mounts: configuration.mounts)
      ContainerEnvironmentSection(variables: configuration.environment)
    } else {
      Section(LocalizedStringResource("Configuration", bundle: #bundle)) {
        if let error = snapshot.error {
          let reason = error.displayMessage
          InlineErrorRow(
            summary: LocalizedStringResource(
              "Couldn't load the configuration: \(reason)", bundle: #bundle),
            reason: reason)
        } else {
          ProgressView().controlSize(.small)
        }
      }
    }
  }
}

private struct ContainerCommandSection: View {
  let configuration: ContainerConfiguration

  var body: some View {
    Section(LocalizedStringResource("Configuration", bundle: #bundle)) {
      if !configuration.command.isEmpty {
        LabeledContent(LocalizedStringResource("Command", bundle: #bundle)) {
          Text(verbatim: configuration.commandLine)
            .font(.callout.monospaced())
            .textSelection(.enabled)
        }
      }
      if let directory = configuration.workingDirectory {
        LabeledContent(LocalizedStringResource("Working directory", bundle: #bundle)) {
          Text(verbatim: directory).font(.callout.monospaced()).textSelection(.enabled)
        }
      }
      if let policy = configuration.restartPolicy {
        LabeledContent(LocalizedStringResource("Restart policy", bundle: #bundle)) {
          policy.label
        }
      }
    }
  }
}

extension ContainerRestartPolicy {
  /// Docker's own names stay untranslated because they are what a Compose file spells.
  fileprivate var label: Text {
    if name == "no" { return Text("Doesn't restart automatically", bundle: #bundle) }
    guard maximumRetryCount > 0 else { return Text(verbatim: name) }
    return Text("\(name) (up to \(maximumRetryCount) times)", bundle: #bundle)
  }
}

private struct ContainerMountsSection: View {
  let mounts: [ContainerMount]

  var body: some View {
    Section(LocalizedStringResource("Mounts", bundle: #bundle)) {
      if mounts.isEmpty {
        Text("No mounts", bundle: #bundle).foregroundStyle(.secondary)
      }
      ForEach(Array(mounts.enumerated()), id: \.offset) { _, mount in
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 6) {
            Text(verbatim: mount.destination).fontWeight(.medium)
            Text(verbatim: mount.kind).foregroundStyle(.secondary)
            if !mount.isWritable {
              TagBadge(title: LocalizedStringResource("Read-only", bundle: #bundle))
            }
          }
          if !mount.source.isEmpty {
            Text(verbatim: mount.source).foregroundStyle(.secondary)
          }
        }
        .font(.callout.monospaced())
        .textSelection(.enabled)
      }
    }
  }
}

private struct ContainerEnvironmentSection: View {
  let variables: [EnvironmentVariable]
  @State private var revealed: Set<Int> = []

  var body: some View {
    Section {
      DisclosureGroup {
        ForEach(Array(variables.enumerated()), id: \.offset) { index, variable in
          row(variable, at: index)
        }
      } label: {
        Text("Environment variables (\(variables.count))", bundle: #bundle)
      }
      .disabled(variables.isEmpty)
    }
    .onChange(of: variables) { revealed = [] }
  }

  private func row(_ variable: EnvironmentVariable, at index: Int) -> some View {
    let isRevealed = revealed.contains(index)
    return HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(verbatim: variable.name)
        .textSelection(.enabled)
      Spacer(minLength: 12)
      if isRevealed {
        Text(verbatim: variable.value)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.trailing)
          .textSelection(.enabled)
      } else {
        Text(verbatim: "••••••••")
          .foregroundStyle(.tertiary)
          .accessibilityLabel(LocalizedStringResource("Hidden value", bundle: #bundle))
      }
      Button(
        isRevealed
          ? LocalizedStringResource("Hide the value of \(variable.name)", bundle: #bundle)
          : LocalizedStringResource("Show the value of \(variable.name)", bundle: #bundle),
        systemImage: isRevealed ? "eye.slash" : "eye"
      ) {
        if isRevealed { revealed.remove(index) } else { revealed.insert(index) }
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
    }
    .font(.callout.monospaced())
  }
}
