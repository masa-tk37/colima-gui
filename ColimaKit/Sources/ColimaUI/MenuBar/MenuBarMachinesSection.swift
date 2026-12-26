import ColimaCore
import SwiftUI

struct MenuBarMachinesSection: View {
  let controller: MachineController
  let terminal: TerminalModel
  let closeMenu: () -> Void

  var body: some View {
    let rows = controller.rows()
    VStack(alignment: .leading, spacing: 0) {
      MenuBarSectionHeader(title: LocalizedStringResource("Linux Machines", bundle: #bundle))
      MenuBarRowList(rows: rows) { row in
        MenuBarMachineRow(
          row: row, state: MachineRowActionState(row: row, controller: controller),
          failure: controller.failures[row.id],
          start: { controller.requestStart(row.name, from: .menuBar) },
          stop: { controller.stop(row.name) },
          openShell: { openShell(row) })
      }
      // Always mounted: a refused approval is shown by the presenter after the request is already gone.
      ConfirmationPresenter(
        origin: .menuBar,
        request: controller.pendingConfirmation,
        confirm: { controller.confirm(id: $0) },
        dismiss: { controller.dismissConfirmation() }
      )
      .padding(.horizontal, 8)
      if let failure = terminal.machineShellFailure.map(ShellFailureBanner.init) {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: failure.title).font(.callout)
          Text(verbatim: failure.message).font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
      }
    }
    .padding(.vertical, 6)
  }

  private func openShell(_ row: MachineRow) {
    Task {
      if await terminal.openShell(for: row.name, workdir: row.instance?.guestHome) { closeMenu() }
    }
  }
}

private struct MenuBarMachineRow: View {
  let row: MachineRow
  let state: MachineRowActionState
  let failure: MachineOperationFailure?
  let start: () -> Void
  let stop: () -> Void
  let openShell: () -> Void

  var body: some View {
    let cells = MachineRowCells(row: row)
    MenuBarResourceRow(
      name: cells.name,
      detail: [cells.state.label, row.ipAddress].compactMap(\.self).joined(separator: " · "),
      dot: cells.state.dotColor, failure: failure?.cause.message
    ) {
      MachineToggleButton(toggle: state.toggle, start: start, stop: stop)
      CircleActionButton(
        title: LocalizedStringResource("Open shell", bundle: #bundle), systemImage: "terminal",
        isEnabled: state.shellEnabled, action: openShell)
    }
  }
}
