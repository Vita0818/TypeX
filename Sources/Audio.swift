@preconcurrency import AVFoundation
import Foundation

// The tap retains only a mono speech stream. No recorder URL or audio files.
final class AudioSink: @unchecked Sendable {
    private let lock = NSLock()
    private let converter: AVAudioConverter
    private let target: AVAudioFormat
    private var samples = [Int16]()
    private var power: Float = 0
    private var conversionFailed = false
    private var closed = false

    init(input: AVAudioFormat) throws {
        guard input.sampleRate > 0, input.channelCount > 0,
            let format = AVAudioFormat(
                commonFormat: .pcmFormatInt16, sampleRate: Double(PCM.rate), channels: 1, interleaved: false),
            let resampler = AVAudioConverter(from: input, to: format)
        else {
            throw TypeXError.problem("没有可用的麦克风，请查看系统声音设置。")
        }
        target = format
        converter = resampler
        converter.primeMethod = .none
    }

    private final class OneBuffer: @unchecked Sendable {
        private var audio: AVAudioPCMBuffer?
        init(_ audio: AVAudioPCMBuffer) { self.audio = audio }
        func next(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
            if let audio {
                self.audio = nil
                status.pointee = .haveData
                return audio
            }
            status.pointee = .noDataNow
            return nil
        }
    }
    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard !closed, buffer.frameLength > 0 else { return }
        guard buffer.format == converter.inputFormat else {
            conversionFailed = true
            return
        }
        let frames = Int(ceil(Double(buffer.frameLength) * target.sampleRate / buffer.format.sampleRate)) + 128
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(frames)) else {
            conversionFailed = true
            return
        }
        let one = OneBuffer(buffer)
        var failure: NSError?
        let status = converter.convert(to: output, error: &failure) { _, flag in one.next(flag) }
        guard status != .error, failure == nil, let channel = output.int16ChannelData?[0] else {
            conversionFailed = true
            return
        }
        collect(channel, length: Int(output.frameLength))
    }
    private func collect(_ p: UnsafePointer<Int16>, length: Int) {
        guard length > 0 else { return }
        var sum: Float = 0
        for i in 0..<length {
            let x = Float(p[i]) / 32768
            sum += x * x
        }
        power = min(1, sqrt(sum / Float(length)) * 9)
        samples.append(contentsOf: UnsafeBufferPointer(start: p, count: length))
    }
    func level() -> Float { lock.withLock { power } }
    func finish() throws -> [Int16] {
        lock.lock()
        defer { lock.unlock() }
        closed = true
        if let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 4096) {
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, out in
                out.pointee = .endOfStream
                return nil
            }
            if status != .error, let p = output.int16ChannelData?[0] {
                collect(p, length: Int(output.frameLength))
            }
        }
        if conversionFailed { throw TypeXError.problem("录音时输入设备发生变化，请检查麦克风后重试。") }
        guard !samples.isEmpty else { throw TypeXError.problem("没有采集到音频，请检查麦克风。") }
        defer { samples = [] }
        return samples
    }
}

actor Microphone {
    private var engine: AVAudioEngine?
    private var capture: AudioSink?
    private var owner: UUID?

    func begin(_ session: UUID) throws -> AudioSink {
        try Task.checkCancellation()
        if let owner { cancel(owner) }
        let audio = AVAudioEngine()
        let node = audio.inputNode
        let input = node.outputFormat(forBus: 0)
        let sink = try AudioSink(input: input)
        node.installTap(onBus: 0, bufferSize: 2048, format: input) { buffer, _ in sink.append(buffer) }
        do {
            audio.prepare()
            try audio.start()
            try Task.checkCancellation()
        } catch {
            node.removeTap(onBus: 0)
            audio.stop()
            throw error
        }
        engine = audio
        capture = sink
        owner = session
        return sink
    }
    func end(_ session: UUID) throws -> [Int16] {
        guard owner == session, let sink = capture else { throw CancellationError() }
        cancel(session)
        return try sink.finish()
    }
    func cancel(_ session: UUID) {
        guard owner == session else { return }
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        owner = nil
        capture = nil
    }
}
