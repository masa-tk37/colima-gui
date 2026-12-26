import AppKit
import ColimaCore
import SwiftUI

struct DiskUsageBreakdown: View {
  let usage: DiskUsage
  let store: DiskUsageStore

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        Text("Total", bundle: #bundle).font(.headline)
        Spacer()
        Text(usage.totalBytes, format: .byteCount(style: .file))
          .font(.title3.monospacedDigit())
      }
      .accessibilityElement(children: .combine)
      DiskUsageBar(usage: usage)
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .top, spacing: 16) { figures }
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 14
        ) { figures }
      }
    }
  }

  private var figures: some View {
    ForEach(DiskUsage.Kind.allCases, id: \.self) { kind in
      HStack(spacing: 0) {
        DiskUsageFigure(kind: kind, category: usage[kind])
        if kind == .buildCache {
          Spacer(minLength: 8)
          deleteBuildCacheButton
        }
      }
      .frame(minWidth: 170, maxWidth: .infinity, alignment: .leading)
    }
  }

  private var deleteBuildCacheButton: some View {
    Button(LocalizedStringResource("Delete…", bundle: #bundle)) {
      store.requestBuildCachePrune()
    }
    .controlSize(.small)
    .disabled(store.isPruningBuildCache || usage.buildCache.totalBytes == 0)
    .help(LocalizedStringResource("Delete the build cache not in use", bundle: #bundle))
  }
}

private struct DiskUsageFigure: View {
  let kind: DiskUsage.Kind
  let category: DiskUsage.Category

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 6) {
        Circle().fill(kind.color).frame(width: 8, height: 8)
        Text(kind.title).foregroundStyle(.secondary)
      }
      .font(.caption)
      Text(category.totalBytes, format: .byteCount(style: .file))
        .font(.title3.weight(.medium).monospacedDigit())
      Text(
        "\(category.reclaimableBytes, format: .byteCount(style: .file)) reclaimable",
        bundle: #bundle
      )
      .font(.caption.monospacedDigit())
      .foregroundStyle(.secondary)
    }
    .lineLimit(1)
    .accessibilityElement(children: .combine)
  }
}

struct DiskUsageBar: View {
  static let gap: CGFloat = 2
  static let minimumWidth: CGFloat = 4

  let usage: DiskUsage

  var body: some View {
    GeometryReader { proxy in
      let kinds = DiskUsage.Kind.allCases.filter { usage[$0].totalBytes > 0 }
      let widths = Self.segmentWidths(
        kinds.map { usage[$0].totalBytes }, in: proxy.size.width)
      HStack(spacing: Self.gap) {
        ForEach(Array(zip(kinds, widths)), id: \.0) { kind, width in
          Rectangle()
            .fill(kind.color)
            .frame(width: width)
            .help(Text(kind.title))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(height: 12)
    .background(emptyTrack)
    .clipShape(.capsule)
    // The figures below the bar carry the same values as text.
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private var emptyTrack: some View {
    if usage.totalBytes == 0 { Rectangle().fill(.fill.tertiary) }
  }

  static func segmentWidths(
    _ bytes: [Int64], in width: CGFloat
  ) -> [CGFloat] {
    let total = bytes.reduce(0, +)
    guard total > 0 else { return bytes.map { _ in 0 } }
    let count = CGFloat(bytes.count)
    let shared = max(0, width - gap * (count - 1) - minimumWidth * count)
    return bytes.map { minimumWidth + shared * CGFloat($0) / CGFloat(total) }
  }
}

extension DiskUsage.Kind {
  fileprivate var title: LocalizedStringResource {
    switch self {
    case .images: LocalizedStringResource("Images", bundle: #bundle)
    case .containers: LocalizedStringResource("Containers", bundle: #bundle)
    case .volumes: LocalizedStringResource("Volumes", bundle: #bundle)
    case .buildCache: LocalizedStringResource("Build cache", bundle: #bundle)
    }
  }

  /// Neighbors in the bar stay distinguishable with color vision deficiency; the system colors were not chosen for
  /// that.
  fileprivate var color: Color {
    switch self {
    case .images: Self.color(light: 0x257DE0, dark: 0x338CED)
    case .containers: Self.color(light: 0xF47230, dark: 0xE76624)
    case .volumes: Self.color(light: 0x00B894, dark: 0x00A888)
    case .buildCache: Self.color(light: 0xF2A600, dark: 0xD28E05)
    }
  }

  private static func color(light: Int, dark: Int) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let hex = isDark ? dark : light
        return NSColor(
          srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
          blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
      })
  }
}
