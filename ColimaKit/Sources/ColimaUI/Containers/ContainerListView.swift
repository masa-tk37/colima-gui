import ColimaCore
import SwiftUI

public struct ContainerListView: View {
  private let store: ContainerStore
  private let controller: VMController
  private let slots: ContainerOperationSlots
  @Binding private var selection: ContainerID?
  private let openShell: @MainActor (ContainerSummary) -> Void
  @State private var searchText = ""
  @State private var scope = ContainerScope.all
  @State private var notices: [ContainerID: DeleteNotice] = [:]
  /// One name per line: a Compose project name cannot contain a newline.
  @AppStorage("containers.collapsedProjects") private var collapsedProjects = ""

  /// - Parameters:
  ///   - slots: the instance the store was created with; it tells which containers have an operation running.
  ///   - selection: the selected container, for the owner to open its detail.
  public init(
    store: ContainerStore,
    controller: VMController,
    slots: ContainerOperationSlots,
    selection: Binding<ContainerID?>,
    openShell: @escaping @MainActor (ContainerSummary) -> Void
  ) {
    self.store = store
    self.controller = controller
    self.slots = slots
    _selection = selection
    self.openShell = openShell
  }

  public var body: some View {
    VStack(spacing: 0) {
      ConfirmationPresenter(
        origin: .window,
        request: store.pendingConfirmation,
        confirm: { store.confirm(id: $0) },
        dismiss: { store.dismissConfirmation() })
      content
        .safeAreaBar(edge: .top) { header }
    }
    .task { await store.monitor() }
    .onChange(of: store.projectOutcomes) { old, new in
      for name in Self.projectsWithNewFailures(old: old, new: new) {
        setExpanded(true, name)
      }
    }
  }

  private var content: some View {
    ResourceListGate(
      snapshot: store.containers,
      controller: controller,
      failureTitle: LocalizedStringResource("Can't load containers", bundle: #bundle),
      loadingTitle: LocalizedStringResource("Loading containers…", bundle: #bundle)
    ) {
      await store.refresh()
    } content: { containers in
      if containers.isEmpty {
        ContentUnavailableView(
          LocalizedStringResource("No containers", bundle: #bundle), systemImage: "shippingbox",
          description: Text("Containers you create appear here.", bundle: #bundle))
      } else {
        filteredList
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .safeAreaBar(edge: .top) { scopePicker }
      }
    }
  }

  private var header: some View {
    HStack(spacing: 8) {
      InlineSearchField(
        prompt: LocalizedStringResource("Search containers", bundle: #bundle),
        text: $searchText, focusModifiers: .command
      ) {
        if !searchText.isEmpty {
          Button(
            LocalizedStringResource("Clear search", bundle: #bundle),
            systemImage: "xmark.circle.fill"
          ) { searchText = "" }
          .foregroundStyle(.secondary)
        }
      }
      Button(LocalizedStringResource("Refresh", bundle: #bundle), systemImage: "arrow.clockwise") {
        Task { await store.refresh() }
      }
      .keyboardShortcut("r", modifiers: .command)
      .disabled(!controller.isDockerReady)
      .help(LocalizedStringResource("Refresh the container list", bundle: #bundle))
    }
    .labelStyle(.iconOnly)
    .buttonStyle(.borderless)
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
  }

  private var scopePicker: some View {
    Picker(LocalizedStringResource("Show", bundle: #bundle), selection: $scope) {
      ForEach(ContainerScope.allCases, id: \.self) { Text($0.title).tag($0) }
    }
    .pickerStyle(.segmented)
    .labelsHidden()
    .padding(.horizontal, 12)
    .padding(.bottom, 8)
  }

  @ViewBuilder
  private var filteredList: some View {
    let groups = store.groups.filtered(query: query, scope: scope, keeping: failedContainers)
    if !groups.isEmpty {
      list(groups)
    } else if query.isEmpty {
      ContentUnavailableView(scope.emptyTitle, systemImage: "shippingbox")
    } else {
      ContentUnavailableView.search(text: searchText)
    }
  }

  private var query: SearchQuery { SearchQuery(searchText) }

  private var failedContainers: Set<ContainerID> {
    store.projectOutcomes.values.reduce(into: Set(store.operationFailures.keys)) {
      $0.formUnion($1.failed.keys)
    }
  }

  private func list(_ groups: FilteredGroups) -> some View {
    List(selection: $selection) {
      ForEach(groups.projects, id: \.project.name) { item in
        let project = item.project
        ComposeProjectSection(
          project: project,
          visible: item.visible,
          outcome: store.projectOutcomes[project.name],
          operationFailures: store.operationFailures,
          slots: slots,
          notices: notices,
          actions: actions,
          isExpanded: isExpanded(project.name))
      }
      if !groups.ungrouped.isEmpty {
        Section {
          ForEach(groups.ungrouped) { container in
            ContainerRow(
              container: container,
              isOperating: slots.isBusy(container.id),
              failure: store.operationFailures[container.id],
              notice: notices[container.id],
              actions: actions)
          }
        } header: {
          HStack(spacing: 10) {
            Label {
              Text("Containers without a project", bundle: #bundle)
                .font(.headline)
                .foregroundStyle(.primary)
            } icon: {
              Image(systemName: "shippingbox").foregroundStyle(.secondary)
            }
            Text("\(groups.ungrouped.count) containers", bundle: #bundle)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
          .textCase(nil)
        }
      }
    }
  }

  private var collapsed: Set<String> {
    Set(collapsedProjects.split(separator: "\n").map(String.init))
  }

  private func isExpanded(_ name: String) -> Binding<Bool> {
    Binding(
      get: { !query.isEmpty || !collapsed.contains(name) },
      set: { setExpanded($0, name) })
  }

  private func setExpanded(_ expanded: Bool, _ name: String) {
    var names = collapsed
    if expanded { names.remove(name) } else { names.insert(name) }
    collapsedProjects = names.sorted().joined(separator: "\n")
  }

  /// A batch's failures are shown inside the section, so a collapsed project must open when a new one arrives.
  static func projectsWithNewFailures(
    old: [String: BatchOutcome<ContainerID>], new: [String: BatchOutcome<ContainerID>]
  ) -> Set<String> {
    Set(new.filter { name, outcome in !outcome.failed.isEmpty && old[name] != outcome }.keys)
  }

  private var actions: ContainerListActions {
    ContainerListActions(
      perform: { action, id in
        notices[id] = nil
        store.perform(action, on: id)
      },
      delete: { id in
        notices[id] = nil
        switch store.requestDelete(id) {
        case .confirmationRequested: break
        case .mustStopFirst: notices[id] = .stopFirst
        case .busy: notices[id] = .busy
        }
      },
      openShell: openShell,
      performProject: { action, project in
        store.performProject(action, on: project)
      })
  }
}

extension ContainerScope {
  fileprivate var title: LocalizedStringResource {
    switch self {
    case .all: LocalizedStringResource("All", bundle: #bundle)
    case .running:
      LocalizedStringResource(
        "containerState.running", defaultValue: "Running", bundle: #bundle)
    case .stopped:
      LocalizedStringResource("containerState.exited", defaultValue: "Stopped", bundle: #bundle)
    }
  }

  fileprivate var emptyTitle: LocalizedStringResource {
    switch self {
    case .all: LocalizedStringResource("No containers", bundle: #bundle)
    case .running: LocalizedStringResource("No running containers", bundle: #bundle)
    case .stopped: LocalizedStringResource("No stopped containers", bundle: #bundle)
    }
  }
}
