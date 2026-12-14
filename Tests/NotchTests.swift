import AppKit
import Foundation

@MainActor
enum NotchTests {
    static func check() {
        let expect = OfflineTests.expect
        let bounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let (layout, frame) = NotchLayout.fit(
            screen: bounds, inset: 32,
            left: .init(x: 0, y: 950, width: 663.5, height: 32),
            right: .init(x: 848.5, y: 950, width: 663.5, height: 32), scale: 2)
        expect(
            layout.cutout == 185 && frame.midX == 756 && frame.maxY == 982, "native cutout and retina alignment")
        let (flat, external) = NotchLayout.fit(
            screen: .init(x: -195, y: 982, width: 1920, height: 1080), inset: 0, left: nil, right: nil, scale: 1)
        expect(
            !flat.topAttached && external.midX == 765 && external.maxY == 2058, "external display compact island")
        let fitter = NotchLayout.fit(screen: bounds, inset: 35, left: nil, right: nil, scale: 2)
        expect(fitter.0.cutout > 0 && fitter.1.height == 36, "safe area fallback")
        let painter = NotchPainter()
        expect(
            [NotchFace.transcribing, .polishing, .success, .warning, .cancelled].allSatisfy {
                painter.supports($0)
            }, "system icons available")
        expect(
            ["progress.indicator", "arrow.triangle.2.circlepath"].contains(
                painter.symbolNames[.transcribing] ?? ""), "Apple transcription symbol")
        expect(
            ["wand.and.sparkles", "wand.and.stars"].contains(painter.symbolNames[.polishing] ?? ""),
            "Apple polish symbol")
        print("SF Symbols:", painter.symbolNames[.transcribing] ?? "", painter.symbolNames[.polishing] ?? "")
        var m = NotchMotion()
        m.set(.opening, at: 0)
        m.advance(to: 0.035, elapsed: 0, bars: [])
        let first = m.wing
        expect(first > 0 && first < 40, "starts at camera edge")
        m.set(.recording, at: 0.035)
        expect(m.wing == first, "opening to recording is uninterrupted")
        m.advance(to: 0.044, elapsed: 0, bars: [1])
        expect(m.levels[9] > 0 && m.levels[9] < 0.5 && m.levels[0] == 0, "interpolated attack")
        m.advance(to: 0.6, elapsed: 0.6, bars: [1])
        expect(abs(m.wing - 78) < 0.1 && m.levels.last! > 0.99, "settled live meter")
        m.advance(to: 0.61, elapsed: 0.61, bars: [0])
        expect(m.levels.last! > 0.7 && m.levels.last! < 1, "release has no stair step")
        m.advance(to: 1.001, elapsed: 1.001, bars: [.infinity, -1, .nan])
        expect(
            m.levels.allSatisfy { $0.isFinite && $0 < 0.01 } && m.second == 1 && m.oldSecond == 0
                && m.digitMix == 0, "quiet input and digit rollover")
        m.set(.speech, at: 1.01)
        m.advance(to: 1.11, elapsed: 1.01, bars: [])
        expect(m.weight(.transcribing) > 0 && m.weight(.recording) > 0, "waveform to transcription handoff")
        m.advance(to: 1.7, elapsed: 1.01, bars: [])
        expect(
            m.face == .transcribing && m.weight(.transcribing) == 1 && m.atRest,
            "transcription icon with low-rate idle")
        var probe = m
        let i = probe.spinnerStep
        let startMix = probe.spinnerBlend
        probe.advance(to: 1.716, elapsed: 1.01, bars: [])
        expect(
            probe.spinnerStep == i && probe.spinnerBlend > startMix && probe.spinnerBlend < 1,
            "continuous sub-spoke intensity at 60 Hz")
        probe.advance(to: 1.70 + 0.1 * NotchPace.balanced.durationScale, elapsed: 1.01, bars: [])
        expect(
            probe.spinnerStep == (i + 1) % 8 && abs(probe.spinnerBlend - startMix) < 0.0001,
            "exactly one native spoke per period")
        probe.set(.polishing, at: 1.84)
        let stop = probe.spinnerStep
        probe.advance(to: 2.73, elapsed: 1.01, bars: [])
        expect(probe.spinnerStep == stop && probe.canPause, "no cycling during polish")
        m.set(.polishing, at: 1.70)
        m.advance(to: 1.78, elapsed: 1.01, bars: [])
        expect(
            m.face == .polishing && abs(m.weight(.transcribing) + m.weight(.polishing) - 1) < 0.0001,
            "only one indicator during the handoff")
        m.set(.inserting, at: 1.8)
        expect(m.face == .polishing, "no transient inserting label")
        m.set(.idle, note: "已发送到输入位置", at: 1.9)
        m.advance(to: 2.2, elapsed: 1.01, bars: [])
        expect(m.face == .success && m.visible, "success holds before closing")
        m.advance(to: 2.5, elapsed: 1.01, bars: [])
        m.advance(to: 2.57, elapsed: 1.01, bars: [])
        expect(m.closing && m.reveal < 1 && m.wing > 65, "text fades before cutout masks it")
        m.advance(to: 2.67, elapsed: 1.01, bars: [])
        expect(m.closing && m.wing > 0 && m.wing < 67, "animated dismissal")
        let edge = m.wing
        m.set(.opening, at: 2.67)
        expect(
            m.visible && !m.closing && m.wing == edge && m.second == 0, "rapid restart continues from current edge"
        )
        m.advance(to: 3.4, elapsed: 0, bars: [])
        expect(m.visible && m.face == .preparing, "old dismissal cannot hide new take")
        m.set(.idle, note: "已取消", at: 3.4)
        m.advance(to: 4.36, elapsed: 0, bars: [])
        expect(m.face == .cancelled && !m.visible, "cancel cleanup")
        m.set(.idle, note: "未自动上屏，请从历史复制", at: 5)
        m.advance(to: 5.9, elapsed: 0, bars: [])
        expect(m.visible && m.face == .warning, "failed insertion never shows success")
        var quiet = NotchMotion()
        quiet.set(.recording, at: 0, reduced: true)
        quiet.advance(to: 0.051, elapsed: 2, bars: [])
        expect(
            quiet.wing == 78 && quiet.opacity > 0 && quiet.opacity < 1 && quiet.digitMix == 1,
            "Reduce Motion avoids time and geometry animation")
        quiet.set(.speech, at: 0.052, reduced: true)
        quiet.set(.inserting, at: 0.1, reduced: true)
        expect(quiet.face == .transcribing, "no polish route when disabled")
        quiet.advance(to: 0.15, elapsed: 2, bars: [])
        expect(quiet.wing == 78, "no displacement between reduced-motion states")
        quiet.updateMotionPreference(false)
        quiet.advance(to: 0.16, elapsed: 2, bars: [])
        expect(quiet.wing > 75, "changing system motion preference preserves position")
        var interrupted = NotchMotion()
        interrupted.set(.recording, at: 0)
        interrupted.advance(to: 0.008, elapsed: 0, bars: [], refreshInterval: 1.0 / 120)
        interrupted.advance(to: 0.105, elapsed: 1.01, bars: [], refreshInterval: 1.0 / 120)
        expect(
            interrupted.wing < 10 && interrupted.second == 1, "a stall cannot skip the entrance or slow the timer")
        var openingTimes = [Double]()
        for pace in NotchPace.allCases {
            var hud = NotchMotion()
            hud.set(.recording, at: 0, pace: pace)
            var revealFrames = 0
            var entrance = 0.0
            var highestStep = 0.0
            for i in 1...90 {
                let before = hud.wing
                let t = Double(i) / 120
                hud.advance(to: t, elapsed: t, bars: [], refreshInterval: 1.0 / 120)
                if hud.reveal > 0 && hud.reveal < 1 { revealFrames += 1 }
                if hud.wing >= 78 * 0.95 && entrance == 0 { entrance = t }
                highestStep = max(highestStep, abs(hud.wing - before))
            }
            openingTimes.append(entrance)
            print(
                "Pace", pace.rawValue, "95% s", entrance, "reveal frames", revealFrames, "max delta", highestStep)
            expect(revealFrames >= 14 && highestStep < 6, "gradual content reveal " + pace.rawValue)
            hud.set(.idle, note: "已完成试录", at: 0.75, pace: pace)
            for i in 1...160 { hud.advance(to: 0.75 + Double(i) / 120, elapsed: 0.75, bars: []) }
            expect(!hud.visible, "completed dismissal " + pace.rawValue)
        }
        expect(
            openingTimes[0] < openingTimes[1] && openingTimes[1] < openingTimes[2]
                && (0.215...0.235).contains(openingTimes[1]), "ordered durations and balanced default")
        var cfg = Preferences()
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let legacy = try! encoder.encode(cfg)
        let decoded = try! decoder.decode(Preferences.self, from: legacy)
        expect(
            decoded.notchPace == nil && !String(decoding: legacy, as: UTF8.self).contains("notchPace"),
            "no change to legacy configuration")
        cfg.notchPace = .relaxed
        let stored = try! decoder.decode(Preferences.self, from: encoder.encode(cfg))
        expect(stored.notchPace == .relaxed, "pace persistence")
        func sample(_ hz: Int) -> Double {
            var spring = WingSpring()
            for _ in 0..<(hz / 10) { spring.advance(by: 1 / Double(hz), to: 78) }
            return spring.x
        }
        expect(abs(sample(60) - sample(120)) < 0.0001, "refresh-independent response")
    }

    static func live() async throws {
        _ = NSApplication.shared
        let expect = OfflineTests.expect
        let sample = Session(preview: true)
        let panel = NotchPanel()
        let surface = panel.surfaceID
        func step(_ stage: Stage, _ text: String? = nil) {
            sample.stage = stage
            panel.display(sample, text)
        }
        sample.prefs.notchPace = .relaxed
        panel.preview(for: sample)
        try await Task.sleep(for: .milliseconds(230))
        expect(
            panel.isPreviewing && panel.current.pace == .relaxed && sample.stage == .idle
                && sample.entries.isEmpty, "isolated preview with selected pace")
        sample.prefs.notchPace = nil
        step(.opening)
        expect(!panel.isPreviewing && panel.current.pace == .balanced, "real start supersedes preview")
        try await Task.sleep(for: .milliseconds(70))
        step(.recording)
        let frame = panel.shapeFrame
        for n in 0..<24 {
            sample.elapsed = Double(n) * 0.065
            sample.bars.removeFirst()
            sample.bars.append(abs(sin(Double(n) * 0.61)) * 0.75)
            try await Task.sleep(for: .milliseconds(65))
        }
        print(
            "Test surface", frame, "meter size", panel.viewSize, "draws", panel.drawCount, "top rate",
            panel.activeRate)
        expect(panel.ignoresInput, "non-activating panel")
        expect(panel.viewSize == frame.size && panel.running, "real view fills panel")
        expect(
            panel.drawCount > 12 && panel.current.wing > 77 && panel.current.second == 1,
            "display-linked live rendering")
        step(.speech)
        try await Task.sleep(for: .milliseconds(730))
        expect(panel.current.face == .transcribing && panel.activeRate <= 60, "processing uses low display rate")
        step(.polishing)
        try await Task.sleep(for: .milliseconds(830))
        expect(panel.shapeFrame == frame && panel.surfaceID == surface, "panel and view are stable")
        expect(
            panel.current.face == .polishing && panel.activeRate == 0,
            "static polishing symbol pauses display link")
        let painted = panel.drawCount
        try await Task.sleep(for: .milliseconds(100))
        expect(painted == panel.drawCount, "static symbol stays still")
        step(.inserting)
        try await Task.sleep(for: .milliseconds(120))
        step(.idle, "已发送到输入位置")
        try await Task.sleep(for: .milliseconds(710))
        step(.opening)
        try await Task.sleep(for: .milliseconds(460))
        expect(panel.running && panel.current.face == .preparing, "real interruption")
        step(.idle, "已取消")
        try await Task.sleep(for: .milliseconds(980))
        expect(!panel.running && panel.activeRate == 0, "display link released after close")
        sample.prefs.notch = false
        step(.recording)
        expect(!panel.running, "disabled panel does not start")
        print("Live HUD checks:", OfflineTests.count)
    }
}
