#!/usr/bin/env swift
// Renders the Calculator+ app icon (graph grid + orange curve on graphite)
// and writes icon_1024.png into the AppIcon asset catalog.
// Usage: swift scripts/generate_icon.swift
// Then:  the accompanying shell in scripts/make_icons.sh downscales the rest.

import AppKit
import CoreGraphics

let size = 1024.0
let rect = CGRect(x: 0, y: 0, width: size, height: size)

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(
    data: nil, width: Int(size), height: Int(size),
    bitsPerComponent: 8, bytesPerRow: 0,
    space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!

// Background: graphite vertical gradient (traditional Calculator vibe).
let backgroundGradient = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 0.165, green: 0.165, blue: 0.19, alpha: 1),
        CGColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 1),
    ] as CFArray,
    locations: [0, 1]
)!
context.drawLinearGradient(backgroundGradient,
                           start: CGPoint(x: 0, y: size),
                           end: CGPoint(x: 0, y: 0),
                           options: [])

// Subtle graph grid.
context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.07))
context.setLineWidth(3)
let gridStep = size / 8
for i in 1..<8 {
    let p = Double(i) * gridStep
    context.move(to: CGPoint(x: p, y: 0)); context.addLine(to: CGPoint(x: p, y: size))
    context.move(to: CGPoint(x: 0, y: p)); context.addLine(to: CGPoint(x: size, y: p))
}
context.strokePath()

// Axes through the center.
context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
context.setLineWidth(6)
context.move(to: CGPoint(x: size / 2, y: 0)); context.addLine(to: CGPoint(x: size / 2, y: size))
context.move(to: CGPoint(x: 0, y: size / 2)); context.addLine(to: CGPoint(x: size, y: size / 2))
context.strokePath()

// Oscilloscope-style sine wave rushing toward the viewer: it recedes to a
// vanishing point in the back and grows in amplitude, thickness, and glow
// as it approaches the front, where the "+" badge leads the trail.
let orange = CGColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1)
let vanishingPoint = CGPoint(x: size * 0.24, y: size * 0.72)
let frontPoint = CGPoint(x: size * 0.66, y: size * 0.40)
let direction = CGPoint(x: frontPoint.x - vanishingPoint.x, y: frontPoint.y - vanishingPoint.y)
let directionLength = (direction.x * direction.x + direction.y * direction.y).squareRoot()
let perpendicular = CGPoint(x: -direction.y / directionLength, y: direction.x / directionLength)

func wavePoint(_ t: Double) -> CGPoint {
    let along = pow(t, 1.15)
    let amplitude = size * 0.15 * pow(t, 1.5)
    // 3 full cycles ending at sin = 0, so the wave finishes on its center
    // line and hands off cleanly to the badge.
    let offset = sin(t * 6 * .pi) * amplitude
    return CGPoint(x: vanishingPoint.x + direction.x * along + perpendicular.x * offset,
                   y: vanishingPoint.y + direction.y * along + perpendicular.y * offset)
}

// Faint perspective rays hint at depth behind the wave.
context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.05))
context.setLineWidth(3)
for angle in stride(from: -0.9, through: 0.9, by: 0.3) {
    context.move(to: vanishingPoint)
    context.addLine(to: CGPoint(x: vanishingPoint.x + cos(angle) * size * 1.3,
                                y: vanishingPoint.y + sin(angle) * size * 1.3))
}
context.strokePath()

// Draw the wave as short segments with depth-scaled width, opacity, and glow.
context.setLineCap(.round)
let steps = 320
var previous = wavePoint(0)
for i in 1...steps {
    let t = Double(i) / Double(steps)
    let point = wavePoint(t)
    let width = 5 + 46 * pow(t, 1.6)
    let alpha = 0.22 + 0.78 * t
    context.setShadow(offset: .zero, blur: 14 + 34 * t,
                      color: CGColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 0.55 * t + 0.1))
    context.setStrokeColor(CGColor(red: 1.0, green: 0.62, blue: 0.04, alpha: alpha))
    context.setLineWidth(width)
    context.move(to: previous)
    context.addLine(to: point)
    context.strokePath()
    previous = point
}
context.setShadow(offset: .zero, blur: 0, color: nil)

// "+" badge leading the trail, just past the wave's front end.
let waveEnd = wavePoint(1)
let nearEnd = wavePoint(0.97)
let tangentLength = max(hypot(waveEnd.x - nearEnd.x, waveEnd.y - nearEnd.y), 0.001)
let tangent = CGPoint(x: (waveEnd.x - nearEnd.x) / tangentLength,
                      y: (waveEnd.y - nearEnd.y) / tangentLength)
let badgeRadius = size * 0.115
let badgeCenter = CGPoint(x: waveEnd.x + tangent.x * badgeRadius * 1.15,
                          y: waveEnd.y + tangent.y * badgeRadius * 1.15)
context.setFillColor(orange)
context.setShadow(offset: .zero, blur: 30, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.5))
context.fillEllipse(in: CGRect(x: badgeCenter.x - badgeRadius, y: badgeCenter.y - badgeRadius,
                               width: badgeRadius * 2, height: badgeRadius * 2))
context.setShadow(offset: .zero, blur: 0, color: nil)
context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
let armLength = badgeRadius * 1.05
let armWidth = badgeRadius * 0.30
context.fill(CGRect(x: badgeCenter.x - armLength / 2, y: badgeCenter.y - armWidth / 2,
                    width: armLength, height: armWidth))
context.fill(CGRect(x: badgeCenter.x - armWidth / 2, y: badgeCenter.y - armLength / 2,
                    width: armWidth, height: armLength))

let image = context.makeImage()!
let outputURL = URL(fileURLWithPath: "Sources/CalculatorPlus/Assets.xcassets/AppIcon.appiconset/icon_1024.png")
let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(destination, image, nil)
CGImageDestinationFinalize(destination)
print("Wrote \(outputURL.path)")
