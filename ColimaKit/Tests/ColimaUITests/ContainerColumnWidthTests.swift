import Testing

@testable import ColimaUI

@Suite struct ContainerColumnWidthTests {
  @Test func theBoundaryStopsBeforeEitherColumnGetsTooNarrow() {
    #expect(ContainerColumnWidth.clamped(100, total: 1000) == ContainerColumnWidth.minimum)
    #expect(
      ContainerColumnWidth.clamped(900, total: 1000)
        == 1000 - ContainerColumnWidth.detailMinimum)
    #expect(ContainerColumnWidth.clamped(500, total: 1000) == 500)
  }

  @Test func aWindowTooNarrowForBothKeepsTheList() {
    #expect(ContainerColumnWidth.clamped(500, total: 400) == ContainerColumnWidth.minimum)
  }
}
