import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Build each iconset slot directly from the transparent full-resolution master.
// Pre-rendering the supplied SVG preserves its SVG filters on macOS versions
// whose system SVG decoder renders <use> or feGaussianBlur differently.
let dest = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let master = URL(fileURLWithPath: CommandLine.arguments[2])
try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
func load(_ url: URL) -> CGImage {
    guard let input = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(input, 0, nil),
        image.width == 1024, image.height == 1024
    else { fatalError("Invalid 1024pt app icon master") }
    return image
}
let full = load(master)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
// The full-size glass strokes are smaller than a pixel in Finder's list.
// Align each small capsule to the pixel grid and retain a light gap. 64 px
// and up use the SVG directly, including all of its refraction layers.
func compact(_ ctx: CGContext, size: Int) {
    let tiny = size == 16
    let factor = CGFloat(size) / 16
    ctx.saveGState()
    ctx.scaleBy(x: factor, y: factor)
    func fill(_ path: CGPath, _ colors: [CGColor], _ start: CGPoint, _ end: CGPoint) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
        ctx.drawLinearGradient(
            gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }
    let tile = CGPath(
        roundedRect: CGRect(x: 1.5, y: 1.5, width: 13, height: 13), cornerWidth: 3.1, cornerHeight: 3.1,
        transform: nil)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -0.34 * factor), blur: 0.45 * factor,
        color: CGColor(red: 0.08, green: 0.24, blue: 0.16, alpha: 0.3))
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.addPath(tile)
    ctx.fillPath()
    ctx.restoreGState()
    fill(
        tile, [CGColor(gray: 1, alpha: 1), CGColor(red: 0.91, green: 0.975, blue: 0.947, alpha: 1)],
        CGPoint(x: 5, y: 13), CGPoint(x: 11, y: 1))
    let centers: [CGFloat] = tiny ? [3.5, 5.5, 8, 10.5, 12.5] : [4, 6, 8, 10, 12]
    let heights: [CGFloat] = [3.7, 5.4, 8.2, 3.1, 6.8]
    for (i, x) in centers.enumerated() {
        let width: CGFloat = tiny ? (i == 2 ? 1.65 : 1.12) : 1.20
        let h = heights[i]
        let rect = CGRect(x: x - width / 2, y: 8 - h / 2, width: width, height: h)
        let wave = CGPath(roundedRect: rect, cornerWidth: width / 2, cornerHeight: width / 2, transform: nil)
        fill(
            wave,
            [
                CGColor(red: 0.30, green: 0.91, blue: 0.65, alpha: 1),
                CGColor(red: 0.075, green: 0.79, blue: 0.46, alpha: 1),
                CGColor(red: 0.02, green: 0.68, blue: 0.40, alpha: 1),
            ],
            CGPoint(x: x, y: rect.maxY), CGPoint(x: x, y: rect.minY))
    }
    ctx.restoreGState()
}
var cache = [Int: Data]()
for pt in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let side = pt * factor
        let url = dest.appendingPathComponent("icon_\(pt)x\(pt)" + (factor == 2 ? "@2x" : "") + ".png")
        if side == 1024 {
            try FileManager.default.copyItem(at: master, to: url)
            continue
        }
        if let existing = cache[side] {
            try existing.write(to: url)
            continue
        }
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        if side <= 32 {
            compact(context, size: side)
        } else {
            context.draw(full, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(output, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(output))
        cache[side] = try Data(contentsOf: url)
    }
}
