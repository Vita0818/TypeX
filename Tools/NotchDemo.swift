import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Deterministic, silent capture from the actual panel renderer. The background
/// and audio levels are synthetic. No screen or microphone access is used.
@main @MainActor
enum NotchDemo {
    static let fps = 60
    static let scale: CGFloat = 3
    static let width = 1536, height = 336
    static let duration = 8
    static func main() throws {
        _ = NSApplication.shared
        let args = CommandLine.arguments
        let folder = URL(fileURLWithPath: args[1], isDirectory: true)
        let movie = args.contains("--movie")
        let pace: NotchPace =
            args.contains("--relaxed") ? .relaxed : (args.contains("--quick") ? .quick : .balanced)
        let flat = args.contains("--flat")
        let reduced = args.contains("--reduced")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let selected = [
            0: "start", 26: "growing", 42: "open", 90: "voiced", 105: "recording", 128: "peak", 195: "endVoice",
            205: "mix",
            238: "speech", 291: "speech2", 299: "change", 329: "polish", 373: "insertion", 402: "done",
            427: "closing", 472: "closed",
        ]
        let layout = NotchLayout(cutout: flat ? 0 : 185, height: flat ? 30 : 33)
        let painter = NotchPainter()
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        let environment = NSGraphicsContext(cgContext: ctx, flipped: true)
        let backdrop = makeBackdrop(layout, space: space)
        let w = CGFloat(width) / scale
        var motion = NotchMotion()
        var levels = Array(repeating: CGFloat(0), count: 32)
        var nextSample: Double = 0.52
        for frame in 0..<(fps * duration) {
            let time = Double(frame) / Double(fps)
            switch frame {
            case 21: motion.set(.opening, at: time, reduced: reduced, pace: pace)
            case 30: motion.set(.recording, at: time, reduced: reduced, pace: pace)
            case 201: motion.set(.speech, at: time, reduced: reduced, pace: pace)
            case 294: motion.set(.polishing, at: time, reduced: reduced, pace: pace)
            case 359: motion.set(.inserting, at: time, reduced: reduced, pace: pace)
            case 384: motion.set(.idle, note: "已发送到输入位置", at: time, reduced: reduced, pace: pace)
            default: break
            }
            if time >= nextSample && frame < 201 {
                levels.removeFirst()
                let v = nextSample - 0.52
                let peaks: [Double] = [0.14, 0.37, 0.54, 0.83, 1.22, 1.49, 1.81, 2.03, 2.27, 2.55, 2.67]
                var energy = 0.006
                for (i, p) in peaks.enumerated() {
                    let a = 0.38 + 0.38 * pow(sin(Double(i) * 3.94 + 0.32), 2)
                    energy += a * exp(-pow((v - p) / (i.isMultiple(of: 2) ? 0.071 : 0.094), 2))
                }
                levels.append(energy * (0.78 + 0.2 * cos(93 * v)))
                nextSample += 0.065
            }
            motion.advance(to: time, elapsed: max(0, min(time - 0.5, 2.85)), bars: levels)
            if !movie && selected[frame] == nil { continue }
            autoreleasepool {
                ctx.saveGState()
                ctx.draw(backdrop, in: CGRect(x: 0, y: 0, width: width, height: height))
                ctx.translateBy(x: 0, y: CGFloat(height))
                ctx.scaleBy(x: scale, y: -scale)
                ctx.translateBy(x: (w - layout.width) / 2, y: flat ? 4 : 0)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = environment
                painter.draw(motion, layout: layout, scale: scale)
                NSGraphicsContext.restoreGraphicsState()
                ctx.restoreGState()
                if let name = selected[frame] {
                    let file = folder.appendingPathComponent(name + ".png")
                    let out = CGImageDestinationCreateWithURL(
                        file as CFURL, UTType.png.identifier as CFString, 1, nil)!
                    CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
                    precondition(CGImageDestinationFinalize(out))
                }
                if movie {
                    let bytes = Data(bytesNoCopy: ctx.data!, count: width * height * 4, deallocator: .none)
                    FileHandle.standardOutput.write(bytes)
                }
            }
        }
    }

    private static func makeBackdrop(_ layout: NotchLayout, space: CGColorSpace) -> CGImage {
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: scale, y: -scale)
        let w = CGFloat(width) / scale
        let h = CGFloat(height) / scale
        func wash(_ colors: [(CGFloat, CGFloat, CGFloat)], _ p: CGPoint, _ q: CGPoint) {
            let shades = colors.map { CGColor(red: $0.0, green: $0.1, blue: $0.2, alpha: 1) }
            let g = CGGradient(colorsSpace: space, colors: shades as CFArray, locations: nil)!
            ctx.drawLinearGradient(
                g, start: p, end: q, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        wash(
            [(0.25, 0.38, 0.66), (0.48, 0.67, 0.92), (0.75, 0.76, 0.92)], CGPoint(x: 5, y: 80),
            CGPoint(x: 460, y: 0))
        ctx.saveGState()
        ctx.move(to: CGPoint(x: 70, y: h))
        ctx.addCurve(
            to: CGPoint(x: w, y: 0), control1: CGPoint(x: w * 0.63, y: h), control2: CGPoint(x: w * 0.65, y: 30))
        ctx.addLine(to: CGPoint(x: w, y: h))
        ctx.closePath()
        ctx.clip()
        wash(
            [(0.85, 0.87, 0.98), (0.45, 0.64, 0.95), (0.31, 0.4, 0.76)], CGPoint(x: 400, y: 58),
            CGPoint(x: 430, y: 132))
        ctx.restoreGState()
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: w, height: layout.topAttached ? 32 : 25))
        wash([(0.77, 0.83, 0.93), (0.86, 0.9, 0.98), (0.9, 0.9, 0.98)], CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0))
        ctx.restoreGState()
        if layout.topAttached {
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(
                NotchPainter.shape(
                    CGRect(x: (w - layout.cutout) / 2, y: 0, width: layout.cutout, height: 32), attached: true))
            ctx.fillPath()
        }
        return ctx.makeImage()!
    }
}
