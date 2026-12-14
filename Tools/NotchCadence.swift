import AppKit
import QuartzCore

@main @MainActor enum Bench {
    static func main() async throws {
        _ = NSApplication.shared
        let session = Session(preview: true)
        let panel = NotchPanel()
        func change(_ stage: Stage, note: String? = nil) {
            session.stage = stage
            panel.display(session, note)
        }
        func stats(_ phase: String, start: Double, end: Double) {
            let ids = panel.paintTimes.indices.filter {
                panel.paintTimes[$0] >= start && panel.paintTimes[$0] < end
            }
            let times = ids.map { panel.paintTimes[$0] }
            let costs = ids.map { panel.costs[$0] }.sorted()
            let gaps = zip(times, times.dropFirst()).map { ($1 - $0) * 1000 }.sorted()
            func pct(_ values: [Double], _ p: Double) -> Double {
                values.isEmpty ? -1 : values[Int((Double(values.count - 1) * p).rounded())]
            }
            print(
                String(
                    format: "%@ draws=%d duration=%.2fs median=%.2f p95=%.2f max=%.2f ms, draw cost p95=%.3fms",
                    phase as NSString, Int32(times.count), end - start, pct(gaps, 0.5), pct(gaps, 0.95),
                    pct(gaps, 1), pct(costs, 0.95)))
        }
        let t0 = CACurrentMediaTime()
        change(.opening)
        try await Task.sleep(for: .milliseconds(115))
        change(.recording)
        for i in 0..<29 {
            session.elapsed = Double(i) * 0.065
            session.bars.removeFirst()
            session.bars.append(abs(sin(Double(i) * 0.61)) * 0.87)
            try await Task.sleep(for: .milliseconds(65))
        }
        let t1 = CACurrentMediaTime()
        change(.speech)
        try await Task.sleep(for: .milliseconds(1950))
        let t2 = CACurrentMediaTime()
        change(.polishing)
        try await Task.sleep(for: .milliseconds(775))
        change(.inserting)
        try await Task.sleep(for: .milliseconds(190))
        let t3 = CACurrentMediaTime()
        change(.idle, note: "已完成试录")
        try await Task.sleep(for: .milliseconds(1450))
        let t4 = CACurrentMediaTime()
        print("First paint ms", (panel.paintTimes.first.map { $0 - t0 } ?? -1) * 1000)
        stats("enter", start: t0, end: t0 + 0.44)
        stats("record", start: t0 + 0.44, end: t1)
        stats("stop", start: t1, end: t1 + 0.46)
        stats("spin", start: t1 + 0.55, end: t2)
        stats("toPen", start: t2, end: t2 + 0.44)
        stats("staticPen", start: t2 + 0.57, end: t3)
        stats("exit", start: t3, end: t4)
        print("Closed", !panel.running)
    }
}
