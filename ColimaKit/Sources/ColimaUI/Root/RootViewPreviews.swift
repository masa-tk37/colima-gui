#if DEBUG
  import ColimaCore
  import SwiftUI

  @MainActor
  private struct RootPreviewScene {
    let containers: ContainerStoreScene
    let settings: VMSettingsScene
    let images: ImageStoreScene
    let volumes: VolumeStoreScene
    let machines: MachineControllerScene
    let terminal: TerminalModelScene
    let usage: VMUsageMonitor
  }

  #Preview("Root screen") {
    @Previewable @State var selection = SidebarItem.overview
    PreviewHost {
      let containers = await ContainerStorePreviews.make(.listed)
      return RootPreviewScene(
        containers: containers,
        settings: await VMSettingsModelPreviews.make(.save),
        images: await ImageStorePreviews.make(.listed),
        volumes: await VolumeStorePreviews.make(.listed),
        machines: await MachineControllerPreviews.make(.mixed),
        terminal: await TerminalModelPreviews.make(.available),
        usage: VMUsageMonitor(controller: containers.controller, cli: containers.cli))
    } content: { scene in
      RootView(
        selection: $selection,
        controller: scene.containers.controller,
        settingsModel: scene.settings.settings,
        usageMonitor: scene.usage,
        containerStore: scene.containers.store,
        imageStore: scene.images.store,
        diskUsage: DiskUsageStore(
          engine: scene.containers.engine, controller: scene.containers.controller),
        volumeStore: scene.volumes.store,
        networkStore: scene.containers.networks,
        slots: scene.containers.slots,
        sessions: scene.containers.sessions,
        machineController: scene.machines.controller,
        terminal: scene.terminal.model,
        agentRefresh: AgentRefreshModel(refresh: { nil })
      )
      .task { await scene.usage.run() }
      .frame(width: 1100, height: 720)
    }
  }
#endif
