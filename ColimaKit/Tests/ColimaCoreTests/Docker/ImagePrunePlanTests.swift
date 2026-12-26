import Foundation
import Testing

@testable import ColimaCore

private func image(_ id: String, _ tags: [String] = []) -> ImageSummary {
  ImageSummary(id: id, repoTags: tags, size: 10, created: Date(timeIntervalSince1970: 0))
}

@Suite struct ImagePrunePlanTests {
  @Test func usedImagesAreLeftOutAndOnlyWhatTheEngineCallsDanglingIsUntagged() {
    let plan = ImagePrunePlan(
      images: [
        image("dangling"), image("used-dangling"), image("by-digest"), image("tagged", ["a:1"]),
        image("used", ["b:1"]),
      ],
      danglingIDs: ["dangling", "used-dangling"], usedIDs: ["used", "used-dangling"])

    #expect(plan.untagged.map(\.imageID) == ["dangling"])
    #expect(plan.others.map(\.imageID) == ["by-digest", "tagged"])
    #expect(plan.targets(includingOthers: false).map(\.imageID) == ["dangling"])
    #expect(plan.targets(includingOthers: true).count == 3)
  }

  @Test func everyTagOfAnUnusedImageIsATarget() {
    let plan = ImagePrunePlan(
      images: [image("web", ["web:1", "web:latest"])], danglingIDs: [], usedIDs: [])
    #expect(plan.others.map(\.reference.value) == ["web:1", "web:latest"])
  }
}

@Suite struct ShellSafeContainerIDTests {
  @Test func aFullLowercaseHexIDIsAccepted() {
    let id = String(repeating: "0a9f", count: 16)
    #expect(ShellSafeContainerID(ContainerID(rawValue: id))?.rawValue == id)
  }

  @Test(arguments: [
    "", "web", String(repeating: "a", count: 63), String(repeating: "a", count: 65),
    String(repeating: "A", count: 64), String(repeating: "a", count: 63) + ";",
    String(repeating: "a", count: 63) + "\n", String(repeating: "a", count: 63) + "g",
    String(repeating: "ａ", count: 64),
  ])
  func anythingElseIsRejected(_ raw: String) {
    #expect(ShellSafeContainerID(ContainerID(rawValue: raw)) == nil)
  }
}
