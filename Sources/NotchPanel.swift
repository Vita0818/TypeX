import AppKit
import QuartzCore

@MainActor
private final class NotchView: NSView {
    let painter = NotchPainter()
    var layout = NotchLayout(cutout: 0, height: 30)
    var motion = NotchMotion()
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    #if TYPEX_TEST
        private(set) var paintCount = 0
        private(set) var paintTimes: [CFTimeInterval] = []
        private(set) var costs: [Double] = []
    #endif
    override func draw(_ dirtyRect: NSRect) {
        #if TYPEX_TEST
            paintCount += 1
            let start = CACurrentMediaTime()
            paintTimes.append(start)
            defer { costs.append((CACurrentMediaTime() - start) * 1000) }
        #endif
        NSGraphicsContext.current?.cgContext.clear(dirtyRect)
        painter.draw(motion, layout: layout, scale: window?.backingScaleFactor ?? 2)
    }
}

/// Keep a single non-activating surface for the entire dictation. The window
/// never changes width during the animation; only its painted outline moves.
@MainActor
final class NotchPanel: NSObject {
    private let panel = NSPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let meter = NotchView()
    private weak var model: Session?
    private var link: CADisplayLink?
    private var peak: Float = 60
    private var selectedRate: Float = 0
    private var reduce = false
    private var previewTask: Task<Void, Never>?
    private var previewModel: Session?

    override init() {
        super.init()
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.isRestorable = false
        panel.contentView = meter
        meter.wantsLayer = true
        meter.setAccessibilityElement(true)
        meter.setAccessibilityRole(.staticText)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(screenChanged(_:)),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    @objc private func screenChanged(_ event: Notification) {
        guard link != nil else { return }
        guard position() else {
            hide()
            return
        }
        meter.motion.updateMotionPreference(reduce)
        meter.needsDisplay = true
        tuneRate()
    }

    private func position() -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else {
            return false
        }
        let (layout, frame) = NotchLayout.fit(
            screen: screen.frame, inset: screen.safeAreaInsets.top,
            left: screen.auxiliaryTopLeftArea, right: screen.auxiliaryTopRightArea,
            scale: screen.backingScaleFactor)
        meter.layout = layout
        peak = Float(max(30, screen.maximumFramesPerSecond))
        reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        return true
    }

    // Only the HUD is exercised. A preview never starts the audio or network pipeline.
    func preview(for session: Session) {
        guard !session.busy, session.prefs.notch else { return }
        stopPreview()
        let sample = Session(preview: true)
        sample.prefs.notchPace = session.prefs.notchPace
        previewModel = sample
        previewTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            @MainActor func step(_ stage: Stage, _ note: String? = nil) {
                sample.stage = stage
                present(sample, note)
            }
            do {
                step(.opening)
                try await Task.sleep(for: .milliseconds(130))
                step(.recording)
                for i in 0..<22 {
                    try await Task.sleep(for: .milliseconds(65))
                    sample.elapsed = Double(i + 1) * 0.065
                    sample.bars.removeFirst()
                    sample.bars.append(0.68 * abs(sin(0.65 * Double(i))) + 0.08)
                }
                step(.speech)
                try await Task.sleep(for: .milliseconds(1260))
                step(.polishing)
                try await Task.sleep(for: .milliseconds(840))
                step(.idle, "已完成试录")
            } catch { return }
        }
    }

    private func stopPreview() {
        previewTask?.cancel()
        previewTask = nil
        previewModel = nil
    }

    func display(_ session: Session, _ note: String?) {
        stopPreview()
        present(session, note)
    }

    private func present(_ session: Session, _ note: String?) {
        guard session.prefs.notch else {
            hide()
            return
        }
        model = session
        let fresh = link == nil
        if fresh && !position() { return }
        let now = CACurrentMediaTime()
        meter.motion.set(
            session.stage, note: note, at: now, reduced: reduce, pace: session.prefs.notchPace ?? .balanced)
        meter.setAccessibilityLabel(note ?? meter.motion.face.label)
        if fresh {
            meter.needsDisplay = true
            panel.orderFrontRegardless()
            let driver = panel.displayLink(target: self, selector: #selector(refresh(_:)))
            link = driver
            tuneRate()
            driver.add(to: .main, forMode: .common)
        }
        tuneRate()
    }

    private func tuneRate() {
        guard let link else { return }
        let paused = meter.motion.canPause
        if link.isPaused != paused { link.isPaused = paused }
        guard !paused else { return }
        let rate = min(
            peak, reduce ? 30 : (meter.motion.atRest || ProcessInfo.processInfo.isLowPowerModeEnabled ? 60 : 120))
        guard selectedRate != rate else { return }
        selectedRate = rate
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(30, rate), maximum: rate, preferred: rate)
    }

    @objc private func refresh(_ sender: CADisplayLink) {
        guard let session = model, session.prefs.notch else {
            hide()
            return
        }
        let interval = max(sender.targetTimestamp - sender.timestamp, 1.0 / Double(max(1, selectedRate)))
        meter.motion.advance(
            to: sender.targetTimestamp, elapsed: session.elapsed, bars: session.bars, refreshInterval: interval)
        guard meter.motion.visible else {
            hide()
            return
        }
        tuneRate()
        meter.needsDisplay = true
    }

    private func hide() {
        stopPreview()
        link?.invalidate()
        link = nil
        selectedRate = 0
        panel.orderOut(nil)
        meter.motion = NotchMotion()
        model = nil
    }

    #if TYPEX_TEST
        var isPreviewing: Bool { previewModel != nil }
        var running: Bool { link != nil && panel.isVisible }
        var surfaceID: ObjectIdentifier { ObjectIdentifier(meter) }
        var shapeFrame: NSRect { panel.frame }
        var current: NotchMotion { meter.motion }
        var drawCount: Int { meter.paintCount }
        var paintTimes: [CFTimeInterval] { meter.paintTimes }
        var costs: [Double] { meter.costs }
        var viewSize: CGSize { meter.bounds.size }
        var ignoresInput: Bool { panel.ignoresMouseEvents && !panel.isKeyWindow }
        var activeRate: Float { link?.isPaused == true ? 0 : selectedRate }
    #endif
}
