#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Renders Resources/AppIcon.icns following the macOS App Icon HIG grid (824x824 squircle inside 1024x1024).

func squirclePath(in rect: CGRect) -> CGPath {
    // Official macOS HIG tile silhouette: flat sides with 22.5% corner radius (185 px on 824x824).
    let r = rect.width * 0.225
    return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
}

func drawIcon(size: Int) -> CGImage {
    let s = CGFloat(size)
    let scale = s / 1024.0
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: scale, y: scale)

    // 1. Official macOS icon tile geometry (824x824 centered inside 1024x1024).
    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = squirclePath(in: tileRect)

    // Soft ambient shadow beneath the tile.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 32,
                  color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.34])!)
    ctx.addPath(tilePath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.08, 0.11, 0.14, 1])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip all interior layers to the squircle.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // 2. Deep obsidian-slate gradient backdrop.
    let bgColors = [
        CGColor(colorSpace: colorSpace, components: [0.15, 0.19, 0.23, 1])!,
        CGColor(colorSpace: colorSpace, components: [0.07, 0.09, 0.12, 1])!,
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0, 1])!
    ctx.drawLinearGradient(bgGrad,
                           start: CGPoint(x: 512, y: 924),
                           end: CGPoint(x: 512, y: 100),
                           options: [])

    // Subtle emerald radial glow behind the battery.
    let glowColors = [
        CGColor(colorSpace: colorSpace, components: [0.16, 0.88, 0.45, 0.30])!,
        CGColor(colorSpace: colorSpace, components: [0.10, 0.72, 0.38, 0.08])!,
        CGColor(colorSpace: colorSpace, components: [0.05, 0.40, 0.20, 0.00])!,
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0, 0.55, 1])!
    ctx.drawRadialGradient(glowGrad,
                           startCenter: CGPoint(x: 492, y: 512), startRadius: 20,
                           endCenter: CGPoint(x: 492, y: 512), endRadius: 430,
                           options: [])

    // Subtle top glass sheen.
    let sheenColors = [
        CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.11])!,
        CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.00])!,
    ] as CFArray
    let sheenGrad = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0, 1])!
    ctx.drawLinearGradient(sheenGrad,
                           start: CGPoint(x: 512, y: 924),
                           end: CGPoint(x: 512, y: 540),
                           options: [])

    // 3. Precision horizontal battery body (combined body + cap centered optically at x=512).
    let bodyRect = CGRect(x: 196, y: 342, width: 564, height: 340)
    let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: 74, cornerHeight: 74, transform: nil)

    // Battery body drop shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28,
                  color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.45])!)
    ctx.addPath(bodyPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.10, 0.13, 0.16, 0.92])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Battery interior recessed cavity.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let cavityColors = [
        CGColor(colorSpace: colorSpace, components: [0.06, 0.08, 0.10, 1])!,
        CGColor(colorSpace: colorSpace, components: [0.12, 0.15, 0.18, 1])!,
    ] as CFArray
    let cavityGrad = CGGradient(colorsSpace: colorSpace, colors: cavityColors, locations: [0, 1])!
    ctx.drawLinearGradient(cavityGrad,
                           start: CGPoint(x: 482, y: bodyRect.maxY),
                           end: CGPoint(x: 482, y: bodyRect.minY),
                           options: [])

    // 4. Luminous green charge fill (~78% full) inside cavity with generous inset.
    let inset: CGFloat = 34
    let innerWidth = bodyRect.width - inset * 2
    let innerHeight = bodyRect.height - inset * 2
    let fillRect = CGRect(
        x: bodyRect.minX + inset,
        y: bodyRect.minY + inset,
        width: innerWidth * 0.78,
        height: innerHeight
    )
    let fillPath = CGPath(roundedRect: fillRect, cornerWidth: 42, cornerHeight: 42, transform: nil)

    // Soft green glow around charge fill.
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 26,
                  color: CGColor(colorSpace: colorSpace, components: [0.22, 0.95, 0.48, 0.55])!)
    ctx.addPath(fillPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.18, 0.85, 0.44, 1])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(fillPath)
    ctx.clip()
    let chargeColors = [
        CGColor(colorSpace: colorSpace, components: [0.44, 0.98, 0.59, 1])!,
        CGColor(colorSpace: colorSpace, components: [0.18, 0.84, 0.44, 1])!,
        CGColor(colorSpace: colorSpace, components: [0.09, 0.66, 0.34, 1])!,
    ] as CFArray
    let chargeGrad = CGGradient(colorsSpace: colorSpace, colors: chargeColors, locations: [0, 0.52, 1])!
    ctx.drawLinearGradient(chargeGrad,
                           start: CGPoint(x: fillRect.midX, y: fillRect.maxY),
                           end: CGPoint(x: fillRect.midX, y: fillRect.minY),
                           options: [])

    // Subtle top specular strip on the green fill.
    let topHighlight = CGRect(x: fillRect.minX + 10, y: fillRect.maxY - 56, width: fillRect.width - 20, height: 46)
    let hlPath = CGPath(roundedRect: topHighlight, cornerWidth: 23, cornerHeight: 23, transform: nil)
    let hlColors = [
        CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.20])!,
        CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.00])!,
    ] as CFArray
    let hlGrad = CGGradient(colorsSpace: colorSpace, colors: hlColors, locations: [0, 1])!
    ctx.addPath(hlPath)
    ctx.clip()
    ctx.drawLinearGradient(hlGrad,
                           start: CGPoint(x: fillRect.midX, y: topHighlight.maxY),
                           end: CGPoint(x: fillRect.midX, y: topHighlight.minY),
                           options: [])
    ctx.restoreGState()
    ctx.restoreGState()

    // 5. Metallic silver-white outer casing stroke.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.setLineWidth(24)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let rimColors = [
        CGColor(colorSpace: colorSpace, components: [0.96, 0.98, 1.00, 0.96])!,
        CGColor(colorSpace: colorSpace, components: [0.76, 0.82, 0.88, 0.92])!,
        CGColor(colorSpace: colorSpace, components: [0.58, 0.65, 0.72, 0.92])!,
    ] as CFArray
    let rimGrad = CGGradient(colorsSpace: colorSpace, colors: rimColors, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(rimGrad,
                           start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY + 14),
                           end: CGPoint(x: bodyRect.midX, y: bodyRect.minY - 14),
                           options: [])
    ctx.restoreGState()

    // 6. Battery positive terminal cap on the right.
    let capRect = CGRect(x: bodyRect.maxX + 18, y: 448, width: 42, height: 128)
    let capPath = CGPath(roundedRect: capRect, cornerWidth: 18, cornerHeight: 18, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 16,
                  color: CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0.38])!)
    ctx.addPath(capPath)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.80, 0.85, 0.90, 0.92])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(capPath)
    ctx.clip()
    ctx.drawLinearGradient(rimGrad,
                           start: CGPoint(x: capRect.midX, y: capRect.maxY),
                           end: CGPoint(x: capRect.midX, y: capRect.minY),
                           options: [])
    ctx.restoreGState()

    // 7. Crisp lightning bolt centered in the battery (clean silhouette readable down to 16px).
    let cx: CGFloat = bodyRect.midX
    let cy: CGFloat = bodyRect.midY
    let bolt = CGMutablePath()
    bolt.move(to: CGPoint(x: cx + 26, y: cy + 122))
    bolt.addLine(to: CGPoint(x: cx - 78, y: cy - 12))
    bolt.addLine(to: CGPoint(x: cx - 4, y: cy - 12))
    bolt.addLine(to: CGPoint(x: cx - 26, y: cy - 122))
    bolt.addLine(to: CGPoint(x: cx + 78, y: cy + 12))
    bolt.addLine(to: CGPoint(x: cx + 4, y: cy + 12))
    bolt.closeSubpath()

    // Soft diffused shadow behind floating lightning bolt (no hard outline).
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 22,
                  color: CGColor(colorSpace: colorSpace, components: [0.02, 0.14, 0.06, 0.55])!)
    ctx.addPath(bolt)
    ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 1])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bolt)
    ctx.clip()
    let boltColors = [
        CGColor(colorSpace: colorSpace, components: [1.00, 1.00, 1.00, 1])!,
        CGColor(colorSpace: colorSpace, components: [0.90, 0.96, 0.93, 1])!,
    ] as CFArray
    let boltGrad = CGGradient(colorsSpace: colorSpace, colors: boltColors, locations: [0, 1])!
    ctx.drawLinearGradient(boltGrad,
                           start: CGPoint(x: cx, y: cy + 122),
                           end: CGPoint(x: cx, y: cy - 122),
                           options: [])
    ctx.restoreGState()

    // 8. Fine inner bevel rim around squircle edge.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.setLineWidth(3)
    ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.14])!)
    ctx.strokePath()
    ctx.restoreGState()

    ctx.restoreGState()
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "generate-icon", code: 1)
    }
    try data.write(to: url)
}

let args = CommandLine.arguments
let outIcns = args.count > 1 ? args[1] : "Resources/AppIcon.icns"
let previewDir = args.count > 2 ? args[2] : nil

let fm = FileManager.default
let tmp = fm.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset", isDirectory: true)
try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tmp) }

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

var cache: [Int: CGImage] = [:]
for (name, px) in specs {
    let img = cache[px] ?? drawIcon(size: px)
    cache[px] = img
    try writePNG(img, to: tmp.appendingPathComponent(name))
}

if let previewDir {
    let pURL = URL(fileURLWithPath: previewDir, isDirectory: true)
    try fm.createDirectory(at: pURL, withIntermediateDirectories: true)
    try writePNG(cache[1024]!, to: pURL.appendingPathComponent("AppIcon-1024.png"))
    try writePNG(cache[64]!, to: pURL.appendingPathComponent("AppIcon-64.png"))
}

let outURL = URL(fileURLWithPath: outIcns)
try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tmp.path, "-o", outURL.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(1)
}
print("Generated \(outURL.path)")
