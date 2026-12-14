import Foundation

/// Affects only visual time. Audio, hotkeys, displayed seconds, and the
/// network pipeline all continue to run in real time.
enum NotchPace: String, CaseIterable, Codable, Sendable {
    case quick, balanced, relaxed
    var name: String {
        switch self {
        case .quick: "轻快"
        case .balanced: "适中"
        case .relaxed: "舒缓"
        }
    }
    var durationScale: Double {
        switch self {
        case .quick: 1
        case .balanced: 1.36
        case .relaxed: 1.68
        }
    }
}

/// All distances are in display points. The hardware cutout itself never moves.
struct NotchLayout: Equatable {
    let cutout: CGFloat
    let height: CGFloat
    var topAttached: Bool { cutout > 0 }
    var width: CGFloat { cutout + 192 }

    static func fit(screen: CGRect, inset: CGFloat, left: CGRect?, right: CGRect?, scale: CGFloat) -> (
        NotchLayout, CGRect
    ) {
        let attached = inset > 0
        var middle = screen.midX
        var size = attached ? min(210, screen.width * 0.17) : 0
        if attached, let left, let right {
            let gap = right.minX - left.maxX
            if gap > 0 && gap < screen.width / 2 {
                middle = (left.maxX + right.minX) / 2
                size = gap
            }
        }
        let layout = NotchLayout(cutout: size, height: attached ? max(inset, 30) + 1 : 30)
        let x = ((middle - layout.width / 2) * scale).rounded() / scale
        let frame = CGRect(
            x: x, y: screen.maxY - layout.height - (attached ? 0 : 4), width: layout.width, height: layout.height)
        return (layout, frame)
    }
}

/// A continuous damped spring. Solve in elapsed time so a missed refresh, a
/// different refresh rate or a new recording mid-dismissal cannot jump the edge.
struct WingSpring {
    private(set) var x: Double = 0
    private(set) var velocity: Double = 0
    mutating func reset(to width: Double) {
        x = width
        velocity = 0
    }
    mutating func advance(by dt: Double, to target: Double) {
        guard dt > 0 else { return }
        let decay = target > 0 ? 17.5 : 21.5
        let frequency = target > 0 ? 12.4 : 8.0
        let a = x - target
        let b = (velocity + decay * a) / frequency
        let step = frequency * dt
        let envelope = exp(-decay * dt)
        let position = envelope * (a * cos(step) + b * sin(step))
        velocity = envelope * frequency * (b * cos(step) - a * sin(step)) - decay * position
        x = target + position
        if abs(x - target) < 0.012 && abs(velocity) < 0.65 {
            x = target
            velocity = 0
        }
    }
}

enum NotchFace: Int, CaseIterable {
    case preparing, recording, transcribing, polishing, success, warning, cancelled

    var processing: Bool { self == .transcribing || self == .polishing }
    var holdTime: Double? {
        switch self {
        case .success: 0.65
        case .warning: 1.15
        case .cancelled: 0.37
        default: nil
        }
    }
    var label: String {
        switch self {
        case .preparing: "准备录音"
        case .recording: "录音中"
        case .transcribing: "正在转写"
        case .polishing: "正在润色"
        case .success: "听写完成"
        case .warning: "请查看听写结果"
        case .cancelled: "已取消"
        }
    }
    var wing: Double {
        switch self {
        case .preparing, .recording: 78
        case .transcribing, .polishing: 70
        default: 67
        }
    }
}

/// A single timeline per panel. It owns no tasks and reads no microphone data
/// beyond the level samples that the main window already receives.
struct NotchMotion {
    typealias Face = NotchFace
    private(set) var pace: NotchPace = .balanced
    private(set) var reveal = 0.0
    // Start with a little headroom so the outline opens before its contents.
    private var exposure = -0.49
    private var filtered = [CGFloat](repeating: 0, count: 10)
    private var hadPaint = false
    private var scaledAge = 0.0
    private var visualOverrun = 0.0
    var travel: Double { scaledAge }
    var spinning: Double { (ringTime * 10).truncatingRemainder(dividingBy: 8) }
    var spinnerBlend: Double { spinning - floor(spinning) }
    private(set) var face: Face = .preparing
    private(set) var visible = false
    private(set) var closing = false
    private(set) var reduced = false
    private(set) var phaseTime: Double = 0
    private var transition: Double = 1
    private(set) var opacity: Double = 0
    private(set) var wing = 0.0
    private(set) var levels = [CGFloat](repeating: 0, count: 10)
    private(set) var second = 0
    private(set) var oldSecond = 0
    private(set) var digitMix: Double = 1
    private(set) var ringTime: Double = 0
    var spinnerStep: Int { Int(spinning) }
    private var digitStart: Double = 0
    private var phaseStart: Double = 0
    private var last: Double = 0
    private var spring = WingSpring()
    private var origin = [Double](repeating: 0, count: Face.allCases.count)
    private var shown = [Double](repeating: 0, count: Face.allCases.count)

    func weight(_ role: Face) -> Double { shown[role.rawValue] }
    var atRest: Bool {
        !visible || (!closing && scaledAge > 0.405 && digitMix == 1 && (face.processing || face == .preparing))
    }

    var canPause: Bool {
        visible && atRest && (face == .polishing || face == .preparing || reduced)
    }

    static func ease(_ t: Double) -> Double {
        let k = min(1, max(0, t))
        return k * k * (3 - 2 * k)
    }

    mutating func set(
        _ stage: Stage, note: String? = nil, at now: Double, reduced: Bool = false, pace: NotchPace = .balanced
    ) {
        let next: Face
        switch stage {
        case .opening: next = .preparing
        case .recording: next = .recording
        case .speech: next = .transcribing
        case .polishing: next = .polishing
        case .inserting:
            // Inserting includes the clipboard restore delay. Keep the processing
            // symbol until the true outcome instead of flashing another label.
            if visible && face.processing { return }
            next = .transcribing
        case .idle:
            switch note {
            case "已取消": next = .cancelled
            case "已发送到输入位置", "已完成试录", "已保存": next = .success
            default: next = .warning
            }
        }
        let newTake = stage == .opening || (stage == .recording && (!visible || face.holdTime != nil))
        if !visible {
            self = Self()
            shown[next.rawValue] = 1
            last = now
        }
        if newTake {
            levels = Array(repeating: 0, count: 10)
            filtered = levels
            second = 0
            oldSecond = 0
            digitStart = now - 1
        }
        if next == .transcribing { ringTime = 0 }
        if canPause { last = now }
        self.pace = pace
        scaledAge = 0
        visualOverrun = 0
        updateMotionPreference(reduced)
        phaseStart = now
        phaseTime = 0
        transition = 0
        origin = shown
        face = next
        closing = false
        visible = true
    }

    mutating func updateMotionPreference(_ newValue: Bool) {
        guard newValue != reduced else { return }
        reduced = newValue
        if reduced { wing = Face.recording.wing }
        exposure = opacity
        spring.reset(to: wing)
    }

    mutating func advance(to time: Double, elapsed: Double, bars: [CGFloat], refreshInterval: Double? = nil) {
        guard visible else { return }
        let now = max(time, last)
        let dt = now - last
        last = now
        phaseTime = max(0, now - phaseStart)
        let scale = pace.durationScale
        // Bound a single missed frame without slowing the recording clock.
        // A long gap (e.g. waking the screen) should instead catch up.
        let visualDelta: Double
        if let interval = refreshInterval, interval > 0, dt < 0.24 {
            visualDelta = min(dt, max(1.0 / 60, interval * (hadPaint ? 1.9 : 1.0)))
        } else {
            visualDelta = dt
        }
        hadPaint = true
        scaledAge += min(visualDelta, phaseTime) / scale
        if let hold = face.holdTime, phaseTime >= hold {
            closing = true
            visualOverrun += min(visualDelta, phaseTime - hold) / scale
        }
        transition = Self.ease(reduced ? phaseTime / 0.11 : scaledAge / 0.22)
        for phase in Face.allCases {
            let start = origin[phase.rawValue]
            shown[phase.rawValue] = start + ((phase == face ? 1 : 0) - start) * transition
        }
        if reduced {
            opacity = max(0, min(1, opacity + (closing ? -dt : dt) / 0.11))
            wing = Face.recording.wing
        } else {
            // The contents lead the closing edge just enough to stay clear
            // of the camera. Integrate only the portion past the hold time.
            let step = visualDelta / scale
            let closingStep = min(step, max(0, visualOverrun - 0.031))
            spring.advance(by: step - closingStep, to: face.wing)
            spring.advance(by: closingStep, to: 0)
            wing = max(0, spring.x)
            opacity = Self.ease((wing - 2) / 24)
            if closing {
                exposure = max(0, exposure - min(step, visualOverrun) / 0.095)
            } else {
                exposure = min(1, exposure + step / 0.128)
            }
        }
        reveal = reduced ? opacity : opacity * Self.ease(exposure) * Self.ease((wing - 32) / 16)
        if closing && (reduced ? opacity < 0.001 : wing < 0.2) {
            visible = false
            opacity = 0
            reveal = 0
            wing = 0
            return
        }
        // The first display interval can straddle the end of recording.
        // Start the system symbol's cadence at the actual stage transition.
        if face == .transcribing && !reduced { ringTime = scaledAge }
        if elapsed.isFinite {
            let s = Int(max(0, min(999_999, elapsed)))
            if s != second {
                oldSecond = second
                second = s
                digitStart = now
            }
        }
        digitMix = reduced ? 1 : Self.ease((now - digitStart) / (0.19 * scale))
        // Interpolate the existing 65 ms samples with a fast attack and a
        // softer release. A quiet mic settles completely, with no dummy motion.
        for index in levels.indices {
            let source = bars.count - levels.count + index
            let value = bars.indices.contains(source) && bars[source].isFinite ? bars[source] : 0
            let goal: CGFloat = face == .recording ? min(1, max(0, value)) : 0
            // Two cascaded smoothing stages avoid a sharp corner whenever
            // the 65 ms audio sample changes. Keep fast response to speech.
            let tau = goal > filtered[index] ? 0.026 : 0.041
            let d = visualDelta / tau
            let decay = exp(-d)
            let initial = filtered[index] - goal
            let output = goal + (levels[index] - goal + initial * d) * decay
            levels[index] = min(1, max(0, output))
            filtered[index] = goal + initial * decay
        }
    }
}
