import ColimaCore
import Foundation
import Testing

@testable import ColimaAdapters

private let shortTimeouts = DockerHTTPTransport.Timeouts(
  read: .seconds(5),
  mutate: .seconds(5),
  logHead: .seconds(5)
)

private func jsonReply(_ body: Data) -> ScriptedBehavior {
  .reply(
    ScriptedReply(status: 200, headers: ["Content-Type": "application/json"], body: Array(body)))
}

private func jsonReply(_ text: String) -> ScriptedBehavior {
  jsonReply(Data(text.utf8))
}

private func errorReply(_ status: Int, _ message: String) -> ScriptedBehavior {
  .reply(
    ScriptedReply(
      status: status,
      headers: ["Content-Type": "application/json"],
      body: Array(#"{"message":"\#(message)"}"#.utf8)
    ))
}

private func withClient<T: Sendable>(
  _ server: TestUnixHTTPServer,
  timeouts: DockerHTTPTransport.Timeouts = shortTimeouts,
  _ body: (DockerEngineClient) async throws -> T
) async throws -> T {
  let client = DockerEngineClient(socketPath: server.socketPath, timeouts: timeouts)
  do {
    let value = try await body(client)
    await client.shutdown()
    return value
  } catch {
    await client.shutdown()
    throw error
  }
}

private func failure<T>(_ operation: () async throws -> T) async -> DockerError? {
  do {
    _ = try await operation()
    return nil
  } catch {
    if let error = error as? DockerError { return error }
    Issue.record("the client threw a non-DockerError: \(error)")
    return .unexpectedResponse(detail: String(describing: error))
  }
}

@Suite struct DockerEngineClientImageVolumeTests {
  // MARK: Images

  @Test func listsImages() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(
      method: "GET", path: "/v1.54/images/json",
      jsonReply(try wireFixture("docker-images-list.json")))

    let images = try await withClient(server) { try await $0.listImages() }

    let request = try #require(server.requests.first)
    #expect(request.method == "GET")
    #expect(request.path == "/v1.54/images/json")
    #expect(request.query == nil)
    #expect(images.count == 1)
    #expect(images.first?.repoTags == ["amazon/aws-cli:latest", "cgprobe-img:a", "cgprobe-img:b"])
    #expect(images.first?.size == 691_953_477)
  }

  @Test func removesATaggedImageAsOnePercentEncodedSegmentWithoutForceAndKeepingParents()
    async throws
  {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(jsonReply(#"[{"Untagged":"amazon/aws-cli:latest"}]"#))

    try await withClient(server) {
      try await $0.removeImage(.tag(repository: "amazon/aws-cli", tag: "latest"))
    }

    let request = try #require(server.requests.first)
    #expect(request.method == "DELETE")
    #expect(request.path == "/v1.54/images/amazon%2Faws-cli%3Alatest")
    #expect(request.queryItems == ["force": "false", "noprune": "true"])
    #expect(request.query?.contains("force=false") == true)
    #expect(request.query?.contains("noprune=true") == true)
  }

  @Test func removesAnUntaggedImageByItsID() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(jsonReply(#"[{"Deleted":"sha256:abc"}]"#))

    try await withClient(server) { try await $0.removeImage(.imageID("sha256:abc")) }

    let request = try #require(server.requests.first)
    #expect(request.method == "DELETE")
    #expect(request.path == "/v1.54/images/sha256%3Aabc")
    #expect(request.queryItems == ["force": "false", "noprune": "true"])
  }

  @Test func removingAnImageUsedByAContainerSurfacesTheConflictMessage() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    let message =
      "conflict: unable to delete a731f68fd7e3 (cannot be forced) - image is being used by running container 470c6b6fea50"
    server.script(errorReply(409, message))

    let error = try await withClient(server) { client in
      await failure { try await client.removeImage(.imageID("sha256:a731f68fd7e3")) }
    }

    #expect(error == .api(status: 409, message: message))
  }

  @Test func removingAMissingImageSurfacesTheNotFoundMessage() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(errorReply(404, "No such image: gone:latest"))

    let error = try await withClient(server) { client in
      await failure { try await client.removeImage(.tag(repository: "gone", tag: "latest")) }
    }

    #expect(error == .api(status: 404, message: "No such image: gone:latest"))
  }

  @Test func asksTheEngineWhichImagesAreDangling() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(jsonReply(try wireFixture("docker-images-list.json")))

    let ids = try await withClient(server) { try await $0.danglingImageIDs() }

    #expect(server.requests.first?.queryItems == ["filters": #"{"dangling":["true"]}"#])
    #expect(ids.count == 1)
  }

  // MARK: Disk usage

  @Test func diskUsageReadsEachKindAndTreatsAnOmittedFigureAsZero() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(
      jsonReply(
        """
        {"ImageUsage":{"ActiveCount":12,"TotalCount":12,"TotalSize":8080164405},
         "ContainerUsage":{"Reclaimable":35876864,"TotalCount":13,"TotalSize":1416933376},
         "VolumeUsage":{"TotalSize":631368557},
         "BuildCacheUsage":{"Reclaimable":2026742738,"TotalSize":2647907717},"LayersSize":1}
        """))

    let usage = try await withClient(server) { try await $0.diskUsage() }

    #expect(server.requests.first?.path == "/v1.54/system/df")
    #expect(usage.images == .init(totalBytes: 8_080_164_405, reclaimableBytes: 0))
    #expect(usage.containers == .init(totalBytes: 1_416_933_376, reclaimableBytes: 35_876_864))
    #expect(usage.volumes == .init(totalBytes: 631_368_557, reclaimableBytes: 0))
    #expect(usage.buildCache == .init(totalBytes: 2_647_907_717, reclaimableBytes: 2_026_742_738))
  }

  @Test func imageDiskUsageAsksOnlyForImages() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(jsonReply(#"{"ImageUsage":{"TotalSize":8080164405},"LayersSize":1}"#))

    let usage = try await withClient(server) { try await $0.imageDiskUsage() }

    #expect(server.requests.first?.path == "/v1.54/system/df")
    #expect(server.requests.first?.queryItems == ["type": "image"])
    #expect(usage == .init(totalBytes: 8_080_164_405, reclaimableBytes: 0))
  }

  @Test func pruningTheBuildCacheReturnsTheReclaimedBytes() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(jsonReply(#"{"CachesDeleted":["a"],"SpaceReclaimed":4096}"#))

    let bytes = try await withClient(server) { try await $0.pruneBuildCache() }

    let request = try #require(server.requests.first)
    #expect(request.method == "POST")
    #expect(request.path == "/v1.54/build/prune")
    #expect(request.queryItems == ["all": "true"])
    #expect(bytes == 4096)
  }

  @Test func diskUsageAndBuildCachePruneOutlastTheOrdinaryDeadlines() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(
      .reply(
        ScriptedReply(
          body: Array(#"{"SpaceReclaimed":4096}"#.utf8), delay: .milliseconds(400))))
    let client = DockerEngineClient(
      socketPath: server.socketPath,
      timeouts: DockerHTTPTransport.Timeouts(
        read: .milliseconds(100), mutate: .milliseconds(100), logHead: .milliseconds(100),
        measure: .seconds(5), prune: .seconds(5)))

    #expect(await failure { try await client.diskUsage() } == nil)
    #expect(await failure { try await client.imageDiskUsage() } == nil)
    #expect(await failure { try await client.pruneBuildCache() } == nil)
    await client.shutdown()
  }

  @Test func aRefusedBuildCachePruneIsAnError() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(errorReply(500, "prune failed"))
    let error = try await withClient(server) { client in
      await failure { try await client.pruneBuildCache() }
    }
    #expect(error == .api(status: 500, message: "prune failed"))
  }

  // MARK: Volumes

  @Test func listsAllVolumesWithoutAFilter() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(
      method: "GET", path: "/v1.54/volumes", jsonReply(try wireFixture("docker-volumes-list.json")))

    let volumes = try await withClient(server) { try await $0.listVolumes(danglingOnly: false) }

    let request = try #require(server.requests.first)
    #expect(request.method == "GET")
    #expect(request.path == "/v1.54/volumes")
    #expect(request.query == nil)
    #expect(volumes.count == 5)
    #expect(volumes.first?.name == "cgprobe-vol-unref")
    #expect(volumes.filter(\.isAnonymous).count == 1)
  }

  @Test func listsDanglingVolumesWithAJSONFilterQuery() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(
      method: "GET", path: "/v1.54/volumes",
      jsonReply(try wireFixture("docker-volumes-list-dangling.json")))

    let volumes = try await withClient(server) { try await $0.listVolumes(danglingOnly: true) }

    let request = try #require(server.requests.first)
    #expect(request.path == "/v1.54/volumes")
    #expect(request.queryItems == ["filters": #"{"dangling":["true"]}"#])
    #expect(request.query?.contains("%7B%22dangling%22%3A%5B%22true%22%5D%7D") == true)
    #expect(!volumes.isEmpty)
  }

  @Test func aVolumeListWithNullVolumesIsEmpty() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(jsonReply(#"{"Volumes":null,"Warnings":null}"#))

    let volumes = try await withClient(server) { try await $0.listVolumes(danglingOnly: false) }

    #expect(volumes.isEmpty)
  }

  @Test func readsVolumeSizesFromSystemDf() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(
      jsonReply(
        """
        {"VolumeUsage":{"Items":[
          {"Name":"a","UsageData":{"RefCount":0,"Size":4096}},
          {"Name":"b","UsageData":{"RefCount":1,"Size":-1}},
          {"Name":"c"}
        ]}}
        """))

    let sizes = try await withClient(server) { try await $0.volumeSizes(quickly: false) }

    let request = try #require(server.requests.first)
    #expect(request.method == "GET")
    #expect(request.path == "/v1.54/system/df")
    #expect(request.queryItems == ["type": "volume", "verbose": "true"])
    #expect(sizes == ["a": .bytes(4096), "b": .unknown, "c": .unknown])
  }

  @Test func volumeSizesFromTheRealFixtureCoverEveryVolume() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(jsonReply(try wireFixture("docker-system-df-volume-verbose.json")))

    let sizes = try await withClient(server) { try await $0.volumeSizes(quickly: false) }

    #expect(sizes.count == 5)
    #expect(sizes["cgprobe-vol-unref"] == .bytes(0))
  }

  @Test func onlyAQuickSizeRequestGivesUpAtTheReadDeadline() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(
      .reply(
        ScriptedReply(
          status: 200, headers: ["Content-Type": "application/json"],
          body: Array(#"{"VolumeUsage":{"Items":[]}}"#.utf8), delay: .milliseconds(700))))
    let timeouts = DockerHTTPTransport.Timeouts(
      read: .milliseconds(200), mutate: .milliseconds(200), logHead: .milliseconds(200),
      measure: .seconds(5))

    let (quick, patient) = try await withClient(server, timeouts: timeouts) { client in
      let quick = await failure { try await client.volumeSizes(quickly: true) }
      return (quick, try await client.volumeSizes(quickly: false))
    }

    #expect(quick == .timedOut)
    #expect(patient.isEmpty)
  }

  @Test func undecodableSystemDfBodyIsAnUnexpectedResponse() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(jsonReply("[]"))

    let error = try await withClient(server) { client in
      await failure { try await client.volumeSizes(quickly: false) }
    }

    guard case .unexpectedResponse = error else {
      Issue.record("expected unexpectedResponse, got \(String(describing: error))")
      return
    }
  }

  @Test func removesAVolumeWithoutForceAsOnePercentEncodedSegment() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(.reply(ScriptedReply(status: 204)))

    try await withClient(server) { try await $0.removeVolume(name: "my/vol") }

    let request = try #require(server.requests.first)
    #expect(request.method == "DELETE")
    #expect(request.path == "/v1.54/volumes/my%2Fvol")
    #expect(request.queryItems == ["force": "false"])
  }

  @Test func removingAVolumeInUseSurfacesTheConflictMessage() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    let message =
      "remove cgprobe-vol-ref-running: volume is in use - [470c6b6fea506f60cff9b49bac40df5976f883b2f20f869a996d27fe28a69c74]"
    server.script(errorReply(409, message))

    let error = try await withClient(server) { client in
      await failure { try await client.removeVolume(name: "cgprobe-vol-ref-running") }
    }

    #expect(error == .api(status: 409, message: message))
  }

  @Test func removingAMissingVolumeSurfacesTheNotFoundMessage() async throws {
    let server = try TestUnixHTTPServer.start()
    defer { server.stop() }
    server.script(errorReply(404, "get gone: no such volume"))

    let error = try await withClient(server) { client in
      await failure { try await client.removeVolume(name: "gone") }
    }

    #expect(error == .api(status: 404, message: "get gone: no such volume"))
  }
}
