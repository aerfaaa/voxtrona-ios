/*
 * Translated from ReChord's shared/playback/smart/TransitionPlanner.kt.
 * Original planning logic is from Orchard and licensed under AGPL-3.0-or-later.
 * This derivative remains subject to AGPL-3.0-or-later as part of the
 * combined ReChord work (GPL-3.0-or-later), consistent with AGPLv3 section 13.
 * Distributed WITHOUT ANY WARRANTY.
 */

import Foundation

/// Pure timing helpers shared by ReChord's transition planners.
enum ReChordTransitionPlannerSupport {
    /// The deepest an incoming song may be cued, as a fraction of its duration.
    static let maxIncomingSkipFraction = 0.25

    /// Deepest permitted cue point; an unknown duration is intentionally unbounded.
    static func latestIncomingCue(length: Double) -> Double {
        guard length.isFinite, length > 0 else { return .infinity }
        return length * maxIncomingSkipFraction
    }

    /// Selects the incoming mix-in candidate or stored mix-in time and snaps it
    /// to a nearby downbeat, matching TransitionPlanner.kt.
    static func incomingMixInPoint(
        analysis: ReChordTrackAnalysis,
        latest: Double = .infinity
    ) -> Double? {
        let beatSeconds: Double
        if analysis.beatInterval.isFinite, analysis.beatInterval > 0 {
            beatSeconds = analysis.beatInterval
        } else if analysis.bpm.isFinite, analysis.bpm > 0 {
            beatSeconds = 60.0 / analysis.bpm
        } else {
            beatSeconds = 0
        }

        let tolerance = max(0.5, beatSeconds * 2)
        let rankedCandidate = ReChordTransitionPolicy.rankMixInCandidates(analysis)
            .first(where: { $0.time <= latest })?.time
        let target = [rankedCandidate, analysis.mixInTime].compactMap { $0 }
            .first(where: { $0.isFinite && $0 > 0 && $0 <= latest })

        guard let target else { return nil }
        return ReChordTransitionPolicy.nearestValue(
            analysis.downbeats,
            target: target,
            tolerance: tolerance
        ).flatMap { $0 <= latest ? $0 : nil } ?? target
    }

    /// The first audible point of the incoming recording.
    static func incomingAudibleStart(_ analysis: ReChordTrackAnalysis) -> Double {
        ReChordTransitionPolicy.audibleStartOf(analysis)
    }

    /// Start-point fallback used by the full transition planner.
    static func incomingStartPoint(_ analysis: ReChordTrackAnalysis) -> Double {
        [analysis.audibleStartTime, analysis.pickupTime, analysis.firstBeat]
            .compactMap { $0 }
            .first(where: { $0.isFinite && $0 >= 0 }) ?? 0
    }
}
