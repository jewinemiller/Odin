// Generates the Odin app icon and the in-app Yggdrasil emblem.
// Run from the repo root:  swift Tools/generate_icon.swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Palette

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255
    let g = CGFloat((hex >> 8) & 0xFF) / 255
    let b = CGFloat(hex & 0xFF) / 255
    return CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
}

let forestCenter = rgb(0x2C4A3B)
let forestEdge = rgb(0x0E1D16)
let gold = rgb(0xE0C27A)
let white = rgb(0xFFFFFF)

// MARK: - Elder Futhark runes
// Each rune is a list of polylines in a box 0.6 wide by 1.0 tall, y pointing down.

typealias Polyline = [CGPoint]

func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

let stem: Polyline = [p(0, 0), p(0, 1)]
let midStem: Polyline = [p(0.25, 0), p(0.25, 1)]

let futhark: [[Polyline]] = [
    [stem, [p(0, 0.3), p(0.5, 0)], [p(0, 0.55), p(0.5, 0.25)]],                         // fehu
    [stem, [p(0, 0), p(0.5, 0.3), p(0.5, 1)]],                                          // uruz
    [stem, [p(0, 0.25), p(0.45, 0.5), p(0, 0.75)]],                                     // thurisaz
    [stem, [p(0, 0), p(0.45, 0.25)], [p(0, 0.3), p(0.45, 0.55)]],                       // ansuz
    [stem, [p(0, 0), p(0.45, 0.2), p(0, 0.45), p(0.45, 1)]],                            // raidho
    [[p(0.45, 0.2), p(0.05, 0.5), p(0.45, 0.8)]],                                       // kenaz
    [[p(0, 0), p(0.5, 1)], [p(0.5, 0), p(0, 1)]],                                       // gebo
    [stem, [p(0, 0), p(0.45, 0.2), p(0, 0.4)]],                                         // wunjo
    [stem, [p(0.5, 0), p(0.5, 1)], [p(0, 0.35), p(0.5, 0.65)]],                         // hagalaz
    [midStem, [p(0, 0.35), p(0.5, 0.6)]],                                               // naudiz
    [midStem],                                                                          // isa
    [[p(0.2, 0.1), p(0, 0.3), p(0.2, 0.5)], [p(0.3, 0.5), p(0.5, 0.7), p(0.3, 0.9)]],   // jera
    [midStem, [p(0.25, 0), p(0.5, 0.2)], [p(0.25, 1), p(0, 0.8)]],                      // eihwaz
    [stem, [p(0, 0), p(0.3, 0.25), p(0.5, 0.05)], [p(0, 1), p(0.3, 0.75), p(0.5, 0.95)]], // perthro
    [midStem, [p(0.25, 0.4), p(0, 0.05)], [p(0.25, 0.4), p(0.5, 0.05)]],                // algiz
    [[p(0.45, 0), p(0.05, 0.35), p(0.45, 0.65), p(0.05, 1)]],                           // sowilo
    [midStem, [p(0, 0.3), p(0.25, 0), p(0.5, 0.3)]],                                    // tiwaz
    [stem, [p(0, 0), p(0.45, 0.25), p(0, 0.5), p(0.45, 0.75), p(0, 1)]],                // berkano
    [stem, [p(0.5, 0), p(0.5, 1)], [p(0, 0), p(0.25, 0.3), p(0.5, 0)]],                 // ehwaz
    [stem, [p(0.5, 0), p(0.5, 1)], [p(0, 0), p(0.5, 0.4)], [p(0.5, 0), p(0, 0.4)]],     // mannaz
    [stem, [p(0, 0), p(0.45, 0.3)]],                                                    // laguz
    [[p(0.25, 0.2), p(0.5, 0.5), p(0.25, 0.8), p(0, 0.5), p(0.25, 0.2)]],               // ingwaz
    [stem, [p(0.6, 0), p(0.6, 1)], [p(0, 0), p(0.6, 1)], [p(0.6, 0), p(0, 1)]],         // dagaz
    [[p(0, 0.3), p(0.25, 0), p(0.5, 0.3)], [p(0.5, 0.3), p(0, 1)], [p(0, 0.3), p(0.5, 1)]], // othala
]

// MARK: - Drawing helpers

func strokeLine(_ ctx: CGContext, _ a: CGPoint, _ b: CGPoint, width: CGFloat) {
    ctx.setLineWidth(width)
    ctx.move(to: a)
    ctx.addLine(to: b)
    ctx.strokePath()
}

func strokeCircle(_ ctx: CGContext, center: CGPoint, radius: CGFloat, width: CGFloat) {
    ctx.setLineWidth(width)
    ctx.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
}

func fillDot(_ ctx: CGContext, at center: CGPoint, radius: CGFloat) {
    ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
}

func point(from origin: CGPoint, angle: CGFloat, length: CGFloat) -> CGPoint {
    CGPoint(x: origin.x + cos(angle) * length, y: origin.y + sin(angle) * length)
}

/// Draws one rune centred at `center`, rotated by `rotation` radians (0 = upright).
func drawRune(_ ctx: CGContext, _ rune: [Polyline], center: CGPoint, height: CGFloat, rotation: CGFloat, width: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: rotation)
    ctx.setLineWidth(width)
    for line in rune {
        for (i, pt) in line.enumerated() {
            // Centre the rune box and flip it so y points up in CG space.
            let local = CGPoint(x: (pt.x - 0.25) * height, y: (0.5 - pt.y) * height)
            if i == 0 { ctx.move(to: local) } else { ctx.addLine(to: local) }
        }
    }
    ctx.strokePath()
    ctx.restoreGState()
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

// MARK: - Emblem

/// Draws the rune ring and Yggdrasil into a square of side `size` centred at `c`.
func drawEmblem(_ ctx: CGContext, center c: CGPoint, size: CGFloat, color: CGColor) {
    ctx.setStrokeColor(color)
    ctx.setFillColor(color)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let s = size / 1024  // all measurements below are authored for a 1024 canvas

    // Rune band: two rules with the 24 runes of the Elder Futhark between them.
    let outer = 420 * s
    let inner = 352 * s
    strokeCircle(ctx, center: c, radius: outer, width: 7 * s)
    strokeCircle(ctx, center: c, radius: inner, width: 7 * s)
    let bandMid = (outer + inner) / 2
    for (i, rune) in futhark.enumerated() {
        let theta = CGFloat.pi / 2 - CGFloat(i) / CGFloat(futhark.count) * 2 * .pi
        let at = point(from: c, angle: theta, length: bandMid)
        drawRune(ctx, rune, center: at, height: 40 * s, rotation: theta - .pi / 2, width: 4.5 * s)
    }

    // Tree, clipped to the inner circle so nothing crosses the band.
    ctx.saveGState()
    let clipR = inner - 10 * s
    ctx.addEllipse(in: CGRect(x: c.x - clipR, y: c.y - clipR, width: clipR * 2, height: clipR * 2))
    ctx.clip()

    let trunkBase = CGPoint(x: c.x, y: c.y - 60 * s)
    let trunkTop = CGPoint(x: c.x, y: c.y + 15 * s)
    strokeLine(ctx, trunkBase, trunkTop, width: 26 * s)

    let crown = BranchStyle(spread: 0.40, ratio: 0.74, depth: 7, tipRadius: 7 * s)
    drawLimbPair(ctx, from: trunkTop, angle: .pi / 2, split: 0.52, length: 100 * s, width: 18 * s, style: crown)

    let roots = BranchStyle(spread: 0.44, ratio: 0.76, depth: 6, tipRadius: 0)
    drawLimbPair(ctx, from: trunkBase, angle: -.pi / 2, split: 0.62, length: 90 * s, width: 16 * s, style: roots)
    ctx.restoreGState()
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

func renderIcon(path: String) {
    let size = 1024
    let ctx = makeContext(size: size, opaque: true)
    let c = CGPoint(x: 512, y: 512)
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [forestCenter, forestEdge] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: 724, options: [.drawsAfterEndLocation])
    drawEmblem(ctx, center: c, size: CGFloat(size), color: gold)
    save(ctx, to: path)
}

func renderEmblem(path: String) {
    let size = 600
    let ctx = makeContext(size: size, opaque: false)
    let side = CGFloat(size) * 1024 / 860  // crop the icon's margin so the ring fills the image
    drawEmblem(ctx, center: CGPoint(x: size / 2, y: size / 2), size: side, color: white)
    save(ctx, to: path)
}

let assets = "Odin/Assets.xcassets"
renderIcon(path: "\(assets)/AppIcon.appiconset/AppIcon.png")
renderEmblem(path: "\(assets)/Emblem.imageset/Emblem.png")
