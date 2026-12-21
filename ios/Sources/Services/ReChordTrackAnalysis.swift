/*
 * Translated from ReChord's shared/playback/smart/TrackAnalysis.kt.
 * That source was ported from Orchard and is licensed under AGPL-3.0-or-later.
 * This derivative file remains subject to AGPL-3.0-or-later as part of the
 * combined ReChord work (GPL-3.0-or-later), consistent with AGPLv3 section 13.
 * Copyright (C) 2026 SFG545 (Orchard); ReChord adaptation copyright belongs
 * to the ReChord contributors. Distributed WITHOUT ANY WARRANTY.
 */

import Foundation

/// Offline analysis for one track, measured on that track's own timeline.
struct ReChordTrackAnalysis: Equatable {
    var status: String = ""
    var trackID: String = ""
    var duration: Double = 0
    var bpm: Double = 0
    var beatInterval: Double = 0
    var beatConfidence: Double = 0
    var downbeats: [Double] = []
    var phraseBoundaries: [Double] = []
    var firstBeat: Double = 0
    var key: String = ""
    var keyConfidence: Double = 0
    var audibleStartTime: Double?
    var pickupTime: Double?
    var introEndTime: Double = 0
    var contentEndTime: Double = 0
    var outroStartTime: Double = 0
    var mixInTime: Double = 0
    var mixOutTime: Double = 0
    var mixInCandidates: [ReChordMixCandidate] = []
    var mixOutCandidates: [ReChordMixCandidate] = []
    var energyCurve: [ReChordEnergySample] = []
    var lowEnergyCurve: [ReChordEnergySample] = []
    var vocalActivityMask: [Double] = []
    var vocalProbability: Double = 0
    var headBeats: ReChordBeatSide?
    var tailBeats: ReChordBeatSide?
    var vocalWindows: [ReChordCurveWindow] = []
    var levelWindows: [ReChordCurveWindow] = []

    var isUsable: Bool { status == Self.statusReady && bpm > 0 }
    static let statusReady = "ready"
}

struct ReChordEnergySample: Equatable {
    let time: Double
    let energy: Double
}

struct ReChordMixCandidate: Equatable {
    let time: Double
    let score: Double
    let type: String
}

struct ReChordRankedMixCandidate: Equatable {
    let time: Double
    let score: Double
    let type: String
    let rankScore: Double
    let discardedMusicSeconds: Double
    let measured: Bool

    init(time: Double, score: Double, type: String, rankScore: Double,
         discardedMusicSeconds: Double = 0, measured: Bool = true) {
        self.time = time
        self.score = score
        self.type = type
        self.rankScore = rankScore
        self.discardedMusicSeconds = discardedMusicSeconds
        self.measured = measured
    }
}

struct ReChordMixOutAnchor: Equatable {
    let time: Double
    let type: String
    let discardedMusicSeconds: Double
}

enum ReChordTransitionTier: String, Codable, Equatable {
    case beatmatched = "BEATMATCHED"
    case djAssisted = "DJ_ASSISTED"
    case plainCrossfade = "PLAIN_CROSSFADE"
}

struct ReChordTransitionPolicyVerdict: Equatable {
    let tier: ReChordTransitionTier
    let reasons: [String]
    let beatConfidence: Double
}

struct ReChordBeatSide: Equatable {
    let beats: [Double]
    let downbeats: [Double]
    let bpm: Double
    let confidence: Double
}

/// A sampled window over a track's timeline.
struct ReChordCurveWindow: Equatable {
    let startTime: Double
    let frameRate: Double
    let values: [Float]

    var endTime: Double {
        startTime + Double(values.count) / frameRate
    }
}

extension ReChordTrackAnalysis {
    static let levelFrameRate = 10.0

    static func levelFromRMS(_ rms: Double) -> Double {
        rms <= 1e-3 ? 0 : min(max((20 * log10(rms) + 60) / 60, 0), 1)
    }

    static func rmsFromLevel(_ level: Double) -> Double {
        level <= 0 ? 0 : pow(10, (level * 60 - 60) / 20)
    }
}
