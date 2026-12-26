#if DEBUG
  import ColimaCore
  import SwiftUI

  private struct IconPreview: View {
    let scenario: VMControllerPreviews.Scenario

    var body: some View {
      PreviewHost {
        await VMControllerPreviews.make(scenario)
      } content: { scene in
        MenuBarIcon(state: scene.controller.displayState)
          .font(.largeTitle)
      }
      .padding(24)
    }
  }

  private struct MenuPreview: View {
    let scenario: VMControllerPreviews.Scenario
    var containers = ContainerStorePreviews.Scenario.listed
    var machines = MachineControllerPreviews.Scenario.noMachines
    var terminal = TerminalModelPreviews.Scenario.available

    var body: some View {
      PreviewHost {
        MenuPreviewScene(
          vm: await VMControllerPreviews.make(scenario),
          containers: await ContainerStorePreviews.make(containers),
          machines: await MachineControllerPreviews.make(machines),
          terminal: await TerminalModelPreviews.make(terminal))
      } content: { scene in
        MenuBarContentView(
          controller: scene.vm.controller, containers: scene.containers.store,
          slots: scene.containers.slots, machines: scene.machines.controller,
          terminal: scene.terminal.model, openMainWindow: {})
      }
    }
  }

  @MainActor
  private struct MenuPreviewScene {
    let vm: VMControllerScene
    let containers: ContainerStoreScene
    let machines: MachineControllerScene
    let terminal: TerminalModelScene
  }

  #Preview("Icon: running") {
    IconPreview(scenario: .running)
  }

  #Preview("Icon: stopped") {
    IconPreview(scenario: .stopped)
  }

  #Preview("Icon: starting") {
    IconPreview(scenario: .starting)
  }

  #Preview("Icon: stopping") {
    IconPreview(scenario: .stopping)
  }

  #Preview("Menu: running") {
    MenuPreview(scenario: .running)
  }

  #Preview("Menu: containers and machines") {
    MenuPreview(scenario: .running, machines: .mixed)
  }

  #Preview("Menu: container operations in progress") {
    MenuPreview(scenario: .running, containers: .operating)
  }

  #Preview("Menu: shell failed") {
    MenuPreview(scenario: .running, machines: .mixed, terminal: .shellApplicationNotFound)
  }

  #Preview("Menu: stopped") {
    MenuPreview(scenario: .stopped)
  }

  #Preview("Menu: broken") {
    MenuPreview(scenario: .broken)
  }

  #Preview("Menu: not created") {
    MenuPreview(scenario: .absent)
  }

  #Preview("Menu: unknown state") {
    MenuPreview(scenario: .unknown)
  }

  #Preview("Menu: Colima not detected") {
    MenuPreview(scenario: .colimaMissing)
  }

  #Preview("Menu: starting") {
    MenuPreview(scenario: .starting)
  }

  #Preview("Menu: stopping") {
    MenuPreview(scenario: .stopping)
  }

  #Preview("Menu: last failure") {
    MenuPreview(scenario: .startFailed)
  }

  #Preview("Menu: data disk remains") {
    MenuPreview(scenario: .dataDiskMayRemain)
  }

  #Preview("Menu: abort available") {
    MenuPreview(scenario: .startingAbortable)
  }

  #Preview("Menu: stop confirmation (from menu bar)") {
    MenuPreview(scenario: .pendingStopFromMenuBar)
  }
#endif
