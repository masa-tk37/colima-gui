import ColimaCore
import SwiftUI

/// The form keeps text, so a value set elsewhere (a fraction of a GiB, more than this Mac has) shows as it is until
/// the slider is moved; moving it writes whole numbers.
struct ResourceSlider<ValueLabel: View, Notes: View>: View {
  let title: LocalizedStringResource
  @Binding var text: String
  let range: ClosedRange<Int>
  var step: Int = 1
  /// When false the track never leaves `range`, so a form whose validator rejects values outside it cannot offer
  /// one.
  var extendsToValue = true
  let maximumLabel: Text
  @ViewBuilder let valueLabel: (Double) -> ValueLabel
  @ViewBuilder let notes: () -> Notes

  var body: some View {
    let value = Double(text.trimmingCharacters(in: .whitespaces))
    let lower = Double(range.lowerBound)
    let upper =
      extendsToValue
      ? max(Double(range.upperBound), value ?? 0, lower + 1) : Double(range.upperBound)
    VStack(alignment: .leading, spacing: 6) {
      LabeledContent(title) {
        Group {
          if let value { valueLabel(value) } else { Text(verbatim: "—") }
        }
        .monospacedDigit()
        .foregroundStyle(.secondary)
      }
      if upper > lower {
        slider(value: value, lower: lower, upper: upper)
      }
      notes()
    }
  }

  private func slider(value: Double?, lower: Double, upper: Double) -> some View {
    // A slider's stops start at its lower end, so the track starts at a multiple of the step to keep them round.
    let stepValue = Double(step)
    let trackLower = (lower / stepValue).rounded(.down) * stepValue
    let trackUpper = (upper / stepValue).rounded(.up) * stepValue
    let binding = Binding(
      get: { min(max(value ?? lower, lower), upper) },
      set: { text = String(Int(min(max($0, lower), upper).rounded())) })
    return Slider(value: binding, in: trackLower...trackUpper, step: stepValue) {
      Text(title)
    } minimumValueLabel: {
      Text(verbatim: "\(range.lowerBound)")
    } maximumValueLabel: {
      maximumLabel
    }
    .labelsHidden()
    .font(.caption)
    .foregroundStyle(.secondary)
  }
}

/// The floor can exceed the volume's capacity (a sparse disk image), so the range never inverts.
func diskSliderRange(floorGiB: Int?, host: HostResources) -> ClosedRange<Int> {
  let floor = floorGiB ?? 1
  return floor...max(floor, host.diskGiB)
}

/// Keeps a wide range from becoming a solid row of tick marks.
func sliderStep(spanning range: ClosedRange<Int>) -> Int {
  let span = range.upperBound - range.lowerBound
  return [1, 2, 5, 10, 20, 50, 100].first { span / $0 <= 24 } ?? 100
}
