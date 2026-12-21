import Foundation

/// Where one track stands in ReChord's Automix analysis.
enum ReChordTrackAnalysisState: String, Codable, CaseIterable, Equatable {
    case waiting = "WAITING"
    case analysing = "ANALYSING"
    case analysed = "ANALYSED"
    case refining = "REFINING"
    case failed = "FAILED"
}

/// Both sides of the next transition, for analysis diagnostics.
struct ReChordSmartAnalysis: Equatable, Codable {
    var current: ReChordTrackAnalysisState = .waiting
    var next: ReChordTrackAnalysisState = .waiting
}

/// A span of the playing track, expressed as fractions of its duration.
struct ReChordTransitionWindow: Equatable, Codable {
    let start: Float
    let end: Float
}

/// An Automix blend in flight.
struct ReChordMixBlend: Equatable, Codable {
    /// Wall-clock length of one beat at the tempo the blend is actually playing.
    let beatMs: Float
    /// Monotonic clock anchor for the beat.
    let beatAnchorNanos: Int64
    let playing: Bool
}

/// One side of an Automix blend as the mix popup draws it.
struct ReChordMixDeck: Equatable {
    let title: String
    let artist: String
    let artworkURL: String?
    let bpm: Double
    let key: String
    let durationMs: Int64
    let waveStart: Double
    let waveEnd: Double
    let low: [Float]
    let mid: [Float]
    let high: [Float]
    let analysing: Bool
    let decoding: Bool

    init(
        title: String,
        artist: String,
        artworkURL: String?,
        bpm: Double,
        key: String,
        durationMs: Int64,
        waveStart: Double,
        waveEnd: Double,
        low: [Float] = [],
        mid: [Float] = [],
        high: [Float] = [],
        analysing: Bool = false,
        decoding: Bool = false
    ) {
        self.title = title
        self.artist = artist
        self.artworkURL = artworkURL
        self.bpm = bpm
        self.key = key
        self.durationMs = durationMs
        self.waveStart = waveStart
        self.waveEnd = waveEnd
        self.low = low
        self.mid = mid
        self.high = high
        self.analysing = analysing
        self.decoding = decoding
    }

    func withWave(low: [Float], mid: [Float], high: [Float], start: Double, end: Double) -> Self {
        Self(
            title: title, artist: artist, artworkURL: artworkURL, bpm: bpm, key: key,
            durationMs: durationMs, waveStart: start, waveEnd: end,
            low: low, mid: mid, high: high, analysing: analysing, decoding: decoding
        )
    }

    func withDecoding(_ decoding: Bool) -> Self {
        guard decoding != self.decoding else { return self }
        return Self(
            title: title, artist: artist, artworkURL: artworkURL, bpm: bpm, key: key,
            durationMs: durationMs, waveStart: waveStart, waveEnd: waveEnd,
            low: low, mid: mid, high: high, analysing: analysing, decoding: decoding
        )
    }
}

/// One planned Automix overlap, with each side measured on its own timeline.
struct ReChordMixTransitionView: Equatable {
    let outgoing: ReChordMixDeck
    let incoming: ReChordMixDeck
    let outStart: Double
    let outEnd: Double
    let inStart: Double
    let inEnd: Double
    let beats: Int
    let beatMarks: [Float]
    let fadeOut: [Float]
    let fadeIn: [Float]
    let bassSwapAt: Float

    init(
        outgoing: ReChordMixDeck,
        incoming: ReChordMixDeck,
        outStart: Double,
        outEnd: Double,
        inStart: Double,
        inEnd: Double,
        beats: Int,
        beatMarks: [Float],
        fadeOut: [Float],
        fadeIn: [Float],
        bassSwapAt: Float = -1
    ) {
        self.outgoing = outgoing
        self.incoming = incoming
        self.outStart = outStart
        self.outEnd = outEnd
        self.inStart = inStart
        self.inEnd = inEnd
        self.beats = beats
        self.beatMarks = beatMarks
        self.fadeOut = fadeOut
        self.fadeIn = fadeIn
        self.bassSwapAt = bassSwapAt
    }

    func withDecks(outgoing: ReChordMixDeck, incoming: ReChordMixDeck) -> Self {
        Self(
            outgoing: outgoing, incoming: incoming,
            outStart: outStart, outEnd: outEnd, inStart: inStart, inEnd: inEnd,
            beats: beats, beatMarks: beatMarks, fadeOut: fadeOut, fadeIn: fadeIn,
            bassSwapAt: bassSwapAt
        )
    }
}
