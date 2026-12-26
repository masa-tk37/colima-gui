import Testing

@testable import ColimaCore

private func container(
  _ name: String, image: String = "img", running: Bool = true, project: String? = nil,
  ports: [ContainerPort] = []
) -> ContainerSummary {
  ContainerSummary(
    id: ContainerID(rawValue: name), name: name, image: image,
    state: ContainerState(dockerState: running ? "running" : "exited"), ports: ports,
    labels: project.map { [ComposeGrouping.projectLabel: $0] } ?? [:], networkNames: [])
}

private let web = container(
  "web-1", image: "nginx:1.27", project: "shop",
  ports: [ContainerPort(ip: "0.0.0.0", privatePort: 80, publicPort: 8080, protocolName: "tcp")])
private let database = container("db-1", image: "postgres:17", running: false, project: "shop")
private let worker = container("worker-1", project: "batch")
private let scratch = container("scratch", image: "postgres:17")
private let groups = ComposeGrouping.group([web, database, worker, scratch])

private func names(_ filtered: FilteredGroups) -> [String] {
  filtered.projects.flatMap(\.visible).map(\.name) + filtered.ungrouped.map(\.name)
}

@Test func anInactiveFilterShowsEverything() {
  let filtered = groups.filtered()
  #expect(names(filtered) == ["worker-1", "web-1", "db-1", "scratch"])
  #expect(!filtered.isEmpty)
}

@Test(arguments: [
  ("web", ["web-1"]), ("postgres", ["db-1", "scratch"]), ("8080", ["web-1"]),
  ("shop", ["web-1", "db-1"]), ("nothing", []),
])
func theQueryLooksAtNameImagePortsAndProject(text: String, expected: [String]) {
  let filtered = groups.filtered(query: SearchQuery(text))
  #expect(names(filtered) == expected)
  #expect(filtered.isEmpty == expected.isEmpty)
}

@Test func theScopeSplitsRunningFromTheRest() {
  #expect(
    names(groups.filtered(scope: .running)) == [
      "worker-1", "web-1", "scratch",
    ])
  #expect(names(groups.filtered(scope: .stopped)) == ["db-1"])
}

@Test func aFilteredProjectStillKnowsEveryMember() throws {
  let filtered = groups.filtered(query: SearchQuery("nginx"))
  let shop = try #require(filtered.projects.first)
  #expect(filtered.projects.count == 1)
  #expect(shop.visible == [web])
  #expect(shop.project.containerIDs == [web.id, database.id])
}

@Test func aFailedContainerStaysOutsideItsScopeButNotOutsideTheQuery() {
  let kept: Set<ContainerID> = [database.id]
  #expect(
    names(groups.filtered(scope: .running, keeping: kept)) == [
      "worker-1", "web-1", "db-1", "scratch",
    ])
  #expect(
    names(
      groups.filtered(query: SearchQuery("worker"), scope: .running, keeping: kept)) == [
        "worker-1"
      ])
}
