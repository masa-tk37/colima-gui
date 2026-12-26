public enum ContainerScope: Sendable, CaseIterable {
  case all, running, stopped

  func contains(_ state: ContainerState) -> Bool {
    switch self {
    case .all: true
    case .running: state.isRunning
    case .stopped: !state.isRunning
    }
  }
}

/// `project` keeps every member, so batch operations and counts never depend on what a filter hides.
public struct FilteredProject: Sendable, Equatable {
  public let project: ComposeProject
  public let visible: [ContainerSummary]
}

public struct FilteredGroups: Sendable, Equatable {
  public let projects: [FilteredProject]
  public let ungrouped: [ContainerSummary]

  public var isEmpty: Bool { projects.isEmpty && ungrouped.isEmpty }
}

extension ContainerGroups {
  /// - Parameter keeping: containers shown whatever the scope, as long as the query matches; a failed operation can
  ///   move a container out of the scope, and its error must not vanish with it.
  public func filtered(
    query: SearchQuery = SearchQuery(""), scope: ContainerScope = .all,
    keeping: Set<ContainerID> = []
  ) -> FilteredGroups {
    let isVisible = { (container: ContainerSummary) in
      (scope.contains(container.state) || keeping.contains(container.id))
        && (query.isEmpty || query.matches(container.searchableText))
    }
    return FilteredGroups(
      projects: projects.compactMap { project in
        let visible = project.containers.filter(isVisible)
        return visible.isEmpty ? nil : FilteredProject(project: project, visible: visible)
      },
      ungrouped: ungrouped.filter(isVisible))
  }
}

extension ContainerSummary: SearchableRow {
  public var searchableText: [String] {
    [name, image, labels[ComposeGrouping.projectLabel] ?? ""]
      + ports.flatMap { [String($0.privatePort)] + ($0.publicPort.map { [String($0)] } ?? []) }
  }
}
