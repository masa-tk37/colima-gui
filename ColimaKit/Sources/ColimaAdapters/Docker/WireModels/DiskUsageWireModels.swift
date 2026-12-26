import ColimaCore

/// `GET /system/df`. The engine omits a figure that is zero.
struct SystemDfUsageWire: Decodable {
  struct Usage: Decodable {
    let totalSize: Int64?
    let reclaimable: Int64?

    private enum CodingKeys: String, CodingKey {
      case totalSize = "TotalSize"
      case reclaimable = "Reclaimable"
    }
  }

  let images: Usage?
  let containers: Usage?
  let volumes: Usage?
  let buildCache: Usage?

  private enum CodingKeys: String, CodingKey {
    case images = "ImageUsage"
    case containers = "ContainerUsage"
    case volumes = "VolumeUsage"
    case buildCache = "BuildCacheUsage"
  }

  func toDomain() -> DiskUsage {
    DiskUsage(
      images: Self.category(images), containers: Self.category(containers),
      volumes: Self.category(volumes), buildCache: Self.category(buildCache))
  }

  private static func category(_ usage: Usage?) -> DiskUsage.Category {
    DiskUsage.Category(
      totalBytes: usage?.totalSize ?? 0, reclaimableBytes: usage?.reclaimable ?? 0)
  }
}

struct BuildPruneWire: Decodable {
  let spaceReclaimed: Int64?

  private enum CodingKeys: String, CodingKey { case spaceReclaimed = "SpaceReclaimed" }
}
