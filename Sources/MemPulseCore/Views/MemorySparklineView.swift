import SwiftUI

public struct MemorySparklineView: View {
    let history: [MemoryHistoryPoint]
    let snapshot: MemorySnapshot
    let language: AppLanguage

    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var hoverIndex: Int?

    public init(history: [MemoryHistoryPoint], snapshot: MemorySnapshot, language: AppLanguage) {
        self.history = history
        self.snapshot = snapshot
        self.language = language
    }

    private var strings: L10n { L10n(language) }

    private var inspectedPoint: MemoryHistoryPoint? {
        guard let idx = hoverIndex, history.indices.contains(idx) else { return nil }
        return history[idx]
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(ThemePalette.pressureColor(snapshot.pressureLevel))
                        .frame(width: 7, height: 7)
                    Text(strings.pressureTitle(snapshot.pressureLevel))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(ThemePalette.pressureColor(snapshot.pressureLevel))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background {
                    Capsule()
                        .fill(ThemePalette.pressureColor(snapshot.pressureLevel).opacity(0.14))
                }

                Spacer()

                if let pt = inspectedPoint {
                    Text("\(strings.pressureLabel) \(Int((pt.pressureRatio * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(ThemePalette.appMemory)
                } else {
                    Text("\(strings.pressureLabel) \(snapshot.pressurePercent)%")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            // Key summary stats (switches smoothly to historical point when scrubbing!)
            HStack(spacing: 12) {
                if let pt = inspectedPoint {
                    let histUsedBytes = UInt64((pt.usedRatio * Double(snapshot.totalBytes)).rounded())
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(strings.usedLabel) (\(Int((pt.usedRatio * 100).rounded()))%)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(ThemePalette.appMemory)
                        Text(ByteFormatter.format(histUsedBytes, decimals: 2))
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }

                    Divider()
                        .frame(height: 22)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(strings.availableLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(ThemePalette.cachedFiles)
                        Text(ByteFormatter.format(pt.availableBytes, decimals: 2))
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(strings.usedLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(ByteFormatter.format(snapshot.usedBytes, decimals: 2))
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }

                    Divider()
                        .frame(height: 22)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(strings.freeLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(ByteFormatter.format(snapshot.freeBytes, decimals: 2))
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                }
            }

            // Live 60-point interactive gradient area sparkline
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(strings.liveTrendTitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if let pt = inspectedPoint {
                        let secs = max(0, Int(snapshot.timestamp.timeIntervalSince(pt.timestamp).rounded()))
                        Text(strings.secondsAgo(secs))
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ThemePalette.appMemory)
                    } else {
                        Text(strings.lastWindow)
                            .font(.system(size: 9.5, weight: .regular))
                            .foregroundStyle(.tertiary)
                    }
                }

                SparklineCanvas(
                    points: history.map(\.usedRatio),
                    pressurePoints: history.map(\.pressureRatio),
                    hoverIndex: $hoverIndex,
                    accentColor: ThemePalette.appMemory,
                    pressureColor: ThemePalette.pressureColor(snapshot.pressureLevel),
                    gridColor: colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.06)
                )
                .frame(height: 48)
            }
        }
    }
}

private struct SparklineCanvas: View {
    let points: [Double]
    let pressurePoints: [Double]
    @Binding var hoverIndex: Int?
    let accentColor: Color
    let pressureColor: Color
    let gridColor: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let displayPoints = points.count >= 2 ? points : [points.first ?? 0.5, points.first ?? 0.5]
            let displayPressure = pressurePoints.count >= 2 ? pressurePoints : [pressurePoints.first ?? 0.2, pressurePoints.first ?? 0.2]

            ZStack {
                // Subtle horizontal reference grid
                Path { path in
                    for factor in [0.25, 0.5, 0.75] {
                        let y = h * CGFloat(factor)
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: w, y: y))
                    }
                }
                .stroke(gridColor, style: StrokeStyle(lineWidth: 0.6, dash: [2, 3]))

                // Area fill under used memory line
                smoothPath(values: displayPoints, width: w, height: h, closed: true)
                    .fill(
                        LinearGradient(
                            colors: [accentColor.opacity(0.30), accentColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                // Pressure curve (subtle dashed line)
                smoothPath(values: displayPressure, width: w, height: h, closed: false)
                    .stroke(
                        pressureColor.opacity(0.55),
                        style: StrokeStyle(lineWidth: 1.1, lineCap: .round, dash: [3, 2.5])
                    )

                // Used memory primary stroke
                smoothPath(values: displayPoints, width: w, height: h, closed: false)
                    .stroke(
                        accentColor,
                        style: StrokeStyle(lineWidth: 1.85, lineCap: .round, lineJoin: .round)
                    )

                // Interactive hover crosshair or live tip dot
                if let idx = hoverIndex, points.count >= 2, points.indices.contains(idx) {
                    let stepX = w / CGFloat(points.count - 1)
                    let x = CGFloat(idx) * stepX
                    let val = min(1.0, max(0.0, points[idx]))
                    let y = h - CGFloat(val) * (h - 6) - 3

                    Path { p in
                        p.move(to: CGPoint(x: x, y: 0))
                        p.addLine(to: CGPoint(x: x, y: h))
                    }
                    .stroke(accentColor.opacity(0.45), style: StrokeStyle(lineWidth: 1.0, dash: [2, 2]))

                    Circle()
                        .fill(accentColor)
                        .frame(width: 6.5, height: 6.5)
                        .overlay {
                            Circle().stroke(Color.white, lineWidth: 1.4)
                        }
                        .shadow(color: accentColor.opacity(0.5), radius: 3)
                        .position(x: x, y: y)
                } else if let lastVal = displayPoints.last {
                    let y = h - CGFloat(min(1, max(0, lastVal))) * (h - 6) - 3
                    Circle()
                        .fill(accentColor)
                        .frame(width: 5.5, height: 5.5)
                        .overlay {
                            Circle()
                                .stroke(Color.white.opacity(0.9), lineWidth: 1.2)
                        }
                        .position(x: w - 2, y: y)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    guard points.count >= 2, w > 0 else {
                        hoverIndex = nil
                        return
                    }
                    let ratio = min(1.0, max(0.0, location.x / w))
                    let idx = Int((ratio * CGFloat(points.count - 1)).rounded())
                    hoverIndex = min(points.count - 1, max(0, idx))
                case .ended:
                    hoverIndex = nil
                }
            }
        }
    }

    private func smoothPath(values: [Double], width: CGFloat, height: CGFloat, closed: Bool) -> Path {
        var path = Path()
        guard values.count >= 2, width > 0, height > 0 else { return path }

        let usableHeight = height - 6
        let stepX = width / CGFloat(values.count - 1)

        func point(at idx: Int) -> CGPoint {
            let clamped = min(1.0, max(0.0, values[idx]))
            return CGPoint(
                x: CGFloat(idx) * stepX,
                y: height - CGFloat(clamped) * usableHeight - 3
            )
        }

        let first = point(at: 0)
        if closed {
            path.move(to: CGPoint(x: first.x, y: height))
            path.addLine(to: first)
        } else {
            path.move(to: first)
        }

        for i in 1..<values.count {
            let prev = point(at: i - 1)
            let curr = point(at: i)
            let midX = (prev.x + curr.x) / 2.0
            path.addCurve(
                to: curr,
                control1: CGPoint(x: midX, y: prev.y),
                control2: CGPoint(x: midX, y: curr.y)
            )
        }

        if closed {
            let last = point(at: values.count - 1)
            path.addLine(to: CGPoint(x: last.x, y: height))
            path.closeSubpath()
        }

        return path
    }
}
