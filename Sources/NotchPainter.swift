import AppKit
import CoreGraphics

/// Render in a flipped AppKit context. The app and the offline preview share
/// exactly this drawing code, including fonts, SF Symbols and cutout geometry.
@MainActor
final class NotchPainter {
    static let signal = NSColor(srgbRed: 1, green: 0.405, blue: 0.19, alpha: 1)
    static let caution = NSColor(srgbRed: 1, green: 0.74, blue: 0.24, alpha: 1)
    static let mint = NSColor(srgbRed: 0.35, green: 0.90, blue: 0.61, alpha: 1)
    private(set) var symbolNames: [NotchFace: String] = [:]
    private let symbols: [NotchFace: Glyph]

    /// Resolve SF Symbols once at high resolution. Drawing a variable system
    /// image for every scale or angle otherwise re-rasterizes it during transitions.
    private struct Glyph {
        let image: CGImage
        let size: CGSize
        @MainActor init?(_ symbol: NSImage) {
            let factor: CGFloat = 4
            size = symbol.size
            guard
                let raster = CGContext(
                    data: nil, width: Int(ceil(symbol.size.width * factor)),
                    height: Int(ceil(symbol.size.height * factor)), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return nil }
            raster.scaleBy(x: factor, y: factor)
            raster.translateBy(x: 0, y: symbol.size.height)
            raster.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: raster, flipped: true)
            symbol.draw(
                in: CGRect(origin: .zero, size: symbol.size), from: .zero, operation: .sourceOver, fraction: 1,
                respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            guard let rendered = raster.makeImage() else { return nil }
            image = rendered
        }
    }
    private let numbers: [Character: NSAttributedString]
    private let cell: CGSize
    private let colon: CGFloat
    private var displayedSecond = -1
    private var digits = [Character]()
    private var oldDigits = [Character]()

    init() {
        let base = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        let rounded =
            base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 12.5) } ?? base
        numbers = Dictionary(
            uniqueKeysWithValues: "0123456789:".map {
                (
                    $0,
                    NSAttributedString(
                        string: String($0), attributes: [.foregroundColor: NSColor.white, .font: rounded])
                )
            })
        cell = numbers["0"]!.size()
        colon = numbers[":"]!.size().width
        let specs: [(NotchFace, [String], CGFloat, NSColor)] = [
            (.transcribing, ["progress.indicator", "arrow.triangle.2.circlepath"], 15.0, .white),
            (.polishing, ["wand.and.sparkles", "wand.and.stars"], 16.0, .white),
            (.success, ["checkmark"], 14.5, Self.mint),
            (.cancelled, ["xmark"], 12.5, NSColor(white: 0.84, alpha: 1)),
            (.warning, ["exclamationmark.circle.fill"], 15, Self.caution),
        ]
        var images = [NotchFace: Glyph]()
        for (face, names, size, tint) in specs {
            let config = NSImage.SymbolConfiguration(pointSize: size, weight: face == .success ? .bold : .semibold)
                .applying(.init(paletteColors: [tint]))
            for name in names {
                // Apple supplies every stroke of both symbols. Use the variable
                // rendering of progress.indicator to highlight a pair of spokes.
                let source: NSImage?
                if name == "progress.indicator" {
                    source = NSImage(
                        systemSymbolName: name, variableValue: 0.25, accessibilityDescription: face.label)
                } else {
                    source = NSImage(systemSymbolName: name, accessibilityDescription: face.label)
                }
                guard let image = source?.withSymbolConfiguration(config), let glyph = Glyph(image) else {
                    continue
                }
                images[face] = glyph
                symbolNames[face] = name
                break
            }
        }
        symbols = images
    }

    func supports(_ face: NotchFace) -> Bool { symbols[face] != nil }

    /// Two inverse curves join the top edge. The base rounds off tangentially
    /// against the bottom, so the outline remains continuous at every width.
    static func shape(_ rect: CGRect, attached: Bool) -> CGPath {
        if !attached {
            let radius = min(rect.width, rect.height) / 2
            return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        let l = rect.minX
        let r = rect.maxX
        let t = rect.minY
        let b = rect.maxY
        let corner = min(14, rect.height * 0.43, rect.width * 0.4)
        let lip = min(7, rect.height * 0.22)
        let outline = CGMutablePath()
        outline.move(to: CGPoint(x: l - lip, y: t))
        outline.addCurve(
            to: CGPoint(x: l, y: t + lip), control1: CGPoint(x: l - lip * 0.31, y: t),
            control2: CGPoint(x: l, y: t + lip * 0.31))
        outline.addLine(to: CGPoint(x: l, y: b - corner))
        outline.addCurve(
            to: CGPoint(x: l + corner, y: b), control1: CGPoint(x: l, y: b - corner * 0.30),
            control2: CGPoint(x: l + corner * 0.30, y: b))
        outline.addLine(to: CGPoint(x: r - corner, y: b))
        outline.addCurve(
            to: CGPoint(x: r, y: b - corner), control1: CGPoint(x: r - corner * 0.30, y: b),
            control2: CGPoint(x: r, y: b - corner * 0.30))
        outline.addLine(to: CGPoint(x: r, y: t + lip))
        outline.addCurve(
            to: CGPoint(x: r + lip, y: t), control1: CGPoint(x: r, y: t + lip * 0.31),
            control2: CGPoint(x: r + lip * 0.31, y: t))
        outline.closeSubpath()
        return outline
    }

    func draw(_ s: NotchMotion, layout: NotchLayout, scale: CGFloat) {
        guard s.visible, s.opacity > 0, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let mid = layout.width / 2
        let half = layout.cutout / 2
        let wing = CGFloat(s.wing)
        let h = layout.height
        let y = h / 2
        let inset = layout.topAttached ? 0 : 1
        let rect = CGRect(
            x: mid - half - wing, y: CGFloat(inset), width: layout.cutout + 2 * wing,
            height: h - CGFloat(inset * 2))
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let shape = Self.shape(rect, attached: layout.topAttached)
        ctx.addPath(shape)
        ctx.setFillColor(NSColor.black.withAlphaComponent(s.opacity).cgColor)
        ctx.fillPath()
        let reveal = s.reveal
        guard reveal > 0.001 else { return }
        ctx.addPath(shape)
        ctx.clip()
        let travel = s.reduced ? 0.0 : (1 - reveal) * 2
        let armCenter = wing * 0.5 + 0.5 - travel
        let left = mid - half - armCenter
        let right = mid + half + armCenter
        ctx.setAlpha(reveal)
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: mid - half, height: h))
        clock(s, center: CGPoint(x: left, y: y), scale: scale, in: ctx, alpha: reveal)
        ctx.restoreGState()
        ctx.clip(to: CGRect(x: mid + half, y: 0, width: layout.width - mid - half, height: h))

        let meterWeight = s.weight(.recording) + s.weight(.preparing)
        if meterWeight > 0.001 {
            let squeeze = s.reduced ? 1 : 0.55 + meterWeight * 0.45
            let stride: CGFloat = 4.85 * squeeze
            let barWidth: CGFloat = 2.65
            ctx.setAlpha(reveal * meterWeight)
            let color = Self.signal.blended(withFraction: s.weight(.preparing) * 0.65, of: .white) ?? Self.signal
            ctx.setFillColor(color.cgColor)
            for (index, level) in s.levels.enumerated() {
                let height = barWidth + min(16.5, pow(level, 0.77) * 18) * meterWeight
                let x = right + (CGFloat(index) - 4.5) * stride
                let bar = CGRect(x: x - barWidth / 2, y: y - height / 2, width: barWidth, height: height)
                ctx.addPath(
                    CGPath(roundedRect: bar, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
                )
            }
            ctx.fillPath()
        }
        for face in NotchFace.allCases {
            let weight = s.weight(face)
            guard weight > 0.002, supports(face) else { continue }
            let entering = s.face == face
            let alpha = weight
            let pop = entering ? 1 - pow(1 - weight, 1.65) : weight
            var z = s.reduced ? 1 : 0.72 + 0.28 * pop
            if entering && !s.reduced && face == .success {
                z += 0.042 * sin(.pi * min(1, s.travel / 0.31))
            }
            let rise = s.reduced ? 0 : (1 - weight) * (entering ? 2.5 : -2.5)
            guard let image = symbols[face] else { continue }
            let stable = weight > 0.999 && s.travel > 0.4
            let cx = stable ? snap(right, scale) : right
            let cy = stable ? snap(y + rise, scale) : y + rise
            let size = CGSize(width: image.size.width * z, height: image.size.height * z)
            let frame = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
            ctx.saveGState()
            ctx.translateBy(x: cx, y: cy)
            ctx.interpolationQuality = .high

            func stamp(_ angle: CGFloat, _ mix: CGFloat) {
                guard mix > 0 else { return }
                ctx.saveGState()
                ctx.rotate(by: angle)
                ctx.scaleBy(x: 1, y: -1)
                ctx.setAlpha(reveal * alpha * mix)
                ctx.draw(image.image, in: frame)
                ctx.restoreGState()
            }

            if face == .transcribing && !s.reduced {
                if symbolNames[face] == "progress.indicator" {
                    // Interpolate the brightness of adjacent SF Symbol positions.
                    // Their spokes coincide, so the silhouette stays upright.
                    ctx.setBlendMode(.plusLighter)
                    let angle = CGFloat(s.spinnerStep) * .pi / 4
                    stamp(angle, 1 - s.spinnerBlend)
                    stamp(angle + .pi / 4, s.spinnerBlend)
                } else {
                    stamp(s.ringTime * 2 * .pi / 1.1, 1)
                }
            } else {
                stamp(0, 1)
            }
            ctx.restoreGState()
        }
    }

    private func snap(_ v: CGFloat, _ scale: CGFloat) -> CGFloat { (v * scale).rounded() / scale }

    private func clock(_ s: NotchMotion, center: CGPoint, scale: CGFloat, in ctx: CGContext, alpha: Double) {
        if displayedSecond != s.second {
            displayedSecond = s.second
            digits = Array(durationText(Double(s.second)))
            oldDigits = Array(durationText(Double(s.oldSecond)))
        }
        let old = oldDigits
        let tw = cell.width * CGFloat(digits.count - 1) + colon
        let dotX = snap(center.x - (tw + 13) / 2 + 3.5, scale)
        let cy = snap(center.y, scale)
        let dot = CGRect(x: dotX - 3.25, y: cy - 3.25, width: 6.5, height: 6.5)
        let recording = s.weight(.recording)
        if recording > 0.001 && !s.reduced {
            let loudness = s.levels.suffix(3).max() ?? 0
            let expansion = 1 + 1.95 * loudness
            ctx.setFillColor(Self.signal.withAlphaComponent(0.14).cgColor)
            ctx.setAlpha(alpha * recording)
            ctx.fillEllipse(in: dot.insetBy(dx: -expansion, dy: -expansion))
        }
        let dotMix = s.weight(.preparing) + recording
        if dotMix > 0.001 {
            let tone =
                Self.signal.blended(
                    withFraction: min(1, max(0, 1 - recording)), of: NSColor(white: 0.72, alpha: 1)) ?? Self.signal
            ctx.setAlpha(alpha * dotMix)
            ctx.setFillColor(tone.cgColor)
            ctx.fillEllipse(in: dot)
        }
        var x = snap(center.x - tw / 2 + 6.5 * dotMix, scale)
        let top = snap(cy - cell.height / 2, scale)
        for (i, digit) in digits.enumerated() {
            let cellWidth = (digit == ":" ? colon : cell.width)
            let changed = old.count == digits.count && old[i] != digit && s.digitMix < 1
            if changed {
                ctx.setAlpha(alpha * (1 - s.digitMix))
                numbers[old[i]]?.draw(at: CGPoint(x: snap(x, scale), y: top - 4 * s.digitMix))
            }
            let mix = changed ? s.digitMix : 1
            ctx.setAlpha(alpha * mix)
            numbers[digit]?.draw(at: CGPoint(x: snap(x, scale), y: top + 4 * (1 - mix)))
            x += cellWidth
        }
    }
}
