import Foundation

/// Images other than the untagged ones are deleted only when the user opts in.
public struct ImagePrunePlan: Sendable, Equatable, Identifiable {
  public let id = UUID()
  public let untagged: [ImageRow]
  public let others: [ImageRow]

  init(images: [ImageSummary], danglingIDs: Set<String>, usedIDs: Set<String>) {
    let unused = images.filter { !usedIDs.contains($0.id) }
    untagged = unused.filter { danglingIDs.contains($0.id) }.flatMap(\.rows)
    others = unused.filter { !danglingIDs.contains($0.id) }.flatMap(\.rows)
  }

  public var isEmpty: Bool { untagged.isEmpty && others.isEmpty }

  public func targets(includingOthers: Bool) -> [ImageRow] {
    includingOthers ? untagged + others : untagged
  }
}

public struct ImagePruneReport: Sendable, Equatable {
  public let deletedCount: Int
  /// Measured from the engine's disk usage before and after, because images share layers; `nil` when it could not be
  /// read.
  public let reclaimedBytes: Int64?
  public let failures: [ImageReference: String]
}
