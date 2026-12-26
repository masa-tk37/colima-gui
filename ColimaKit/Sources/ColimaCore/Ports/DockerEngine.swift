/// Every method throws `.cancelled` when the calling task is cancelled, whatever the underlying error was.
public protocol DockerEngine: Sendable {
  func listContainers() async throws(DockerError) -> [ContainerSummary]
  func inspectContainer(id: ContainerID) async throws(DockerError) -> ContainerDetail
  /// An engine answer of "already in that state" (304) is a success.
  func perform(_ action: ContainerAction, on id: ContainerID) async throws(DockerError)
  func removeContainer(id: ContainerID) async throws(DockerError)
  func containerStats(id: ContainerID) async throws(DockerError) -> ContainerStatsSample
  /// Every line of the raw stream starts with the engine's timestamp.
  func consumeLogs(
    id: ContainerID,
    tail: Int,
    follow: Bool,
    onChunk: @Sendable ([UInt8]) async -> Void
  ) async throws(DockerError)

  func listImages() async throws(DockerError) -> [ImageSummary]
  /// Images the engine itself counts as untagged. One pulled by digest has no tag but is not among them.
  func danglingImageIDs() async throws(DockerError) -> Set<String>
  func removeImage(_ reference: ImageReference) async throws(DockerError)

  func diskUsage() async throws(DockerError) -> DiskUsage
  /// The image part of `diskUsage()`, without making the engine measure volumes and containers.
  func imageDiskUsage() async throws(DockerError) -> DiskUsage.Category
  func pruneBuildCache() async throws(DockerError) -> Int64

  func listVolumes(danglingOnly: Bool) async throws(DockerError) -> [VolumeSummary]
  /// - Parameter quickly: gives up after seconds instead of waiting for the engine to measure large volumes.
  func volumeSizes(quickly: Bool) async throws(DockerError) -> [String: VolumeSize]
  func removeVolume(name: String) async throws(DockerError)

  func listNetworks(danglingOnly: Bool) async throws(DockerError) -> [NetworkSummary]
  func inspectNetwork(id: NetworkID) async throws(DockerError) -> NetworkDetail
  func createNetwork(_ request: ValidatedNetworkCreate) async throws(DockerError) -> NetworkID
  func removeNetwork(_ id: DeletableNetworkID) async throws(DockerError)
  func connect(container: ContainerID, to network: NetworkID) async throws(DockerError)
  func disconnect(container: ContainerID, from network: NetworkID) async throws(DockerError)
}
