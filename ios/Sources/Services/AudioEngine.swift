import AVFoundation
import Foundation

struct PrecisionBand: Codable, Identifiable {
    var id = UUID()
    var frequency: Float = 1000
    var gain: Float = 0
    var bandwidth: Float = 1
}

struct FadeEnvelope {
    let duration: TimeInterval
    private(set) var elapsed: TimeInterval = 0
    private var started: TimeInterval?
    init(duration: TimeInterval, now: TimeInterval) {
        self.duration = max(0, duration)
        started = now
    }
    func fraction(at now: TimeInterval) -> Double {
        guard duration > 0 else { return 1 }
        let running = started.map { max(0, now - $0) } ?? 0
        return min(1, max(0, (elapsed + running) / duration))
    }
    mutating func pause(at now: TimeInterval) {
        guard let started else { return }
        elapsed = min(duration, elapsed + max(0, now - started))
        self.started = nil
    }
    mutating func resume(at now: TimeInterval) {
        if started == nil { started = now }
    }
}

struct ScheduleLedger {
    private var valid = Set<UUID>()
    private var completed = Set<UUID>()
    mutating func register() -> UUID {
        let token = UUID()
        valid.insert(token)
        return token
    }
    mutating func complete(_ token: UUID) {
        if valid.contains(token) { completed.insert(token) }
    }
    func isComplete(_ token: UUID?) -> Bool {
        token.map { completed.contains($0) } ?? false
    }
    mutating func retire(_ token: UUID) {
        valid.remove(token)
        completed.remove(token)
    }
    mutating func invalidate() { valid.removeAll(); completed.removeAll() }
}

struct TransitionPolicy {
    enum EndAction: Equatable { case wait, commitPrepared, repeatCurrent, advance, stop }
    static func endAction(ended: Bool, prepared: Bool, repeatOne: Bool, hasNext: Bool) -> EndAction {
        guard ended else { return .wait }
        if prepared { return .commitPrepared }
        if repeatOne { return .repeatCurrent }
        return hasNext ? .advance : .stop
    }
    static func fadeDuration(requested: Double, remaining: Double, currentDuration: Double,
                             nextDuration: Double, speed: Double) -> Double? {
        guard requested > 0, remaining > 0, speed > 0,
              remaining <= min(requested * speed, min(currentDuration / 2, nextDuration / 2)) else { return nil }
        return remaining / speed
    }
    static func compatible(_ a: AVAudioFormat, _ b: AVAudioFormat) -> Bool {
        a.sampleRate == b.sampleRate && a.channelCount == b.channelCount && a.commonFormat == b.commonFormat
    }
}

struct SoundSettings: Codable {
    static let frequencies: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]

    // ReChord's 12-band starting curves adapted to this app's 10-band EQ.
    // The 6 kHz and 12 kHz intermediate points are omitted to match the
    // existing native AVAudioUnitEQ centre frequencies.
    static let presets: [String: [Float]] = [
        "Flat": [0,0,0,0,0,0,0,0,0,0],
        "Acoustic": [3,2.5,1.5,1,0,1.5,2,2.5,2,1],
        "Bass Boost": [6,5.5,4,2.5,1,0,0,0,0,0],
        "Bass Cut": [-6,-5.5,-4,-2.5,-1,0,0,0,0,0],
        "Vocal": [-3,-2.5,-1.5,0,1.5,3.5,3.5,2.5,0.5,-1],
        "Treble Boost": [0,0,0,0,0,0,1,2,4,5],
        "Treble Cut": [0,0,0,0,0,0,-1,-2,-4,-5],
        "Loudness": [6,5,3.5,1.5,0,-1.5,-1.5,0,3,5],
        "Spoken Word": [-5,-4.5,-2.5,0,2,4,3.5,2.5,0,-2.5],
        "Electronic": [5.5,4.5,3,0.5,-1,0,0.5,1.5,3.5,4],
        "Rock": [4.5,3.5,2.5,0.5,-1,-1.5,0,1.5,3,3.5],
        "Hip-Hop": [6,5.5,4,2,0,-1,0,1,2.5,2.5],
        "Jazz": [3,2.5,1.5,0.5,0,1,1.5,1.5,2,2.5],
        "Classical": [3,2.5,2,1,0,0,0.5,1.5,2.5,3],
        "Small Speakers": [5,4.5,4,3,1.5,0.5,0,-0.5,-1.5,-2],
        "Late Night": [3,2.5,1,0.5,0,1.5,1.5,0.5,-1.5,-3],
        "Pop": [-1,2,4,4,2,0,-1,-1,1,2]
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
    private var fade: (old: Int, envelope: FadeEnvelope)?
    private(set) var playing = false
    private var prepared: AVAudioFile?
    private var ledgers = [ScheduleLedger(), ScheduleLedger()]
    private var activeTokens = [UUID?](repeating: nil, count: 2)
    private var preparedToken: UUID?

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
            if cursor + Int64(count) == file.length {
                let token = register(index)
                activeTokens[index] = token
                nodes[index].scheduleSegment(file, startingFrame: cursor, frameCount: count, at: nil,
                                             completionCallbackType: .dataPlayedBack) { [weak self] _ in
                    Task { @MainActor in self?.complete(token, on: index) }
                }
            } else {
                nodes[index].scheduleSegment(file, startingFrame: cursor, frameCount: count, at: nil)
            }
            cursor += Int64(count)
        }
    }
    private func register(_ index: Int) -> UUID {
        ledgers[index].register()
    }
    private func complete(_ token: UUID, on index: Int) {
        ledgers[index].complete(token)
    }
    private func clearDeck(_ index: Int) {
        ledgers[index].invalidate()
        activeTokens[index] = nil
        nodes[index].stop()
        mixers[index].outputVolume = 1
    }
    func load(_ url: URL, at seconds: Double = 0, autoplay: Bool) throws {
        let file = try AVAudioFile(forReading: url)
        stop()
        engine.stop()
        active = 0
        files = [file, nil]
        connect(0, file: file)
        connect(1, file: file)
        let requestedFrame = seconds * file.processingFormat.sampleRate
        let lastFrame = Double(max(0, file.length - 1))
        startFrame = AVAudioFramePosition(max(0, min(requestedFrame, lastFrame)))
        schedule(0, file: file, seconds: seconds)
        mixers[0].outputVolume = 1
        if autoplay { try play() }
    }
    func play() throws {
        guard files[active] != nil else { return }
        try activate()
        nodes[active].play()
        if let fade { nodes[fade.old].play() }
        if var current = fade {
            current.envelope.resume(at: ProcessInfo.processInfo.systemUptime)
            fade = current
        }
        playing = true
    }
    func pause() {
        guard playing else { return }
        nodes.forEach { $0.pause() }
        playing = false
        if var current = fade {
            current.envelope.pause(at: ProcessInfo.processInfo.systemUptime)
            fade = current
        }
    }
    func stop() {
        for index in 0..<2 { clearDeck(index) }
        playing = false
        fade = nil
        prepared = nil
        preparedToken = nil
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
    var ended: Bool {
        if ledgers[active].isComplete(activeTokens[active]) { return true }
        return duration > 0 && rawPosition >= duration
    }
    func prepareNext(_ url: URL) -> Bool {
        guard prepared == nil, let current = files[active], let next = try? AVAudioFile(forReading: url),
              TransitionPolicy.compatible(current.processingFormat, next.processingFormat) else { return false }
        prepared = next
        let index = active
        let token = register(index)
        preparedToken = token
        nodes[index].scheduleFile(next, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.complete(token, on: index) }
        }
        return true
    }
    func commitPrepared() {
        guard let next = prepared, let old = files[active] else { return }
        startFrame -= old.length
        files[active] = next
        if let oldToken = activeTokens[active] {
            ledgers[active].retire(oldToken)
        }
        activeTokens[active] = preparedToken
        preparedToken = nil
        prepared = nil
    }
    func seek(_ seconds: Double) throws {
        guard let file = files[active] else { return }
        let wasPlaying = playing
        stop()
        let requestedFrame = seconds * file.processingFormat.sampleRate
        let lastFrame = Double(max(0, file.length - 1))
        startFrame = AVAudioFramePosition(max(0, min(requestedFrame, lastFrame)))
        schedule(active, file: file, seconds: seconds)
        mixers[active].outputVolume = 1
        if wasPlaying { try play() }
    }
    func transition(to url: URL, seconds: Double) throws -> Bool {
        let nextFile = try AVAudioFile(forReading: url)
        guard playing, seconds > 0, let oldFile = files[active],
              TransitionPolicy.compatible(oldFile.processingFormat, nextFile.processingFormat) else { return false }
        if let fade { clearDeck(fade.old); self.fade = nil }
        mixers[active].outputVolume = 1
        let next = 1 - active
        clearDeck(next)
        files[next] = nextFile
        schedule(next, file: nextFile, seconds: 0)
        mixers[next].outputVolume = 0
        nodes[next].play()
        fade = (active, FadeEnvelope(duration: seconds, now: ProcessInfo.processInfo.systemUptime))
        active = next
        startFrame = 0
        return true
    }
    func updateFade() {
        if spatialEnabled && spatialSettings.orbit && !spatialSettings.positionLocked {
            let angle = ProcessInfo.processInfo.systemUptime * 0.4
            let radius = max(1, abs(spatialSettings.z))
            spatialMixer.position = AVAudio3DPoint(x: Float(sin(angle)) * radius, y: spatialSettings.y, z: Float(-cos(angle)) * radius)
        }
        guard playing, let fade else { return }
        let fraction = fade.envelope.fraction(at: ProcessInfo.processInfo.systemUptime)
        mixers[active].outputVolume = Float(fraction)
        mixers[fade.old].outputVolume = Float(1 - fraction)
        if fraction >= 1 {
            clearDeck(fade.old)
            files[fade.old] = nil
            self.fade = nil
        }
    }
}
