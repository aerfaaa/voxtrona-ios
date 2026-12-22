/*
 * Translated from ReChord's shared/playback/smart/TransitionPlanner.kt.
 * Original planning logic is from Orchard and licensed under AGPL-3.0-or-later.
 * This derivative remains subject to AGPL-3.0-or-later as part of the
 * combined ReChord work (GPL-3.0-or-later), consistent with AGPLv3 section 13.
 * Distributed WITHOUT ANY WARRANTY.
 */

import Foundation


/// Crossfade mode selected by the listener.
enum ReChordCrossfadeMode: Equatable {
    case standard
    case smart
}

struct ReChordTransitionTrackInfo: Equatable {
    let id: String
    let durationMilliseconds: Int64
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var albumID: String = ""
}

enum ReChordTransitionStyle: Equatable {
    case equalPower
    case gapless
    case djBlend
    case djFilter
}

enum ReChordFilterTransitionVariant: Equatable {
    case sweep
    case bassHandoff
    case echoRide
}

enum ReChordWsolaPlanResult: Equatable {
    case refused(reason: String)
    case planned(
        tier: ReChordTransitionTier,
        beatConfidence: Double,
        mixOutType: String,
        vocalClash: Bool,
        transitionStart: Double,
        transitionEnd: Double,
        overlapSeconds: Double,
        beats: Int,
        fadeBeats: Int,
        handoffFraction: Double,
        bedPosition: Double,
        bassSwapFraction: Double,
        filterSweep: Double,
        outgoingBPM: Double,
        incomingBPM: Double,
        stretchRatio: Double,
        incomingCueTime: Double,
        incomingDropTime: Double,
        incomingHandoffTime: Double,
        incomingResumeTime: Double
    )
}

/// The planner's output in outgoing-track timeline seconds.
struct ReChordTransitionPlan: Equatable {
    static let handoffFraction = 0.5
    static let bedPosition = 0.5
    static let echoRepeats = 5

    var shouldStart = false
    var markerVisible = false
    var blocked = false
    var reason = ""
    var transitionStart = 0.0
    var transitionEnd = 0.0
    var fadeSeconds = 0.0
    var transitionStyle = ReChordTransitionStyle.equalPower
    var incomingCueTime = 0.0
    var incomingHandoffTime = 0.0
    var incomingPlaybackRate = 1.0
    var outgoingPlaybackRate = 1.0
    var handoffStartSeconds = 0.0
    var handoffDuration = 0.0
    var pickupSeconds = 0.0
    var transitionBeats = 0
    var bassSwap = false
    var handoffFraction = ReChordTransitionPlan.handoffFraction
    var bedPosition = ReChordTransitionPlan.bedPosition
    var bassSwapFraction = 0.7
    var filterSweep = 0.0
    var filterVariant = ReChordFilterTransitionVariant.sweep
    var vocalOverlap = 0.0
    var outgoingBPM = 0.0
    var incomingBPM = 0.0
    var beatSeconds = 0.0
    var phaseLock = false
    var echoSeconds = 0.0
    var policyReasons: [String] = []

    var fadeMilliseconds: Int64 {
        Int64((fadeSeconds * 1_000).rounded(.toNearestOrAwayFromZero))
    }

    static func blocked(
        reason: String,
        transitionStart: Double = 0,
        transitionEnd: Double = 0
    ) -> ReChordTransitionPlan {
        ReChordTransitionPlan(
            blocked: true,
            reason: reason,
            transitionStart: transitionStart,
            transitionEnd: transitionEnd
        )
    }
}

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


    /// Spoken-word tracks and explicitly labelled live recordings are never mixed.
    /// The artist field is included for spoken-word detection, but deliberately
    /// excluded from live detection (there is a band named "Live").
    static func isSpokenOrLive(title: String, artist: String = "", album: String = "") -> Bool {
        let spokenText = [title, artist, album]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: " ")
        let spokenPattern = #"\b(podcast|episode|audiobook|concert)\b"#
        if spokenText.range(of: spokenPattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return true
        }

        let livePattern = #"[(\[]\s*(?:[^)\]]*\s)?live(?:\s+(?:at|from|in|on|version|session|recording|performance|edit)\b[^)\]]*)?\s*[)\]]|[-–—]\s*live(?:\s+(?:at|from|in|on|version|session|recording|performance|edit)\b.*)?\s*$|^\s*live\s*(?::|\s(?:at|from|in|on)\b)"#
        return title.range(of: livePattern, options: [.regularExpression, .caseInsensitive]) != nil
            || album.range(of: livePattern, options: [.regularExpression, .caseInsensitive]) != nil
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


    /// ReChord's general incoming cue selection, including intro, phrase and
    /// downbeat fallbacks when ranked mix-in candidates are unavailable.
    static func incomingCuePoint(
        analysis: ReChordTrackAnalysis,
        latest: Double = .infinity
    ) -> Double {
        if let candidate = ReChordTransitionPolicy.rankMixInCandidates(analysis)
            .first(where: { $0.time <= latest }) {
            return candidate.time
        }

        let interval = analysis.beatInterval.isFinite && analysis.beatInterval > 0
            ? analysis.beatInterval
            : (analysis.bpm.isFinite && analysis.bpm > 0 ? 60.0 / analysis.bpm : 0)
        func within(_ time: Double) -> Double {
            if time <= latest { return time }
            return nearestAtOrBefore(analysis.downbeats, target: latest) ?? latest
        }

        if analysis.mixInTime.isFinite && analysis.mixInTime > 0 {
            let snapped = nearestTimedValue(
                analysis.downbeats, target: analysis.mixInTime,
                tolerance: max(0.5, interval * 2), minimum: 0
            ) ?? analysis.mixInTime
            return within(snapped)
        }

        let intro = analysis.introEndTime.isFinite && analysis.introEndTime != 0
            ? analysis.introEndTime : nil
        let audibleOrPickup = analysis.audibleStartTime ?? analysis.pickupTime
        let audibleOrPickupValue = audibleOrPickup.flatMap {
            $0.isFinite && $0 != 0 ? $0 : nil
        }
        let firstBeat = analysis.firstBeat.isFinite && analysis.firstBeat != 0
            ? analysis.firstBeat : nil
        let pickup = max(0, intro ?? audibleOrPickupValue ?? firstBeat ?? 0)
        let duration = analysis.duration.isFinite && analysis.duration != 0
            ? analysis.duration : 300

        if pickup > 0 && pickup < duration - 10,
           let nextDownbeat = analysis.downbeats.first(where: { $0 >= pickup }) {
            return within(nextDownbeat)
        }
        if analysis.phraseBoundaries.count > 1, analysis.phraseBoundaries[1] > 4 {
            return within(analysis.phraseBoundaries[1])
        }
        if analysis.downbeats.count >= 8 {
            return within(analysis.downbeats[min(8, analysis.downbeats.count - 1)])
        }
        return within(pickup)
    }

    private static func nearestAtOrBefore(_ values: [Double], target: Double) -> Double? {
        values.filter { $0.isFinite && $0 >= 0 && $0 <= target }.max()
    }

    /// Aligns a proposed outgoing transition start to a nearby phrase boundary,
    /// falling back to a downbeat and finally the unmodified target.
    static func alignedTransitionStart(
        analysis: ReChordTrackAnalysis,
        target: Double,
        end: Double,
        preferEarlier: Bool,
        minimum: Double
    ) -> Double {
        let interval = analysis.beatInterval.isFinite && analysis.beatInterval > 0
            ? analysis.beatInterval
            : (analysis.bpm.isFinite && analysis.bpm > 0 ? 60.0 / analysis.bpm : 0)
        let phraseTolerance = max(1.0, interval * 4)
        let downbeatTolerance = max(0.75, interval * 2)

        let phrase = preferEarlier
            ? timedValueNearOrBefore(analysis.phraseBoundaries, target: target,
                                     tolerance: phraseTolerance, minimum: minimum)
            : nearestTimedValue(analysis.phraseBoundaries, target: target,
                                tolerance: phraseTolerance, minimum: minimum)
        let downbeat = preferEarlier
            ? timedValueNearOrBefore(analysis.downbeats, target: target,
                                     tolerance: downbeatTolerance, minimum: minimum)
            : nearestTimedValue(analysis.downbeats, target: target,
                                tolerance: downbeatTolerance, minimum: minimum)
        return ReChordTransitionPolicy.clamp(phrase ?? downbeat ?? target, min: minimum, max: end)
    }

    /// True only when both items identify the same album release.
    static func sameAlbum(
        leftAlbumID: String, leftAlbum: String, leftArtist: String,
        rightAlbumID: String, rightAlbum: String, rightArtist: String
    ) -> Bool {
        if !leftAlbumID.isEmpty && leftAlbumID == rightAlbumID { return true }
        return !leftAlbum.isEmpty && leftAlbum == rightAlbum && leftArtist == rightArtist
    }

    /// Folds the incoming tempo into the outgoing tempo's octave.
    static func normalizedTempoRatio(currentBPM: Double, nextBPM: Double) -> Double {
        guard currentBPM > 0, nextBPM > 0 else { return 1 }
        var ratio = nextBPM / currentBPM
        while ratio > 1.5 { ratio /= 2 }
        while ratio < 0.67 { ratio *= 2 }
        return ratio
    }

    /// Rejects beat-mixing when tempos cannot be stretched into range and
    /// the pair also has a harmonic key clash or two strongly vocal tracks.
    static func isUnmixablePair(
        outgoing: ReChordTrackAnalysis,
        incoming: ReChordTrackAnalysis
    ) -> Bool {
        let currentBPM = ReChordTransitionPolicy.orZero(outgoing.bpm)
        let nextBPM = ReChordTransitionPolicy.orZero(incoming.bpm)
        guard currentBPM > 0, nextBPM > 0 else { return false }
        if ReChordTransitionPolicy.stretchReachable(outgoingBPM: currentBPM, incomingBPM: nextBPM) {
            return false
        }
        let left = trustedKey(outgoing)
        let right = trustedKey(incoming)
        let keyClash = !left.isEmpty && !right.isEmpty && !harmonicallyCompatible(left, right)
        let vocalConflict = outgoing.vocalProbability >= 0.62 && incoming.vocalProbability >= 0.62
        return keyClash || vocalConflict
    }

    private static let keyIndices: [String: Int] = [
        "C": 0, "C♯": 1, "D♭": 1, "D": 2, "D♯": 3, "E♭": 3,
        "E": 4, "F": 5, "F♯": 6, "G♭": 6, "G": 7, "G♯": 8,
        "A♭": 8, "A": 9, "A♯": 10, "B♭": 10, "B": 11
    ]

    private static func trustedKey(_ analysis: ReChordTrackAnalysis) -> String {
        analysis.key.isEmpty || analysis.keyConfidence < 0.25 ? "" : analysis.key
    }

    private static func harmonicallyCompatible(_ left: String, _ right: String) -> Bool {
        let leftParts = left.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        let rightParts = right.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        guard let leftIndex = leftParts.first.flatMap({ keyIndices[String($0)] }),
              let rightIndex = rightParts.first.flatMap({ keyIndices[String($0)] }) else { return false }
        let distance = min((leftIndex - rightIndex + 12) % 12, (rightIndex - leftIndex + 12) % 12)
        if let leftMode = leftParts.dropFirst().first,
           let rightMode = rightParts.dropFirst().first,
           leftMode != rightMode {
            return distance <= 1
        }
        return distance <= 2 || distance == 5
    }

    private static func nearestTimedValue(
        _ values: [Double], target: Double, tolerance: Double, minimum: Double
    ) -> Double? {
        values.filter { $0.isFinite && $0 >= minimum && abs($0 - target) <= tolerance }
            .min { abs($0 - target) < abs($1 - target) }
    }

    private static func timedValueNearOrBefore(
        _ values: [Double], target: Double, tolerance: Double, minimum: Double
    ) -> Double? {
        values.filter { $0.isFinite && $0 >= minimum && $0 <= target && target - $0 <= tolerance }
            .max()
    }

}
