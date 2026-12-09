#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_icns_path>\n", stderr)
    exit(1)
}

let outputICNSPath = CommandLine.arguments[1]
let fm = FileManager.default
let tempDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("MemPulseIcon-\(UUID().uuidString)")
let iconsetURL = tempDir.appendingPathComponent("MemPulse.iconset")
try fm.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tempDir) }

func renderIcon(pixelSize: Int) -> Data {
    let size = CGFloat(pixelSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS app icon safe canvas inset (~9.7% margin)
    let inset = size * 0.097
    let tileRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = tileRect.width * 0.2237

    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Drop shadow behind squircle
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.018),
        blur: size * 0.036,
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.34)
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.14, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle tile
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Deep obsidian-sapphire vertical gradient
    let bgColors = [
        CGColor(red: 0.10, green: 0.14, blue: 0.27, alpha: 1.0),
        CGColor(red: 0.06, green: 0.08, blue: 0.17, alpha: 1.0),
        CGColor(red: 0.04, green: 0.05, blue: 0.11, alpha: 1.0)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: size * 0.5, y: tileRect.maxY),
            end: CGPoint(x: size * 0.5, y: tileRect.minY),
            options: []
        )
    }

    // Subtle ambient radial cyan-violet glow in center
    let center = CGPoint(x: size * 0.5, y: size * 0.5)
    let glowColors = [
        CGColor(red: 0.22, green: 0.56, blue: 1.0, alpha: 0.34),
        CGColor(red: 0.52, green: 0.35, blue: 0.98, alpha: 0.14),
        CGColor(red: 0.10, green: 0.20, blue: 0.45, alpha: 0.0)
    ] as CFArray
    if let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawRadialGradient(
            glowGrad,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: tileRect.width * 0.52,
            options: []
        )
    }

    // Background dark glass track ring
    let ringRadius = tileRect.width * 0.315
    let ringWidth = tileRect.width * 0.092

    ctx.saveGState()
    ctx.setLineWidth(ringWidth)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.09))
    ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()
    ctx.restoreGState()

    // Helper for clockwise degree-based gauge arcs (90° is top)
    func drawArc(startDeg: CGFloat, endDeg: CGFloat, color: CGColor, glow: Bool = true) {
        ctx.saveGState()
        if glow {
            ctx.setShadow(offset: .zero, blur: size * 0.025, color: color.copy(alpha: 0.55)!)
        }
        ctx.setLineWidth(ringWidth)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(color)
        ctx.addArc(
            center: center,
            radius: ringRadius,
            startAngle: startDeg * .pi / 180.0,
            endAngle: endDeg * .pi / 180.0,
            clockwise: true
        )
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Mint-Teal Cached segment
    drawArc(startDeg: -102, endDeg: -158, color: CGColor(red: 0.12, green: 0.84, blue: 0.74, alpha: 0.92), glow: true)
    // Luminous Violet Compressed segment
    drawArc(startDeg: -36, endDeg: -86, color: CGColor(red: 0.65, green: 0.42, blue: 1.0, alpha: 0.96), glow: true)
    // Vibrant Sapphire Blue App Memory hero segment
    drawArc(startDeg: 90, endDeg: -20, color: CGColor(red: 0.24, green: 0.62, blue: 1.0, alpha: 1.0), glow: true)

    // Inner glass medallion
    let innerRadius = tileRect.width * 0.19
    let innerRect = CGRect(
        x: center.x - innerRadius,
        y: center.y - innerRadius,
        width: innerRadius * 2,
        height: innerRadius * 2
    )
    ctx.saveGState()
    ctx.addEllipse(in: innerRect)
    ctx.setFillColor(CGColor(red: 0.12, green: 0.18, blue: 0.34, alpha: 0.55))
    ctx.fillPath()
    ctx.addEllipse(in: innerRect)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.14))
    ctx.setLineWidth(max(1.0, size * 0.004))
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp pulse waveform mark centered inside medallion
    ctx.saveGState()
    let pulsePath = CGMutablePath()
    let pw = innerRadius * 1.18
    let ph = innerRadius * 0.72
    let startX = center.x - pw * 0.5
    let midY = center.y

    pulsePath.move(to: CGPoint(x: startX, y: midY))
    pulsePath.addLine(to: CGPoint(x: startX + pw * 0.24, y: midY))
    pulsePath.addLine(to: CGPoint(x: startX + pw * 0.37, y: midY + ph * 0.62))
    pulsePath.addLine(to: CGPoint(x: startX + pw * 0.54, y: midY - ph * 0.58))
    pulsePath.addLine(to: CGPoint(x: startX + pw * 0.70, y: midY + ph * 0.24))
    pulsePath.addLine(to: CGPoint(x: startX + pw * 0.80, y: midY))
    pulsePath.addLine(to: CGPoint(x: startX + pw, y: midY))

    ctx.setShadow(offset: .zero, blur: size * 0.02, color: CGColor(red: 0.32, green: 0.88, blue: 1.0, alpha: 0.85))
    ctx.addPath(pulsePath)
    ctx.setStrokeColor(CGColor(red: 0.94, green: 0.98, blue: 1.0, alpha: 1.0))
    ctx.setLineWidth(max(1.5, tileRect.width * 0.036))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // Subtle specular glass rim inside squircle
    ctx.saveGState()
    let rimInset = max(1.0, size * 0.003)
    let rimRect = tileRect.insetBy(dx: rimInset, dy: rimInset)
    let rimPath = CGPath(roundedRect: rimRect, cornerWidth: cornerRadius - rimInset, cornerHeight: cornerRadius - rimInset, transform: nil)
    ctx.addPath(rimPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.16))
    ctx.setLineWidth(max(1.0, size * 0.005))
    ctx.strokePath()
    ctx.restoreGState()

    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else {
        fatalError("Failed to create CGImage")
    }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    rep.size = NSSize(width: pixelSize, height: pixelSize)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG")
    }
    return pngData
}

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in entries {
    let data = renderIcon(pixelSize: px)
    try data.write(to: iconsetURL.appendingPathComponent(filename))
}

let outputURL = URL(fileURLWithPath: outputICNSPath)
try fm.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try proc.run()
proc.waitUntilExit()

if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}

print("Generated icon: \(outputURL.path)")
