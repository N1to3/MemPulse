import SwiftUI

public struct MemoryBreakdownView: View {
    let snapshot: MemorySnapshot
    let language: AppLanguage
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var hoveredCategory: String?

    public init(snapshot: MemorySnapshot, language: AppLanguage, compact: Bool = false) {
        self.snapshot = snapshot
        self.language = language
        self.compact = compact
    }

    private var strings: L10n { L10n(language) }

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 8) {
            // Proportional stacked horizontal bar with hover highlight linkage
            GeometryReader { geo in
                let totalW = geo.size.width
                let appW = totalW * CGFloat(snapshot.appRatio)
                let wiredW = totalW * CGFloat(snapshot.wiredRatio)
                let compW = totalW * CGFloat(snapshot.compressedRatio)
                let cacheW = min(max(0, totalW - appW - wiredW - compW), totalW * CGFloat(snapshot.cachedRatio))

                HStack(spacing: 1.5) {
                    if appW > 1 {
                        Rectangle()
                            .fill(ThemePalette.appMemory.opacity(segmentOpacity(for: "app")))
                            .frame(width: appW)
                    }
                    if wiredW > 1 {
                        Rectangle()
                            .fill(ThemePalette.wiredMemory.opacity(segmentOpacity(for: "wired")))
                            .frame(width: wiredW)
                    }
                    if compW > 1 {
                        Rectangle()
                            .fill(ThemePalette.compressedMemory.opacity(segmentOpacity(for: "compressed")))
                            .frame(width: compW)
                    }
                    if cacheW > 1 {
                        Rectangle()
                            .fill(ThemePalette.cachedFiles.opacity(segmentOpacity(for: "cached", base: 0.68)))
                            .frame(width: cacheW)
                    }
                    Spacer(minLength: 0)
                }
                .background(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07))
                .clipShape(Capsule())
            }
            .frame(height: compact ? 7 : 8)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: snapshot.usedBytes)
            .animation(.easeOut(duration: 0.14), value: hoveredCategory)

            if compact {
                // Compact legend row (4 key segments)
                HStack(spacing: 0) {
                    compactDot(color: ThemePalette.appMemory, label: strings.appMemory, value: ByteFormatter.format(snapshot.appBytes, decimals: 1))
                    Spacer(minLength: 4)
                    compactDot(color: ThemePalette.wiredMemory, label: strings.wiredMemory, value: ByteFormatter.format(snapshot.wiredBytes, decimals: 1))
                    Spacer(minLength: 4)
                    compactDot(color: ThemePalette.compressedMemory, label: strings.compressedMemory, value: ByteFormatter.format(snapshot.compressedBytes, decimals: 1))
                }
            } else {
                // Detailed 5-metric breakdown grid (3 + 2 balanced tiles)
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        BreakdownMetricTile(
                            id: "app",
                            color: ThemePalette.appMemory,
                            title: strings.appMemory,
                            value: ByteFormatter.format(snapshot.appBytes, decimals: 2),
                            badge: percentString(snapshot.appRatio),
                            isHovered: hoveredCategory == "app",
                            onHoverChange: { updateHover("app", $0) }
                        )
                        BreakdownMetricTile(
                            id: "wired",
                            color: ThemePalette.wiredMemory,
                            title: strings.wiredMemory,
                            value: ByteFormatter.format(snapshot.wiredBytes, decimals: 2),
                            badge: percentString(snapshot.wiredRatio),
                            isHovered: hoveredCategory == "wired",
                            onHoverChange: { updateHover("wired", $0) }
                        )
                        BreakdownMetricTile(
                            id: "compressed",
                            color: ThemePalette.compressedMemory,
                            title: strings.compressedMemory,
                            value: ByteFormatter.format(snapshot.compressedBytes, decimals: 2),
                            badge: snapshot.compressionRatio.map { String(format: "%.1fx", $0) } ?? percentString(snapshot.compressedRatio),
                            isHovered: hoveredCategory == "compressed",
                            onHoverChange: { updateHover("compressed", $0) }
                        )
                    }

                    HStack(spacing: 6) {
                        BreakdownMetricTile(
                            id: "cached",
                            color: ThemePalette.cachedFiles,
                            title: strings.cachedFiles,
                            value: ByteFormatter.format(snapshot.cachedFilesBytes, decimals: 2),
                            badge: percentString(snapshot.cachedRatio),
                            isHovered: hoveredCategory == "cached",
                            onHoverChange: { updateHover("cached", $0) }
                        )
                        BreakdownMetricTile(
                            id: "swap",
                            color: ThemePalette.swapMemory,
                            title: strings.swapUsed,
                            value: snapshot.swap.usedBytes > 0
                                ? ByteFormatter.format(snapshot.swap.usedBytes, decimals: 2)
                                : "0 MB",
                            badge: snapshot.swap.totalBytes > 0
                                ? "/ " + ByteFormatter.format(snapshot.swap.totalBytes, decimals: 1)
                                : (snapshot.swap.isEncrypted ? strings.encryptedTag : nil),
                            progressRatio: snapshot.swap.usedBytes > 0 ? snapshot.swap.usedRatio : nil,
                            isHovered: hoveredCategory == "swap",
                            onHoverChange: { updateHover("swap", $0) }
                        )
                    }
                }

                // Fixed-height single-line diagnostic caption (zero vertical layout shift on hover!)
                HStack(spacing: 5) {
                    Image(systemName: captionIcon)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(captionTint)
                    Text(activeCaptionText)
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                    Spacer(minLength: 0)
                }
                .frame(height: 13)
                .padding(.horizontal, 2)
            }
        }
    }

    private func updateHover(_ id: String, _ inside: Bool) {
        if inside {
            hoveredCategory = id
        } else if hoveredCategory == id {
            hoveredCategory = nil
        }
    }

    private func segmentOpacity(for id: String, base: Double = 1.0) -> Double {
        guard let hovered = hoveredCategory else { return base }
        return hovered == id ? 1.0 : base * 0.32
    }

    private var activeCaptionCategory: String {
        if let hovered = hoveredCategory { return hovered }
        if snapshot.compressedSavedBytes > 128 * 1024 * 1024 { return "compressed" }
        if snapshot.swap.usedBytes > 0 { return "swap" }
        return "cached"
    }

    private var activeCaptionText: String {
        strings.breakdownCaption(for: activeCaptionCategory, snapshot: snapshot)
    }

    private var captionIcon: String {
        switch activeCaptionCategory {
        case "app": return "app.badge.fill"
        case "wired": return "lock.shield.fill"
        case "compressed": return "arrow.down.right.and.arrow.up.left"
        case "swap": return "internaldrive.fill"
        default: return "bolt.horizontal.circle.fill"
        }
    }

    private var captionTint: Color {
        switch activeCaptionCategory {
        case "app": return ThemePalette.appMemory
        case "wired": return ThemePalette.wiredMemory
        case "compressed": return ThemePalette.compressedMemory
        case "swap": return ThemePalette.swapMemory
        default: return ThemePalette.cachedFiles
        }
    }

    private func compactDot(color: Color, label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(value)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .help("\(label): \(value)")
    }

    private func percentString(_ ratio: Double) -> String {
        "\(Int((ratio * 100).rounded()))%"
    }
}

private struct BreakdownMetricTile: View {
    let id: String
    let color: Color
    let title: String
    let value: String
    let badge: String?
    var progressRatio: Double? = nil
    let isHovered: Bool
    let onHoverChange: (Bool) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                    .shadow(color: isHovered ? color.opacity(0.6) : .clear, radius: 3)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isHovered ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Spacer(minLength: 2)
                if let badge {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                }
            }

            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(value)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                if let progressRatio, progressRatio > 0 {
                    Spacer(minLength: 2)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(color.opacity(0.18))
                            Capsule()
                                .fill(color)
                                .frame(width: max(3, geo.size.width * CGFloat(min(1.0, progressRatio))))
                        }
                    }
                    .frame(width: 28, height: 4)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    isHovered
                        ? color.opacity(colorScheme == .dark ? 0.14 : 0.08)
                        : (colorScheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.028))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(
                            isHovered
                                ? color.opacity(0.45)
                                : (colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.055)),
                            lineWidth: isHovered ? 0.95 : 0.7
                        )
                }
        }
        .onHover(perform: onHoverChange)
    }
}
