import ColimaCore
import SwiftUI

struct ContainerStatusText: View {
  let status: ContainerStatus

  var body: some View {
    Text(verbatim: status.text)
      .foregroundStyle(
        (status.exitCode ?? 0) == 0 ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
  }
}

struct ContainerHealthBadge: View {
  let health: ContainerHealth

  var body: some View {
    TagBadge(title: title, tint: tint)
      .help(LocalizedStringResource("Health check result", bundle: #bundle))
  }

  private var title: LocalizedStringResource {
    switch health {
    case .starting: LocalizedStringResource("Checking health", bundle: #bundle)
    case .healthy: LocalizedStringResource("Healthy", bundle: #bundle)
    case .unhealthy: LocalizedStringResource("Unhealthy", bundle: #bundle)
    }
  }

  private var tint: Color {
    switch health {
    case .starting: .orange
    case .healthy: .green
    case .unhealthy: .red
    }
  }
}
