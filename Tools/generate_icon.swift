// Generates the Odin app icon (a black Yggdrasil on white) and the in-app emblem (the tree alone).
// Run from the repo root:  swift Tools/generate_icon.swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Palette

let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

// MARK: - Drawing helpers

func strokeLine(_ ctx: CGContext, _ a: CGPoint, _ b: CGPoint, width: CGFloat) {
    ctx.setLineWidth(width)
    ctx.move(to: a)
    ctx.addLine(to: b)
    ctx.strokePath()
}

func fillDot(_ ctx: CGContext, at center: CGPoint, radius: CGFloat) {
    ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
}

func point(from origin: CGPoint, angle: CGFloat, length: CGFloat) -> CGPoint {
    CGPoint(x: origin.x + cos(angle) * length, y: origin.y + sin(angle) * length)
}

struct BranchStyle {
    var spread: CGFloat
    var ratio: CGFloat
    var depth: Int
    var tipRadius: CGFloat
}

/// Recursive, symmetric branching used for both the crown and the roots.
func drawBranches(_ ctx: CGContext, from origin: CGPoint, angle: CGFloat, length: CGFloat, width: CGFloat, level: Int, style: BranchStyle) {
    let end = point(from: origin, angle: angle, length: length)
    strokeLine(ctx, origin, end, width: width)

    guard level < style.depth else {
        if style.tipRadius > 0 { fillDot(ctx, at: end, radius: style.tipRadius) }
        return
    }
    let nextLength = length * style.ratio
    let nextWidth = max(width * 0.68, 2)
    for side: CGFloat in [-1, 1] {
        drawBranches(ctx, from: end, angle: angle + side * style.spread, length: nextLength, width: nextWidth, level: level + 1, style: style)
    }
}

/// Draws a mirrored pair of limbs leaving `origin` either side of `angle`.
func drawLimbPair(_ ctx: CGContext, from origin: CGPoint, angle: CGFloat, split: CGFloat, length: CGFloat, width: CGFloat, style: BranchStyle) {
    for side: CGFloat in [-1, 1] {
        drawBranches(ctx, from: origin, angle: angle + side * split, length: length, width: width, level: 1, style: style)
    }
}

// MARK: - Tree

/// Draws Yggdrasil, crown and roots, with its trunk centred at `c`. Measurements are authored for a
/// 1024 canvas and multiplied by `scale`.
func drawTree(_ ctx: CGContext, center c: CGPoint, scale s: CGFloat, color: CGColor) {
    ctx.setStrokeColor(color)
    ctx.setFillColor(color)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let trunkBase = CGPoint(x: c.x, y: c.y - 60 * s)
    let trunkTop = CGPoint(x: c.x, y: c.y + 15 * s)
    strokeLine(ctx, trunkBase, trunkTop, width: 26 * s)

    let crown = BranchStyle(spread: 0.40, ratio: 0.74, depth: 7, tipRadius: 7 * s)
    drawLimbPair(ctx, from: trunkTop, angle: .pi / 2, split: 0.52, length: 100 * s, width: 18 * s, style: crown)

    let roots = BranchStyle(spread: 0.44, ratio: 0.76, depth: 6, tipRadius: 0)
    drawLimbPair(ctx, from: trunkBase, angle: -.pi / 2, split: 0.62, length: 90 * s, width: 16 * s, style: roots)
}

/// The tree's drawn extent at scale 1 with its trunk centred at the origin, found by drawing it
/// and finding the painted pixels.
func treeBounds() -> CGRect {
    let size = 2048
    let ctx = makeContext(size: size, opaque: false)
    drawTree(ctx, center: CGPoint(x: size / 2, y: size / 2), scale: 1, color: white)
    let image = ctx.makeImage()!
    let data = CFDataGetBytePtr(image.dataProvider!.data)!
    let bytesPerRow = image.bytesPerRow
    var minX = size, minY = size, maxX = 0, maxY = 0
    for y in 0..<size {
        for x in 0..<size where data[y * bytesPerRow + x * 4 + 3] > 0 {
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
    // Rows in the bitmap run top-down; CG space runs bottom-up.
    let half = CGFloat(size) / 2
    return CGRect(x: CGFloat(minX) - half, y: half - CGFloat(maxY + 1),
                  width: CGFloat(maxX - minX + 1), height: CGFloat(maxY - minY + 1))
}

/// Draws the tree as large as fits in `frame`, centred in it.
func drawFittedTree(_ ctx: CGContext, in frame: CGRect, color: CGColor) {
    let bounds = treeBounds()
    let scale = min(frame.width / bounds.width, frame.height / bounds.height)
    let center = CGPoint(x: frame.midX - bounds.midX * scale, y: frame.midY - bounds.midY * scale)
    drawTree(ctx, center: center, scale: scale, color: color)
}

// MARK: - Output

func makeContext(size: Int, opaque: Bool) -> CGContext {
    let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    return CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                     space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
}

func save(_ ctx: CGContext, to path: String) {
    let url = URL(fileURLWithPath: path)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(path)")
}

/// The app icon: the black tree on white, inside the margin iOS's rounded mask leaves clear.
func renderIcon(path: String) {
    let size = CGFloat(1024)
    let ctx = makeContext(size: Int(size), opaque: true)
    ctx.setFillColor(white)
    ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    drawFittedTree(ctx, in: CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: 140, dy: 125), color: black)
    save(ctx, to: path)
}

/// The in-app emblem: the tree alone in white on clear, tinted where it's used.
func renderEmblem(path: String) {
    let size = 600
    let ctx = makeContext(size: size, opaque: false)
    drawFittedTree(ctx, in: CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: 6, dy: 6), color: white)
    save(ctx, to: path)
}

let assets = "Odin/Assets.xcassets"
renderIcon(path: "\(assets)/AppIcon.appiconset/AppIcon.png")
renderEmblem(path: "\(assets)/Emblem.imageset/Emblem.png")
