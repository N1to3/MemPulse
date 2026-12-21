import SwiftUI

public struct MemoryRingGaugeView: View {
    let snapshot: MemorySnapshot
    let isCleaning: Bool
    let cleanStage: MemoryCleanStage
    let cleanProgress: Double
    let displayMetric: GaugeDisplayMetric
    let language: AppLanguage
    let size: CGFloat
    let onToggleMetric: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var isHovering = false

    public init(
        snapshot: MemorySnapshot,
        isCleaning: Bool,
        cleanStage: MemoryCleanStage = .evictingCache,
        cleanProgress: Double,
        displayMetric: GaugeDisplayMetric,
        language: AppLanguage,
        size: CGFloat = 124,
        onToggleMetric: @escaping () -> Void
    ) {
        self.snapshot = snapshot
        self.isCleaning = isCleaning
        self.cleanStage = cleanStage
        self.cleanProgress = cleanProgress
        self.displayMetric = displayMetric
        self.language = language
        self.size = size
        self.onToggleMetric = onToggleMetric
    }

    private var strings: L10n { L10n(language) }

    private var glowTint: Color {
        if isCleaning {
            return ThemePalette.accentStart
        }
        return snapshot.pressureLevel == .normal ? ThemePalette.appMemory : ThemePalette.pressureColor(snapshot.pressureLevel)
    }

    public var body: some View {
        let lineWidth = max(9.5, size * 0.104)
        let appEnd = min(1.0, snapshot.appRatio)
        let wiredEnd = min(1.0, appEnd + snapshot.wiredRatio)
        let compressedEnd = min(1.0, wiredEnd + snapshot.compressedRatio)
        let cachedEnd = min(1.0, compressedEnd + snapshot.cachedRatio)

        ZStack {
            // Subtle ambient core glow
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            glowTint.opacity(colorScheme == .dark ? 0.17 : 0.10),
                            glowTint.opacity(0.0)
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: size * 0.46
                    )
                )

            // Inner subtle precision ring
            Circle()
                .stroke(
                    colorScheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.035),
                    lineWidth: 0.8
                )
                .padding(lineWidth * 0.92)

            // Track circle
            Circle()
                .stroke(
                    colorScheme == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.07),
                    lineWidth: lineWidth
                )

            if isCleaning {
                // Luminous animated sweep while cleaning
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
                    .shadow(color: ThemePalette.cachedFiles.opacity(0.35), radius: 5)
                    .animation(.easeInOut(duration: 0.2), value: cleanProgress)
            } else {
                // Cached files (translucent teal tail)
                if cachedEnd > compressedEnd {
                    Circle()
                        .trim(from: compressedEnd, to: cachedEnd)
                        .stroke(
                            ThemePalette.cachedFiles.opacity(0.48),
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

                // App memory (primary segment with subtle glow)
                if appEnd > 0.005 {
                    Circle()
                        .trim(from: 0, to: appEnd)
                        .stroke(
                            LinearGradient(
                                colors: [ThemePalette.accentStart, ThemePalette.appMemory],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: ThemePalette.appMemory.opacity(colorScheme == .dark ? 0.28 : 0.14), radius: 4)
                }
            }

            // Center metric readout + interactive pagination dots
            VStack(spacing: 2) {
                if isCleaning {
                    Text("\(Int((cleanProgress * 100).rounded()))%")
                        .font(.system(size: size * 0.20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ThemePalette.appMemory)
                    Text(strings.refreshing)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    switch displayMetric {
                    case .available:
                        Text(ByteFormatter.format(snapshot.availableBytes, decimals: 2))
                            .font(.system(size: size * 0.172, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.74)
                            .lineLimit(1)
                        Text(strings.availableLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    case .usedPercent:
                        Text("\(snapshot.usedPercentage)%")
                            .font(.system(size: size * 0.215, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(strings.usedLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    case .pressurePercent:
                        Text("\(snapshot.pressurePercent)%")
                            .font(.system(size: size * 0.215, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ThemePalette.pressureColor(snapshot.pressureLevel))
                        Text(strings.pressureLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    // 3-dot metric switch indicator
                    HStack(spacing: 3.5) {
                        ForEach(GaugeDisplayMetric.allCases, id: \.rawValue) { metric in
                            Circle()
                                .fill(metric == displayMetric ? ThemePalette.appMemory : Color.primary.opacity(isHovering ? 0.28 : 0.15))
                                .frame(width: metric == displayMetric ? 4.5 : 3.5, height: metric == displayMetric ? 4.5 : 3.5)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 12)
        }
        .frame(width: size, height: size)
        .scaleEffect(isHovering && !isCleaning ? 1.015 : 1.0)
        .contentShape(Circle())
        .help(strings.tapToSwitchMetricHint)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                onToggleMetric()
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: snapshot.usedBytes)
        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: snapshot.cachedFilesBytes)
    }
}
