import SwiftUI

/// Not an `HSplitView`: the detail sets the window's title, which has to reach the window from inside a plain stack.
struct ContainerColumns<Content: View, Detail: View>: View {
  @AppStorage("containers.listWidth") private var storedWidth = ContainerColumnWidth.ideal
  @State private var draggedWidth: Double?
  @ViewBuilder let list: Content
  @ViewBuilder let detail: Detail

  var body: some View {
    GeometryReader { proxy in
      let total = proxy.size.width
      let width = ContainerColumnWidth.clamped(draggedWidth ?? storedWidth, total: total)
      HStack(spacing: 0) {
        list
          .frame(width: width)
        Divider()
          .overlay { handle(width: width, total: total) }
          .zIndex(1)
        detail
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
  }

  private func handle(width: Double, total: Double) -> some View {
    Color.clear
      .frame(width: 9)
      .contentShape(.rect)
      .pointerStyle(.columnResize)
      .gesture(
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
          .onChanged { drag in
            let start = ContainerColumnWidth.clamped(storedWidth, total: total)
            draggedWidth = ContainerColumnWidth.clamped(
              start + drag.translation.width, total: total)
          }
          .onEnded { _ in
            if let draggedWidth { storedWidth = draggedWidth }
            draggedWidth = nil
          }
      )
      .accessibilityElement()
      .accessibilityLabel(LocalizedStringResource("Container list width", bundle: #bundle))
      .accessibilityValue(Text(width, format: .number.precision(.fractionLength(0))))
      .accessibilityAdjustableAction { direction in
        let step: Double = direction == .increment ? 20 : -20
        storedWidth = ContainerColumnWidth.clamped(width + step, total: total)
      }
  }
}

enum ContainerColumnWidth {
  static let ideal = 480.0
  static let minimum = 380.0
  static let detailMinimum = 360.0

  static func clamped(_ width: Double, total: Double) -> Double {
    min(max(width, minimum), max(minimum, total - detailMinimum))
  }
}
