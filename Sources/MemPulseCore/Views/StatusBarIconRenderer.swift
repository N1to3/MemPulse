import AppKit
import Foundation

@MainActor
public enum StatusBarIconRenderer {
    public static func apply(
        to button: NSStatusBarButton,
        snapshot: MemorySnapshot,
        style: MenuBarStyle,
        isCleaning: Bool
    ) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12.0, weight: .medium)
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .baselineOffset: 0.0
        ]

        switch style {
        case .miniGaugeAndAvailable:
            button.image = drawMiniCapsuleGauge(
                usedRatio: snapshot.usedRatio,
                pressureLevel: snapshot.pressureLevel,
                isCleaning: isCleaning
            )
            button.imagePosition = .imageLeading
            let label = " " + ByteFormatter.formatCompactMenuBar(snapshot.availableBytes)
            button.attributedTitle = NSAttributedString(string: label, attributes: textAttrs)

        case .iconAndAvailable:
            button.image = drawChipSymbol(pressureLevel: snapshot.pressureLevel, isCleaning: isCleaning)
            button.imagePosition = .imageLeading
            let label = " " + ByteFormatter.formatCompactMenuBar(snapshot.availableBytes)
            button.attributedTitle = NSAttributedString(string: label, attributes: textAttrs)

        case .iconAndUsedPercent:
            button.image = drawChipSymbol(pressureLevel: snapshot.pressureLevel, isCleaning: isCleaning)
            button.imagePosition = .imageLeading
            let label = String(format: " %2d%%", snapshot.usedPercentage)
            button.attributedTitle = NSAttributedString(string: label, attributes: textAttrs)

        case .usedSlashTotal:
            button.image = drawPressureDot(pressureLevel: snapshot.pressureLevel)
            button.imagePosition = .imageLeading
            let usedGB = Double(snapshot.usedBytes) / (1024.0 * 1024.0 * 1024.0)
            let totalGB = Double(snapshot.totalBytes) / (1024.0 * 1024.0 * 1024.0)
            let label = String(format: " %.1f/%.0fG", usedGB, totalGB)
            button.attributedTitle = NSAttributedString(string: label, attributes: textAttrs)

        case .iconOnly:
            button.image = drawCircularMiniGauge(
                usedRatio: snapshot.usedRatio,
                pressureLevel: snapshot.pressureLevel,
                isCleaning: isCleaning
            )
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
        }

        let usedStr = ByteFormatter.format(snapshot.usedBytes, decimals: 1)
        let availStr = ByteFormatter.format(snapshot.availableBytes, decimals: 1)
        button.toolTip = "MemPulse · Available \(availStr) · Used \(usedStr) (\(snapshot.usedPercentage)%)"
    }

    private static func drawMiniCapsuleGauge(
        usedRatio: Double,
        pressureLevel: MemoryPressureLevel,
        isCleaning: Bool
    ) -> NSImage {
        let size = NSSize(width: 22, height: 14)
        let isAlertColor = pressureLevel != .normal || isCleaning
        let image = NSImage(size: size, flipped: false) { rect in
            let barRect = NSRect(x: 1, y: 2.5, width: 20, height: 9)
            let outerPath = NSBezierPath(roundedRect: barRect, xRadius: 3.2, yRadius: 3.2)

            let strokeColor: NSColor = isAlertColor ? accentNSColor(pressureLevel, isCleaning: isCleaning) : .labelColor
            strokeColor.withAlphaComponent(isAlertColor ? 0.9 : 0.72).setStroke()
            outerPath.lineWidth = 1.2
            outerPath.stroke()

            let innerMargin: CGFloat = 2.0
            let maxWidth = barRect.width - innerMargin * 2
            let clamped = max(0.08, min(1.0, usedRatio))
            let fillRect = NSRect(
                x: barRect.minX + innerMargin,
                y: barRect.minY + innerMargin,
                width: maxWidth * CGFloat(clamped),
                height: barRect.height - innerMargin * 2
            )
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 1.6, yRadius: 1.6)
            strokeColor.withAlphaComponent(isAlertColor ? 0.95 : 0.88).setFill()
            fillPath.fill()
            return true
        }
        image.isTemplate = !isAlertColor
        return image
    }

    private static func drawChipSymbol(pressureLevel: MemoryPressureLevel, isCleaning: Bool) -> NSImage {
        let symbolName = isCleaning ? "sparkles" : "memorychip"
        let config = NSImage.SymbolConfiguration(pointSize: 13.0, weight: .medium)
        let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: "MemPulse")?
            .withSymbolConfiguration(config) ?? NSImage(size: NSSize(width: 14, height: 14))

        if pressureLevel == .normal && !isCleaning {
            base.isTemplate = true
            return base
        }

        let tint = accentNSColor(pressureLevel, isCleaning: isCleaning)
        let tinted = NSImage(size: base.size, flipped: false) { rect in
            base.draw(in: rect)
            tint.setFill()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.isTemplate = false
        return tinted
    }

    private static func drawPressureDot(pressureLevel: MemoryPressureLevel) -> NSImage {
        let size = NSSize(width: 10, height: 14)
        let image = NSImage(size: size, flipped: false) { _ in
            let dotRect = NSRect(x: 1.5, y: 3.5, width: 7, height: 7)
            let path = NSBezierPath(ovalIn: dotRect)
            accentNSColor(pressureLevel, isCleaning: false).setFill()
            path.fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func drawCircularMiniGauge(
        usedRatio: Double,
        pressureLevel: MemoryPressureLevel,
        isCleaning: Bool
    ) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let isAlertColor = pressureLevel != .normal || isCleaning
        let image = NSImage(size: size, flipped: false) { _ in
            let center = NSPoint(x: 9, y: 9)
            let radius: CGFloat = 6.5

            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            let baseColor: NSColor = isAlertColor ? accentNSColor(pressureLevel, isCleaning: isCleaning) : .labelColor
            baseColor.withAlphaComponent(0.24).setStroke()
            track.lineWidth = 2.4
            track.stroke()

            let clamped = max(0.05, min(0.99, usedRatio))
            let startAngle: CGFloat = 90
            let endAngle: CGFloat = 90 - CGFloat(clamped) * 360
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
            baseColor.withAlphaComponent(0.95).setStroke()
            arc.lineWidth = 2.5
            arc.lineCapStyle = .round
            arc.stroke()
            return true
        }
        image.isTemplate = !isAlertColor
        return image
    }

    private static func accentNSColor(_ level: MemoryPressureLevel, isCleaning: Bool) -> NSColor {
        if isCleaning {
            return NSColor(red: 0.24, green: 0.56, blue: 1.0, alpha: 1.0)
        }
        switch level {
        case .normal:
            return NSColor(red: 0.16, green: 0.78, blue: 0.48, alpha: 1.0)
        case .warning:
            return NSColor(red: 0.98, green: 0.66, blue: 0.12, alpha: 1.0)
        case .critical:
            return NSColor(red: 0.96, green: 0.27, blue: 0.33, alpha: 1.0)
        }
    }
}
