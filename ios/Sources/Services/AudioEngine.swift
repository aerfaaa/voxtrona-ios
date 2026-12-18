import AVFoundation
import Foundation

struct PrecisionBand: Codable, Identifiable {
    var id = UUID()
    var frequency: Float = 1000
    var gain: Float = 0
    var bandwidth: Float = 1
}

struct SoundSettings: Codable {
    static let frequencies: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let presets: [String: [Float]] = [
        "Flat": [0,0,0,0,0,0,0,0,0,0],
        "Rock": [5,4,2,-1,-2,0,3,5,5,4],
        "Pop": [-1,2,4,4,2,0,-1,-1,1,2],
        "Jazz": [4,3,1,2,-2,-2,0,2,3,4],
        "Classical": [4,3,2,1,-2,-2,0,2,3,4]
    ]
    var gains = Array(repeating: Float(0), count: 10)
    var preamp: Float = 0
    var bass: Float = 0
    var treble: Float = 0
    var reverb: Float = 0
    var speed: Float = 1
    var pitch: Float = 0
    var bypass = false
    var crossfade: Double = 0
    var precision: [PrecisionBand] = []
    var spatial = false
    var headTracking = false
    var orbit = false
    var positionLocked = false
    var x: Float = 0
    var y: Float = 0
    var z: Float = -2
    var custom: [String: [Float]] = [:]
    static func safeGain(preamp: Float, gains: [Float], bass: Float, treble: Float) -> Float {
        // Conservative headroom for overlapping filters.
        min(preamp, -min(90, gains.reduce(0) { $0 + max(0, $1) } + max(0, bass) + max(0, treble)))
    }
}

@MainActor final class AudioEngine {
    private let engine = AVAudioEngine()
    private let nodes = [AVAudioPlayerNode(), AVAudioPlayerNode()]
    private let mixers = [AVAudioMixerNode(), AVAudioMixerNode()]
    private let bus = AVAudioMixerNode()
    private let eq = AVAudioUnitEQ(numberOfBands: 16)
    private let reverb = AVAudioUnitReverb()
    private let pitch = AVAudioUnitTimePitch()
    private let spatialMixer = AVAudioMixerNode()
    private let environment = AVAudioEnvironmentNode()
    private var spatialEnabled = false
    private var spatialSettings = SoundSettings()
    private var files: [AVAudioFile?] = [nil, nil]
    private var active = 0
    private var startFrame: AVAudioFramePosition = 0
    private var fade: (old: Int, start: TimeInterval, length: Double)?
    private(set) var playing = false
    private var pauseTime: TimeInterval?
    private var prepared: AVAudioFile?

    init() {
        engine.attach(bus)
        engine.attach(eq)
        engine.attach(reverb)
        engine.attach(pitch)
        engine.attach(spatialMixer)
        engine.attach(environment)
        engine.connect(spatialMixer, to: environment, format: nil)
        for i in 0..<2 {
            engine.attach(nodes[i])
            engine.attach(mixers[i])
            engine.connect(mixers[i], to: bus, format: nil)
        }
        engine.connect(bus, to: eq, format: nil)
        // Each deck is connected when its file format is known.
        engine.connect(eq, to: reverb, format: nil)
        engine.connect(reverb, to: pitch, format: nil)
        engine.connect(pitch, to: engine.mainMixerNode, format: nil)
        reverb.loadFactoryPreset(.mediumRoom)
    }
    func configure(_ s: SoundSettings) {
        spatialSettings = s
        spatialMixer.sourceMode = .pointSource
        spatialMixer.position = AVAudio3DPoint(x: s.x, y: s.y, z: s.z)
        if #available(iOS 18.0, *) { environment.isListenerHeadTrackingEnabled = s.spatial && s.headTracking }
        for i in 0..<10 {
            let band = eq.bands[i]
            band.filterType = .parametric
            band.frequency = SoundSettings.frequencies[i]
            band.bandwidth = 1
            band.gain = s.gains.indices.contains(i) ? max(-12, min(12, s.gains[i])) : 0
            band.bypass = s.bypass
        }
        for (i, type, frequency, gain) in [(10, AVAudioUnitEQFilterType.lowShelf, Float(100), s.bass), (11, .highShelf, 8000, s.treble)] {
            eq.bands[i].filterType = type
            eq.bands[i].frequency = frequency
            eq.bands[i].gain = gain
            eq.bands[i].bypass = s.bypass
        }
        for i in 0..<4 {
            let band = eq.bands[12 + i]
            if i < s.precision.count {
                let p = s.precision[i]
                band.filterType = .parametric
                band.frequency = p.frequency
                band.gain = p.gain
                band.bandwidth = p.bandwidth
                band.bypass = s.bypass
            } else { band.bypass = true }
        }
        eq.globalGain = s.bypass ? 0 : SoundSettings.safeGain(preamp: s.preamp, gains: s.gains + s.precision.map(\.gain), bass: s.bass, treble: s.treble)
        reverb.wetDryMix = s.bypass ? 0 : s.reverb
        pitch.rate = s.speed
        pitch.pitch = s.pitch
        engine.mainMixerNode.outputVolume = 1
    }
    func setSpatialRoute(_ enabled: Bool) {
        guard enabled != spatialEnabled else { return }
        engine.stop()
        engine.disconnectNodeOutput(pitch)
        engine.disconnectNodeOutput(environment)
        if enabled {
            engine.connect(pitch, to: spatialMixer, format: nil)
            engine.connect(environment, to: engine.mainMixerNode, format: nil)
        } else {
            engine.connect(pitch, to: engine.mainMixerNode, format: nil)
        }
        spatialEnabled = enabled
    }
    private func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        if !engine.isRunning { try engine.start() }
    }
    private func connect(_ index: Int, file: AVAudioFile) {
        engine.disconnectNodeOutput(nodes[index])
        engine.connect(nodes[index], to: mixers[index], format: file.processingFormat)
    }
    private func schedule(_ index: Int, file: AVAudioFile, seconds: Double) {
        let frame = min(max(0, AVAudioFramePosition(seconds * file.processingFormat.sampleRate)), max(0, file.length - 1))
        // Schedule in chunks to support files longer than UInt32 frames.
        var cursor = frame
        while cursor < file.length {
            let count = AVAudioFrameCount(min(Int64(UInt32.max), file.length - cursor))
            nodes[index].scheduleSegment(file, startingFrame: cursor, frameCount: count, at: nil)
            cursor += Int64(count)
        }
    }
    func load(_ url: URL, at seconds: Double = 0, autoplay: Bool) throws {
        let file = try AVAudioFile(forReading: url)
        stop()
        engine.stop()
        active = 0
        files = [file, nil]
        connect(0, file: file)
        startFrame = AVAudioFramePosition(max(0, min(seconds * file.processingFormat.sampleRate, Double(max(0, file.length - 1)))))
        schedule(0, file: file, seconds: seconds)
        mixers[0].outputVolume = 1
        if autoplay { try play() }
    }
    func play() throws {
        guard files[active] != nil else { return }
        try activate()
        nodes[active].play()
        if let fade { nodes[fade.old].play() }
        if let pauseTime, let current = fade { fade = (current.old, current.start + ProcessInfo.processInfo.systemUptime - pauseTime, current.length) }
        pauseTime = nil
        playing = true
    }
    func pause() {
        nodes.forEach { $0.pause() }
        playing = false
        pauseTime = ProcessInfo.processInfo.systemUptime
    }
    func stop() {
        nodes.forEach { $0.stop() }
        playing = false
        fade = nil
        pauseTime = nil
        prepared = nil
    }
    var duration: Double {
        guard let file = files[active], file.processingFormat.sampleRate > 0 else { return 0 }
        return Double(file.length) / file.processingFormat.sampleRate
    }
    var rawPosition: Double {
        guard let file = files[active] else { return 0 }
        let rate = file.processingFormat.sampleRate
        guard rate > 0 else { return 0 }
        let node = nodes[active]
        let elapsed: Double
        if let time = node.lastRenderTime, let sample = node.playerTime(forNodeTime: time), sample.sampleRate > 0 {
            elapsed = Double(sample.sampleTime) / sample.sampleRate
        } else { elapsed = 0 }
        return max(0, Double(startFrame) / rate + elapsed)
    }
    var position: Double { min(duration, rawPosition) }
    func prepareNext(_ url: URL) -> Bool {
        guard prepared == nil, let current = files[active], let next = try? AVAudioFile(forReading: url),
              current.processingFormat.sampleRate == next.processingFormat.sampleRate,
              current.processingFormat.channelCount == next.processingFormat.channelCount,
              current.processingFormat.commonFormat == next.processingFormat.commonFormat else { return false }
        prepared = next
        nodes[active].scheduleFile(next, at: nil)
        return true
    }
    func commitPrepared() {
        guard let next = prepared, let old = files[active] else { return }
        startFrame -= old.length
        files[active] = next
        prepared = nil
    }
    func seek(_ seconds: Double) throws {
        guard let file = files[active] else { return }
        let wasPlaying = playing
        stop()
        startFrame = AVAudioFramePosition(max(0, min(seconds * file.processingFormat.sampleRate, Double(max(0, file.length - 1)))))
        schedule(active, file: file, seconds: seconds)
        mixers[active].outputVolume = 1
        if wasPlaying { try play() }
    }
    func transition(to url: URL, seconds: Double) throws {
        let nextFile = try AVAudioFile(forReading: url)
        guard seconds > 0, let oldFile = files[active],
              oldFile.processingFormat.sampleRate == nextFile.processingFormat.sampleRate,
              oldFile.processingFormat.channelCount == nextFile.processingFormat.channelCount else {
            try load(url, autoplay: true)
            return
        }
        if let fade { nodes[fade.old].stop(); self.fade = nil }
        let next = 1 - active
        nodes[next].stop()
        files[next] = nextFile
        connect(next, file: nextFile)
        schedule(next, file: nextFile, seconds: 0)
        mixers[next].outputVolume = 0
        nodes[next].play()
        fade = (active, ProcessInfo.processInfo.systemUptime, seconds)
        active = next
        startFrame = 0
    }
    func updateFade() {
        if spatialEnabled && spatialSettings.orbit && !spatialSettings.positionLocked {
            let angle = ProcessInfo.processInfo.systemUptime * 0.4
            let radius = max(1, abs(spatialSettings.z))
            spatialMixer.position = AVAudio3DPoint(x: Float(sin(angle)) * radius, y: spatialSettings.y, z: Float(-cos(angle)) * radius)
        }
        guard playing, let fade else { return }
        let fraction = min(1, (ProcessInfo.processInfo.systemUptime - fade.start) / fade.length)
        mixers[active].outputVolume = Float(fraction)
        mixers[fade.old].outputVolume = Float(1 - fraction)
        if fraction >= 1 {
            nodes[fade.old].stop()
            files[fade.old] = nil
            self.fade = nil
        }
    }
}
