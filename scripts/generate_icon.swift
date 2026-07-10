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

func curvePath(_ f: (Double) -> Double) -> CGMutablePath {
    let path = CGMutablePath()
    var first = true
    for px in stride(from: 0.0, through: size, by: 4) {
        let x = (px / size - 0.5) * 4 * .pi          // x ∈ [-2π, 2π]
        let y = f(x)
        let py = size / 2 + y / 3.2 * (size / 2)
        if first { path.move(to: CGPoint(x: px, y: py)); first = false }
        else { path.addLine(to: CGPoint(x: px, y: py)) }
    }
    return path
}

// Secondary curve: Desmos blue parabola.
context.setStrokeColor(CGColor(red: 0.28, green: 0.56, blue: 0.85, alpha: 0.85))
context.setLineWidth(26)
context.setLineCap(.round)
context.addPath(curvePath { x in x * x / 14 - 2.2 })
context.strokePath()

// Hero curve: Calculator-orange damped sine with a soft glow.
let orange = CGColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1)
context.setShadow(offset: .zero, blur: 46,
                  color: CGColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 0.75))
context.setStrokeColor(orange)
context.setLineWidth(44)
context.addPath(curvePath { x in 2.1 * sin(x) * exp(-abs(x) / 9) })
context.strokePath()
context.setShadow(offset: .zero, blur: 0, color: nil)

// "+" badge, bottom right.
let badgeCenter = CGPoint(x: size * 0.80, y: size * 0.22)
let badgeRadius = size * 0.115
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
