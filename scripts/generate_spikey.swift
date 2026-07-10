#!/usr/bin/env swift
// Draws a "spikey"-style starburst (a nod to Wolfram|Alpha's polyhedron logo)
// as a template image for the Solver mode icon.
// Usage: swift scripts/generate_spikey.swift

import AppKit
import CoreGraphics

func drawSpikey(size: Double, to path: String) {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil, width: Int(size), height: Int(size),
        bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    let center = CGPoint(x: size / 2, y: size / 2)
    let spikes = 10
    let outerRadius = size * 0.48
    let innerRadius = size * 0.26

    let star = CGMutablePath()
    for i in 0..<(spikes * 2) {
        let angle = Double(i) * .pi / Double(spikes) - .pi / 2
        let radius = i.isMultiple(of: 2) ? outerRadius : innerRadius
        let point = CGPoint(x: center.x + cos(angle) * radius,
                            y: center.y + sin(angle) * radius)
        if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
    }
    star.closeSubpath()

    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.addPath(star)
    context.fillPath()

    // Inner facet cut for the polyhedron feel.
    let facet = CGMutablePath()
    for i in 0..<spikes {
        let angle = Double(i) * 2 * .pi / Double(spikes) - .pi / 2 + .pi / Double(spikes)
        let point = CGPoint(x: center.x + cos(angle) * innerRadius * 0.45,
                            y: center.y + sin(angle) * innerRadius * 0.45)
        if i == 0 { facet.move(to: point) } else { facet.addLine(to: point) }
    }
    facet.closeSubpath()
    context.setBlendMode(.clear)
    context.addPath(facet)
    context.fillPath()
    context.setBlendMode(.normal)
    context.setFillColor(CGColor(gray: 0, alpha: 0.55))
    context.addPath(facet)
    context.fillPath()

    let image = context.makeImage()!
    let url = URL(fileURLWithPath: path)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    print("Wrote \(path)")
}

let base = "Sources/CalculatorPlus/Assets.xcassets/WolframSpikey.imageset"
try? FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
drawSpikey(size: 16, to: "\(base)/spikey_16.png")
drawSpikey(size: 32, to: "\(base)/spikey_32.png")
