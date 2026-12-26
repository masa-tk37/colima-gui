import ColimaCore
import SwiftUI

/// The ranges are exactly what `MachineSpecValidator` accepts, so no slider position is rejected on submit.
struct MachineResourceSliders: View {
  @Binding var cpus: String
  @Binding var memoryGiB: String
  @Binding var diskGiB: String
  let host: HostResources
  /// The current disk in whole GiB, rounded up; Lima can grow a disk but never shrink it.
  var diskFloorGiB: Int?
  let errors: (MachineField) -> [String]

  var body: some View {
    ResourceSlider(
      title: LocalizedStringResource("CPU", bundle: #bundle), text: $cpus, range: 1...host.cpus,
      extendsToValue: false, maximumLabel: Text(verbatim: "\(host.cpus)")
    ) { cores in
      Text("\(Int(cores)) cores", bundle: #bundle)
    } notes: {
      MachineFieldErrors(errors: errors(.cpu))
    }
    ResourceSlider(
      title: LocalizedStringResource("Memory", bundle: #bundle), text: $memoryGiB,
      range: 1...host.memoryGiB,
      extendsToValue: false, maximumLabel: Text(verbatim: "\(host.memoryGiB) GiB")
    ) { gib in
      Text(verbatim: "\(gib.formatted(.number.precision(.fractionLength(0...3)))) GiB")
    } notes: {
      MachineFieldErrors(errors: errors(.memory))
    }
    ResourceSlider(
      title: LocalizedStringResource("Disk", bundle: #bundle), text: $diskGiB, range: diskRange,
      step: Self.diskStep(spanning: diskRange), extendsToValue: false,
      maximumLabel: Text(verbatim: "\(diskRange.upperBound) GiB")
    ) { gib in
      Text(verbatim: "\(Int(gib)) GiB")
    } notes: {
      if let diskFloorGiB {
        Text("The disk can't go below its current \(diskFloorGiB) GiB.", bundle: #bundle)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      MachineFieldErrors(errors: errors(.disk))
    }
  }

  /// Never coarser than 10 GiB, so the 10 GiB default and its multiples stay reachable on a large volume.
  nonisolated static func diskStep(spanning range: ClosedRange<Int>) -> Int {
    min(sliderStep(spanning: range), 10)
  }

  private var diskRange: ClosedRange<Int> { diskSliderRange(floorGiB: diskFloorGiB, host: host) }
}

struct MachineFieldErrors: View {
  let errors: [String]

  var body: some View {
    ForEach(errors, id: \.self) { message in
      Text(verbatim: message)
        .font(.caption)
        .foregroundStyle(.red)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
