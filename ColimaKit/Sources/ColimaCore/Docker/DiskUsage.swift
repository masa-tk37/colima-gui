public struct DiskUsage: Sendable, Equatable {
  public enum Kind: Sendable, CaseIterable {
    case images, containers, volumes, buildCache
  }

  public struct Category: Sendable, Equatable {
    public let totalBytes: Int64
    public let reclaimableBytes: Int64

    public init(totalBytes: Int64, reclaimableBytes: Int64) {
      self.totalBytes = totalBytes
      self.reclaimableBytes = reclaimableBytes
    }
  }

  public let images: Category
  public let containers: Category
  public let volumes: Category
  public let buildCache: Category

  public init(images: Category, containers: Category, volumes: Category, buildCache: Category) {
    self.images = images
    self.containers = containers
    self.volumes = volumes
    self.buildCache = buildCache
  }

  public var totalBytes: Int64 { Kind.allCases.reduce(0) { $0 + self[$1].totalBytes } }

  public subscript(kind: Kind) -> Category {
    switch kind {
    case .images: images
    case .containers: containers
    case .volumes: volumes
    case .buildCache: buildCache
    }
  }
}

public enum BuildCachePruneOutcome: Sendable, Equatable {
  case reclaimed(bytes: Int64)
  case failed(String)
}
