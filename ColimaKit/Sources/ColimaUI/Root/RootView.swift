import ColimaCore
import SwiftUI

/// The VM controller's window confirmation is presented here because `VMOverviewView`, `VMSettingsView`, and the
/// sidebar's `SidebarVMStatusCard` only raise it.
public struct RootView: View {
  private let controller: VMController
  private let settingsModel: VMSettingsModel
  private let usageMonitor: VMUsageMonitor
  private let containerStore: ContainerStore
  private let imageStore: ImageStore
  private let volumeStore: VolumeStore
  private let networkStore: NetworkStore
  private let slots: ContainerOperationSlots
  private let sessions: ContainerSessionFactory
  private let machineController: MachineController
  private let terminal: TerminalModel
  private let agentRefresh: AgentRefreshModel

  /// Owned by the app so ⌘, can pick the settings page while this window is closed.
  @Binding private var selection: SidebarItem
  @State private var settingsTab = SettingsTab.colima
  @State private var selectedContainer: ContainerID?

  public init(
    selection: Binding<SidebarItem>,
    controller: VMController,
    settingsModel: VMSettingsModel,
    usageMonitor: VMUsageMonitor,
    containerStore: ContainerStore,
    imageStore: ImageStore,
    volumeStore: VolumeStore,
    networkStore: NetworkStore,
    slots: ContainerOperationSlots,
    sessions: ContainerSessionFactory,
    machineController: MachineController,
    terminal: TerminalModel,
    agentRefresh: AgentRefreshModel
  ) {
    _selection = selection
    self.controller = controller
    self.settingsModel = settingsModel
    self.usageMonitor = usageMonitor
    self.containerStore = containerStore
    self.imageStore = imageStore
    self.volumeStore = volumeStore
    self.networkStore = networkStore
    self.slots = slots
    self.sessions = sessions
    self.machineController = machineController
    self.terminal = terminal
    self.agentRefresh = agentRefresh
  }

  public var body: some View {
    NavigationSplitView {
      sidebar
        .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
    } detail: {
      VStack(spacing: 0) {
        ConfirmationPresenter(
          origin: .window,
          request: controller.pendingConfirmation,
          confirm: { controller.confirm(id: $0) },
          dismiss: { controller.dismissConfirmation() })
        screen
      }
    }
    .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
  }

  private var sidebar: some View {
    List(selection: sidebarSelection) {
      ForEach(SidebarItem.Group.allCases, id: \.self) { group in
        Section {
          ForEach(group.items, id: \.self) { item in
            Label(item.title, systemImage: item.systemImage)
              .tag(item)
          }
        } header: {
          // Padding inside the scroll content: insetting the list itself also moves the hard scroll edge down.
          Text(group.title)
            .padding(.top, group == SidebarItem.Group.allCases.first ? 15 : 0)
        }
      }
    }
    .scrollEdgeEffectStyle(.hard, for: .top)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      SidebarVMStatusCard(controller: controller)
    }
    .accessibilityLabel(LocalizedStringResource("Sidebar", bundle: #bundle))
  }

  private var sidebarSelection: Binding<SidebarItem?> {
    Binding(
      get: { selection },
      set: { if let item = $0 { selection = item } })
  }

  @ViewBuilder
  private var screen: some View {
    switch selection {
    case .overview:
      VMOverviewView(controller: controller, usageMonitor: usageMonitor)
    case .settings:
      SettingsView(
        tab: $settingsTab, model: settingsModel, controller: controller, terminal: terminal,
        agentRefresh: agentRefresh)
    case .containers:
      containers
    case .images:
      ImageListView(store: imageStore, controller: controller)
    case .volumes:
      VolumeListView(store: volumeStore, controller: controller)
    case .networks:
      NetworkListView(store: networkStore, controller: controller)
    case .machines:
      MachineListView(
        controller: machineController, terminal: terminal,
        openSettings: {
          settingsTab = .app
          selection = .settings
        })
    }
  }

  /// The list stays mounted next to the detail because it runs the list monitor. Both sit in the window's
  /// detail column, so the detail's title and toolbar items reach the window toolbar.
  private var containers: some View {
    HStack(spacing: 0) {
      ContainerListView(
        store: containerStore, controller: controller, slots: slots, selection: $selectedContainer
      )
      .frame(minWidth: 420, idealWidth: 480, maxWidth: 560)
      Divider()
      containerDetail
        .frame(minWidth: 360, maxWidth: .infinity)
    }
    .navigationTitle(LocalizedStringResource("Containers", bundle: #bundle))
  }

  @ViewBuilder
  private var containerDetail: some View {
    if let selectedContainer {
      ContainerDetailView(
        containerID: selectedContainer,
        store: containerStore,
        networks: networkStore,
        sessions: sessions,
        slots: slots)
    } else {
      ContentUnavailableView(
        LocalizedStringResource("Select a container", bundle: #bundle), systemImage: "shippingbox",
        description: Text(
          "Choose a container from the list to see its details, logs, and stats.", bundle: #bundle))
    }
  }
}
