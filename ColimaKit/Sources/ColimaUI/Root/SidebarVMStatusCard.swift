import ColimaCore
import SwiftUI

struct SidebarVMStatusCard: View {
  let controller: VMController

  var body: some View {
    let presentation = MenuBarPresentation(controller: controller)
    VStack(alignment: .leading, spacing: 8) {
      heading(presentation)
      if let detail = presentation.statusDetail {
        Text(verbatim: detail)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(2)
          .help(detail)
      }
      if let failureTitle = presentation.failureTitle {
        Label(failureTitle, systemImage: "exclamationmark.triangle.fill")
          .font(.caption)
          .foregroundStyle(.orange)
          .lineLimit(1)
          .help(Text(failureTitle))
      }
      if case .present(let instance) = controller.observation {
        allocation(instance)
      }
      if presentation.showsDataDiskNote {
        DataDiskNote()
      }
      primaryAction(presentation.primaryAction)
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 10))
    .padding(10)
    .accessibilityElement(children: .contain)
  }

  private func heading(_ presentation: MenuBarPresentation) -> some View {
    HStack(spacing: 6) {
      Group {
        if presentation.isBusy {
          ProgressView().controlSize(.mini)
        } else {
          Image(systemName: presentation.statusSymbol)
            .foregroundStyle(presentation.tone.color)
        }
      }
      .frame(width: 16)
      Text("Docker VM", bundle: #bundle)
        .font(.headline)
      Spacer(minLength: 4)
      Text(presentation.statusTitle)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
    .accessibilityElement(children: .combine)
  }

  private func allocation(_ instance: VMInstance) -> some View {
    VStack(spacing: 4) {
      allocationRow(LocalizedStringResource("CPU", bundle: #bundle), value: instance.cpusText)
      allocationRow(LocalizedStringResource("Memory", bundle: #bundle), value: instance.memoryText)
    }
    .font(.callout.monospacedDigit())
  }

  private func allocationRow(_ title: LocalizedStringResource, value: String) -> some View {
    HStack {
      Text(title).foregroundStyle(.secondary)
      Spacer(minLength: 8)
      Text(verbatim: value)
    }
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private func primaryAction(_ action: MenuBarPresentation.PrimaryAction) -> some View {
    switch action {
    case .start(let title):
      actionButton(title, systemImage: "play.fill") { controller.start() }
        .disabled(!controller.canStart)
    case .stop:
      HStack(spacing: 6) {
        actionButton(LocalizedStringResource("Stop", bundle: #bundle), systemImage: "stop.fill") {
          controller.requestStop(from: .window)
        }
        Button {
          controller.requestRestart()
        } label: {
          Label(LocalizedStringResource("Restart", bundle: #bundle), systemImage: "arrow.clockwise")
            .labelStyle(.iconOnly)
        }
        .controlSize(.large)
        .help(LocalizedStringResource("Restart", bundle: #bundle))
      }
      .disabled(!controller.canRequestStopOrRestart)
    case .none:
      EmptyView()
    }
  }

  private func actionButton(
    _ title: LocalizedStringResource, systemImage: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Label(title, systemImage: systemImage)
        .frame(maxWidth: .infinity)
    }
    .controlSize(.large)
  }
}
