import SwiftUI

public struct MemoryBreakdownView: View {
    let snapshot: MemorySnapshot
    let language: AppLanguage
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    public init(snapshot: MemorySnapshot, language: AppLanguage, compact: Bool = false) {
        self.snapshot = snapshot
        self.language = language
        self.compact = compact
    }

    private var strings: L10n { L10n(language) }

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            // Proportional stacked horizontal bar
            GeometryReader { geo in
                let totalW = geo.size.width
                let appW = totalW * CGFloat(snapshot.appRatio)
                let wiredW = totalW * CGFloat(snapshot.wiredRatio)
                let compW = totalW * CGFloat(snapshot.compressedRatio)
                let cacheW = min(max(0, totalW - appW - wiredW - compW), totalW * CGFloat(snapshot.cachedRatio))

                HStack(spacing: 1.5) {
                    if appW > 1 {
                        Rectangle().fill(ThemePalette.appMemory).frame(width: appW)
                    }
                    if wiredW > 1 {
                        Rectangle().fill(ThemePalette.wiredMemory).frame(width: wiredW)
                    }
                    if compW > 1 {
                        Rectangle().fill(ThemePalette.compressedMemory).frame(width: compW)
                    }
                    if cacheW > 1 {
                        Rectangle().fill(ThemePalette.cachedFiles.opacity(0.65)).frame(width: cacheW)
                    }
                    Spacer(minLength: 0)
                }
                .background(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07))
                .clipShape(Capsule())
            }
            .frame(height: compact ? 7 : 8)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: snapshot.usedBytes)

            if compact {
                // Compact legend row
                HStack(spacing: 0) {
                    compactDot(color: ThemePalette.appMemory, label: strings.appMemory, value: ByteFormatter.format(snapshot.appBytes, decimals: 1))
                    Spacer(minLength: 4)
                    compactDot(color: ThemePalette.wiredMemory, label: strings.wiredMemory, value: ByteFormatter.format(snapshot.wiredBytes, decimals: 1))
                    Spacer(minLength: 4)
                    compactDot(color: ThemePalette.compressedMemory, label: strings.compressedMemory, value: ByteFormatter.format(snapshot.compressedBytes, decimals: 1))
                }
            } else {
                // Detailed 5-metric breakdown grid (3 + 2 clean balanced cards)
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        BreakdownMetricTile(
                            color: ThemePalette.appMemory,
                            title: strings.appMemory,
                            value: ByteFormatter.format(snapshot.appBytes, decimals: 2),
                            badge: percentString(snapshot.appRatio)
                        )
                        BreakdownMetricTile(
                            color: ThemePalette.wiredMemory,
                            title: strings.wiredMemory,
                            value: ByteFormatter.format(snapshot.wiredBytes, decimals: 2),
                            badge: percentString(snapshot.wiredRatio)
                        )
                        BreakdownMetricTile(
                            color: ThemePalette.compressedMemory,
                            title: strings.compressedMemory,
                            value: ByteFormatter.format(snapshot.compressedBytes, decimals: 2),
                            badge: snapshot.compressionRatio.map { String(format: "%.1fx", $0) } ?? percentString(snapshot.compressedRatio)
                        )
                    }

                    HStack(spacing: 6) {
                        BreakdownMetricTile(
                            color: ThemePalette.cachedFiles,
                            title: strings.cachedFiles,
                            value: ByteFormatter.format(snapshot.cachedFilesBytes, decimals: 2),
                            badge: percentString(snapshot.cachedRatio)
                        )
                        BreakdownMetricTile(
                            color: ThemePalette.swapMemory,
                            title: strings.swapUsed,
                            value: snapshot.swap.usedBytes > 0
                                ? ByteFormatter.format(snapshot.swap.usedBytes, decimals: 2)
                                : "0 MB",
                            badge: snapshot.swap.totalBytes > 0
                                ? "/ " + ByteFormatter.format(snapshot.swap.totalBytes, decimals: 1)
                                : (snapshot.swap.isEncrypted ? strings.encryptedTag : nil)
                        )
                    }
                }
            }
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
    let color: Color
    let title: String
    let value: String
    let badge: String?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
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

            Text(value)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.028))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.055), lineWidth: 0.7)
                }
        }
    }
}
