import Foundation

enum ReChordAutoMixArtworkTuning {
    static let startLagAfterSwap = 0.6
    static let windowSeconds = 2.6
    static let minWindowSeconds = 0.8
    static let minPrepareLeadSeconds = 1.5
    private static let linearRevealWeight: Float = 0.25
    static let outgoingEndScale: Float = 1
    static let incomingStartScale: Float = 1
    static let blurStartDP: Float = 20
    static let blurEndProgress: Float = 0.85
    static let blurRadiusSteps = 64
    static let noiseScale: Float = 2.6
    static let noiseSoftness: Float = 0.20
    static let noiseLow: Float = 0.18
    static let noiseHigh: Float = 0.82
    static let noiseSeedSpan: Float = 32
    static let noiseOctaves = 3
    static let canvasPrepareTimeoutMs: Int64 = 4_000
    static let maxProgressExtrapolationSeconds = 0.12
    static let canvasReadyMarginSeconds = 0.05

    static func windowAfter(swap: Double, end: Double, preparedForSeconds: Double) -> ReChordAutoMixArtworkWindow? {
        let remaining = end - swap
        guard remaining >= minWindowSeconds else { return nil }
        let prepareLag = min(max(minPrepareLeadSeconds - preparedForSeconds, 0), remaining - minWindowSeconds)
        let duration = min(windowSeconds, remaining - prepareLag)
        let lag = max(prepareLag, min(startLagAfterSwap, remaining - duration))
        let start = swap + lag
        return ReChordAutoMixArtworkWindow(startSeconds: start, endSeconds: min(end, start + duration))
    }

    static func ease(_ progress: Float) -> Float {
        progress * progress * (3 - 2 * progress)
    }

    static func revealProgress(_ progress: Float) -> Float {
        let smooth = ease(progress)
        return smooth + (progress - smooth) * linearRevealWeight
    }
}

struct ReChordAutoMixVisualTrack: Equatable {
    let identity: ReChordQueueEntryIdentity
    let armedIndex: Int
    let artworkURL: String?
}

enum ReChordAutoMixVisualPhase: String, Codable, Equatable {
    case armed = "ARMED"
    case mixing = "MIXING"
    case completed = "COMPLETED"
    case cancelled = "CANCELLED"
}

struct ReChordAutoMixArtworkWindow: Equatable, Codable {
    let startSeconds: Double
    let endSeconds: Double
}

struct ReChordAutoMixVisualState: Equatable {
    let generation: Int64
    let outgoing: ReChordAutoMixVisualTrack
    let incoming: ReChordAutoMixVisualTrack
    var phase: ReChordAutoMixVisualPhase = .armed
    var overlapStartSeconds: Double?
    var audioSeconds: Double = 0
    var swapSeconds: Double?
    var artworkWindow: ReChordAutoMixArtworkWindow?
    var artworkProgress: Float = 0
    /// Monotonic clock timestamp at which audioSeconds was sampled; zero when unknown.
    var sampledAtNanos: Int64 = 0

    var mixActive: Bool { phase == .mixing }

    func artworkProgressAt(frameNanos: Int64) -> Float {
        guard let window = artworkWindow else { return artworkProgress }
        guard mixActive, artworkProgress < 1, sampledAtNanos != 0, frameNanos != 0 else {
            return artworkProgress
        }
        let span = window.endSeconds - window.startSeconds
        guard span > 0 else { return artworkProgress }
        let ahead = min(max(Double(frameNanos - sampledAtNanos) / 1e9, 0), ReChordAutoMixArtworkTuning.maxProgressExtrapolationSeconds)
        let at = Float(min(max((audioSeconds + ahead - window.startSeconds) / span, 0), 1))
        return max(artworkProgress, at)
    }
}
