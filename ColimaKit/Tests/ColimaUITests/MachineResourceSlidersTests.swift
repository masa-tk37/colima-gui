import Testing

@testable import ColimaCore
@testable import ColimaUI

@Suite struct MachineResourceSlidersTests {
  private let host = HostResources(cpus: 8, memoryGiB: 16, diskGiB: 100)

  private func editAccepts(disk: Int, currentGiB: Int) -> Bool {
    let input = MachineEditInput(cpus: "2", memoryGiB: "4", diskGiB: String(disk), mounts: [])
    let result = MachineSpecValidator.validateEdit(
      input, currentDiskBytes: Int64(currentGiB) << 30, host: host, directoryExists: { _ in true })
    if case .success = result { return true }
    return false
  }

  @Test(arguments: [(30, 30...100), (100, 100...100), (120, 120...120)])
  func editDiskRangeIsExactlyWhatTheValidatorAccepts(currentGiB: Int, expected: ClosedRange<Int>) {
    let range = diskSliderRange(floorGiB: currentGiB, host: host)

    #expect(range == expected)
    #expect(editAccepts(disk: range.lowerBound, currentGiB: currentGiB))
    #expect(editAccepts(disk: range.upperBound, currentGiB: currentGiB))
    #expect(!editAccepts(disk: range.lowerBound - 1, currentGiB: currentGiB))
    #expect(!editAccepts(disk: range.upperBound + 1, currentGiB: currentGiB))
  }

  @Test(arguments: [(1...100, 5), (1...228, 10), (1...460, 10), (1...2000, 10)])
  func theDiskStepNeverSkipsTheTenGiBDefault(range: ClosedRange<Int>, expected: Int) {
    let step = MachineResourceSliders.diskStep(spanning: range)

    #expect(step == expected)
    #expect(10 % step == 0)
  }

  @Test func createDiskRangeRunsFromOneToTheHostVolume() {
    #expect(diskSliderRange(floorGiB: nil, host: host) == 1...100)
  }

  @Test func theEditFloorIsTheCurrentDiskRoundedUp() {
    let instance = MachineInstance(
      name: PreviewMachineData.stopped, runState: .stopped, cpus: 2, memoryBytes: 4 << 30,
      diskBytes: (100 << 30) + 1, mounts: [], templateID: "ubuntu")

    #expect(MachineEditFormPresentation(instance: instance).diskFloorGiB == 101)
  }
}
