import SwiftUI

public struct MemoryRingGaugeView: View {
    let snapshot: MemorySnapshot
    let isCleaning: Bool
    let cleanProgress: Double
    let displayMetric: GaugeDisplayMetric
    let language: AppLanguage
    let size: CGFloat
    let onToggleMetric: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    public init(
        snapshot: MemorySnapshot,
        isCleaning: Bool,
        cleanProgress: Double,
        displayMetric: GaugeDisplayMetric,
        language: AppLanguage,
        size: CGFloat = 124,
        onToggleMetric: @escaping () -> Void
    ) {
        self.snapshot = snapshot
        self.isCleaning = isCleaning
        self.cleanProgress = cleanProgress
        self.displayMetric = displayMetric
        self.language = language
        self.size = size
        self.onToggleMetric = onToggleMetric
    }

    private var strings: L10n { L10n(language) }

    public var body: some View {
        let lineWidth = max(10, size * 0.105)
        let appEnd = min(1.0, snapshot.appRatio)
        let wiredEnd = min(1.0, appEnd + snapshot.wiredRatio)
        let compressedEnd = min(1.0, wiredEnd + snapshot.compressedRatio)
        let cachedEnd = min(1.0, compressedEnd + snapshot.cachedRatio)

        ZStack {
            // Track circle
            Circle()
                .stroke(
                    colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07),
                    lineWidth: lineWidth
                )

            if isCleaning {
                // Smooth luminous sweep while cleaning
                Circle()
                    .trim(from: 0, to: max(0.08, cleanProgress))
                    .stroke(
                        AngularGradient(
                            colors: [ThemePalette.accentStart, ThemePalette.cachedFiles, ThemePalette.accentEnd],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.22), value: cleanProgress)
            } else {
                // Cached files (subtle translucent teal tail)
                if cachedEnd > compressedEnd {
                    Circle()
                        .trim(from: compressedEnd, to: cachedEnd)
                        .stroke(
                            ThemePalette.cachedFiles.opacity(0.45),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt)
                        )
                        .rotationEffect(.degrees(-90))
                }

                // Compressed memory
                if compressedEnd > wiredEnd {
                    Circle()
                        .trim(from: wiredEnd, to: compressedEnd)
                        .stroke(
                            ThemePalette.compressedMemory,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt)
                        )
                        .rotationEffect(.degrees(-90))
                }

                // Wired memory
                if wiredEnd > appEnd {
                    Circle()
                        .trim(from: appEnd, to: wiredEnd)
                        .stroke(
                            ThemePalette.wiredMemory,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt)
                        )
                        .rotationEffect(.degrees(-90))
                }

                // App memory (primary segment with soft glow)
                if appEnd > 0.005 {
                    Circle()
                        .trim(from: 0, to: appEnd)
                        .stroke(
                            ThemePalette.appMemory,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }
            }

            // Center metric readout
            VStack(spacing: 2) {
                if isCleaning {
                    Text("\(Int((cleanProgress * 100).rounded()))%")
                        .font(.system(size: size * 0.21, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ThemePalette.appMemory)
                    Text(strings.refreshing)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if displayMetric == .available {
                    Text(ByteFormatter.format(snapshot.availableBytes, decimals: 2))
                        .font(.system(size: size * 0.175, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                    Text(strings.availableLabel)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(snapshot.usedPercentage)%")
                        .font(.system(size: size * 0.22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(strings.usedLabel)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .onTapGesture {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                onToggleMetric()
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: snapshot.usedBytes)
        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: snapshot.cachedFilesBytes)
    }
}
