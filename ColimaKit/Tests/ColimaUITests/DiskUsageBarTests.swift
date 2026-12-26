import CoreGraphics
import Testing

@testable import ColimaUI

@MainActor
@Suite struct DiskUsageBarTests {
  @Test func segmentsAndGapsFillTheBar() {
    let widths = DiskUsageBar.segmentWidths([8_000, 1_400, 600, 2_600], in: 900)
    let filled: CGFloat = widths.reduce(3 * DiskUsageBar.gap, +)
    #expect(abs(filled - 900) < 0.001)
    #expect(widths[0] > widths[3] && widths[3] > widths[1] && widths[1] > widths[2])
  }

  @Test func aTinyPartStaysVisible() {
    let widths = DiskUsageBar.segmentWidths([1, 1_000_000_000], in: 300)
    #expect(widths[0] >= DiskUsageBar.minimumWidth)
  }

  @Test func noDataAndNoSpaceDrawNothingInvalid() {
    #expect(DiskUsageBar.segmentWidths([], in: 300).isEmpty)
    #expect(DiskUsageBar.segmentWidths([5, 5], in: 0).allSatisfy { $0 >= 0 })
  }
}
