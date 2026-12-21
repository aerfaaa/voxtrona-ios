/*
 * Translated from ReChord's shared/playback/smart/TransitionPolicy.kt.
 * That source was ported from Orchard and is licensed under AGPL-3.0-or-later.
 * This derivative file remains subject to AGPL-3.0-or-later as part of the
 * combined ReChord work (GPL-3.0-or-later), consistent with AGPLv3 section 13.
 * Copyright (C) 2026 SFG545 (Orchard); ReChord adaptation copyright belongs
 * to the ReChord contributors. Distributed WITHOUT ANY WARRANTY.
 */

import Foundation

/// Confidence-aware policy for selecting and shaping ReChord Automix transitions.
/// Translated from shared/playback/smart/TransitionPolicy.kt.
enum ReChordTransitionPolicy {
    static let minBeatmatchConfidence = 0.55
    static let minDJConfidence = 0.2
    static let minBPM = 40.0
    static let maxBPM = 220.0
    static let minIncomingRate = 0.9
    static let maxIncomingRate = 1.25
    static let vocalActiveThreshold = 0.25
    static let maxDiscardedMusicSeconds = 12.0
    static let vocalClashTolerance = 0.05
    private static let audibleEnergyFraction = 0.1
    private static let heuristicVocalThreshold = 0.6
    private static let mixInTypeWeight = [
        "main_drop": 0.5, "intro_drop": 0.4, "pickup": 0.15, "phrase": 0.1
    ]
    private static let mixOutTypeScore = [
        "energy_cliff": 0.95, "interior_mix_out": 0.95,
        "outro_start": 0.9, "content_end": 0.75
    ]

    static func incomingRateBetween(outgoingBPM: Double, incomingBPM: Double) -> Double {
        guard outgoingBPM > 0, incomingBPM > 0 else { return .nan }
        return outgoingBPM / alignTempoOctave(outgoingBPM: outgoingBPM, incomingBPM: incomingBPM)
    }

    static func stretchReachable(outgoingBPM: Double, incomingBPM: Double) -> Bool {
        let rate = incomingRateBetween(outgoingBPM: outgoingBPM, incomingBPM: incomingBPM)
        return rate.isFinite && rate >= minIncomingRate - 1e-9 && rate <= maxIncomingRate + 1e-9
    }

    static func alignTempoOctave(outgoingBPM: Double, incomingBPM: Double) -> Double {
        guard outgoingBPM > 0, incomingBPM > 0 else { return incomingBPM }
        var aligned = incomingBPM
        while aligned / outgoingBPM > 1.5 { aligned /= 2 }
        while aligned / outgoingBPM < 0.67 { aligned *= 2 }
        return aligned
    }

    static func heuristicVocalOnModelScale(_ value: Double) -> Double {
        guard value.isFinite else { return value }
        let v = min(max(value, 0), 1)
        if v < heuristicVocalThreshold {
            return v / heuristicVocalThreshold * vocalActiveThreshold
        }
        return vocalActiveThreshold +
            (v - heuristicVocalThreshold) / (1 - heuristicVocalThreshold) * (1 - vocalActiveThreshold)
    }

    static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        value.isFinite ? Swift.max(lower, Swift.min(upper, value)) : lower
    }

    static func orZero(_ value: Double) -> Double { value.isFinite ? value : 0 }
    static func orZero(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return value
    }

    static func vocalActivityBetween(_ analysis: ReChordTrackAnalysis, start: Double, end: Double) -> Double? {
        let mask = analysis.vocalActivityMask
        let curve = analysis.energyCurve
        guard !mask.isEmpty, mask.count == curve.count, end > start else { return nil }
        var sum = 0.0
        var count = 0
        for index in mask.indices {
            let time = curve[index].time
            if !time.isFinite || time < start || time > end { continue }
            let value = mask[index]
            if !value.isFinite { continue }
            sum += value
            count += 1
        }
        return count > 0 ? sum / Double(count) : nil
    }

    static func isVocalClash(outgoingActivity: Double?, incomingActivity: Double?) -> Bool {
        guard let outgoingActivity, let incomingActivity else { return false }
        return outgoingActivity >= vocalActiveThreshold && incomingActivity >= vocalActiveThreshold
    }

    static func vocalOverlapAmount(outgoingActivity: Double?, incomingActivity: Double?) -> Double {
        guard let outgoingActivity, let incomingActivity else { return 0 }
        let both = min(outgoingActivity, incomingActivity)
        guard both > vocalActiveThreshold else { return 0 }
        return min(max((both - vocalActiveThreshold) / (1 - vocalActiveThreshold), 0), 1)
    }

    static func simultaneousVocalFraction(
        outgoing: ReChordTrackAnalysis,
        incoming: ReChordTrackAnalysis,
        outStart: Double,
        outEnd: Double,
        inStart: Double,
        rate: Double
    ) -> Double? {
        let outMask = outgoing.vocalActivityMask
        let outCurve = outgoing.energyCurve
        let inMask = incoming.vocalActivityMask
        let inCurve = incoming.energyCurve
        guard !outMask.isEmpty, outMask.count == outCurve.count,
              !inMask.isEmpty, inMask.count == inCurve.count,
              outEnd > outStart else { return nil }
        let step = rate.isFinite && rate > 0 ? rate : 1.0
        var inIndex = 0
        var both = 0
        var total = 0
        for index in outMask.indices {
            let time = outCurve[index].time
            if !time.isFinite || time < outStart { continue }
            if time > outEnd { break }
            total += 1
            if outMask[index] < vocalActiveThreshold { continue }
            let target = inStart + (time - outStart) * step
            while inIndex + 1 < inCurve.count && inCurve[inIndex + 1].time <= target {
                inIndex += 1
            }
            if inMask[inIndex] >= vocalActiveThreshold { both += 1 }
        }
        return total > 0 ? Double(both) / Double(total) : nil
    }

    static func audibleSecondsBetween(_ analysis: ReChordTrackAnalysis, start: Double, end: Double) -> Double? {
        let curve = analysis.energyCurve
        guard curve.count >= 2, end > start else { return nil }
        let energies = curve.map(\.energy).filter { $0.isFinite && $0 >= 0 }.sorted()
        guard !energies.isEmpty else { return nil }
        let referenceIndex = Int(floor(Double(energies.count - 1) * 0.85))
        let reference = orZero(energies[referenceIndex])
        if reference <= 0 { return 0 }
        let threshold = reference * audibleEnergyFraction
        let first = curve[0].time
        let last = curve[curve.count - 1].time
        guard first.isFinite, last.isFinite, last > first else { return nil }
        let sampleSeconds = (last - first) / Double(curve.count - 1)
        var audible = 0.0
        for point in curve where point.time.isFinite && point.time >= start && point.time <= end {
            if point.energy >= threshold { audible += sampleSeconds }
        }
        return audible
    }

    static func audibleStartOf(_ analysis: ReChordTrackAnalysis) -> Double {
        let firstBeat = analysis.firstBeat.isFinite && analysis.firstBeat > 0 ? analysis.firstBeat : nil
        let candidates = [analysis.audibleStartTime, analysis.pickupTime, firstBeat]
            .compactMap { $0 }
            .filter { $0.isFinite && $0 >= 0 }
        return candidates.min() ?? 0
    }

    static func nearestValue(_ values: [Double], target: Double, tolerance: Double) -> Double? {
        values.filter { $0.isFinite && abs($0 - target) <= tolerance }
            .min { abs($0 - target) < abs($1 - target) }
    }

    static func rankMixInCandidates(_ analysis: ReChordTrackAnalysis) -> [ReChordRankedMixCandidate] {
        let candidates = analysis.mixInCandidates.filter { $0.time.isFinite && $0.time >= 0 }
        guard !candidates.isEmpty else { return [] }
        let beatInterval = orZero(analysis.beatInterval)
        let beatSeconds = beatInterval > 0 ? beatInterval : (orZero(analysis.bpm) > 0 ? 60 / analysis.bpm : 0.5)
        let audibleStart = audibleStartOf(analysis)
        return candidates.enumerated().map { offset, candidate in
            var rankScore = orZero(candidate.score) + (mixInTypeWeight[candidate.type] ?? 0)
            if nearestValue(analysis.downbeats, target: candidate.time, tolerance: beatSeconds / 2) != nil {
                rankScore += 0.1
            }
            if candidate.time - audibleStart < beatSeconds * 4 { rankScore -= 0.2 }
            if let vocal = vocalActivityBetween(
                analysis,
                start: max(audibleStart, candidate.time - beatSeconds * 16),
                end: candidate.time
            ) {
                rankScore += (0.5 - vocal) * 0.4
            }
            return (offset, ReChordRankedMixCandidate(
                time: candidate.time, score: orZero(candidate.score),
                type: candidate.type, rankScore: rankScore
            ))
        }
        .sorted {
            if $0.1.rankScore != $1.1.rankScore { return $0.1.rankScore > $1.1.rankScore }
            return $0.0 < $1.0
        }
        .map { $0.1 }
    }

    private static func mixOutCandidatesOf(_ analysis: ReChordTrackAnalysis, contentEnd: Double) -> [ReChordMixCandidate] {
        let supplied = analysis.mixOutCandidates.filter { $0.time.isFinite && $0.time > 0 }
        var candidates = supplied.map {
            ReChordMixCandidate(time: $0.time, score: orZero($0.score), type: $0.type)
        }
        if supplied.isEmpty {
            let mixOut = orZero(analysis.mixOutTime)
            let outroStart = orZero(analysis.outroStartTime)
            if mixOut > 0 && mixOut < contentEnd - 1 {
                candidates.append(ReChordMixCandidate(time: mixOut, score: 0.95, type: "energy_cliff"))
            }
            if outroStart > 0 && outroStart < contentEnd - 1 {
                candidates.append(ReChordMixCandidate(time: outroStart, score: 0.9, type: "outro_start"))
            }
        }
        if !candidates.contains(where: { abs($0.time - contentEnd) < 0.05 }) {
            candidates.append(ReChordMixCandidate(time: contentEnd, score: 0.75, type: "content_end"))
        }
        return candidates
    }

    private static func resolveContentEnd(_ analysis: ReChordTrackAnalysis, contentEnd: Double, duration: Double) -> Double {
        let explicitEnd = orZero(contentEnd)
        if explicitEnd != 0 { return explicitEnd }
        let analyzedEnd = orZero(analysis.contentEndTime)
        if analyzedEnd != 0 { return analyzedEnd }
        let suppliedDuration = orZero(duration)
        if suppliedDuration != 0 { return suppliedDuration }
        return orZero(analysis.duration)
    }

    static func rankMixOutCandidates(
        _ analysis: ReChordTrackAnalysis,
        contentEnd: Double = 0,
        duration: Double = 0
    ) -> [ReChordRankedMixCandidate] {
        let end = resolveContentEnd(analysis, contentEnd: contentEnd, duration: duration)
        guard end > 0 else { return [] }
        return mixOutCandidatesOf(analysis, contentEnd: end).enumerated().map { offset, candidate in
            let measured = audibleSecondsBetween(analysis, start: candidate.time, end: end)
            return (offset, ReChordRankedMixCandidate(
                time: candidate.time,
                score: candidate.score,
                type: candidate.type,
                rankScore: candidate.score + (mixOutTypeScore[candidate.type] ?? 0),
                discardedMusicSeconds: measured ?? max(0, end - candidate.time),
                measured: measured != nil
            ))
        }
        .filter { $0.1.discardedMusicSeconds <= maxDiscardedMusicSeconds }
        .sorted {
            if $0.1.rankScore != $1.1.rankScore { return $0.1.rankScore > $1.1.rankScore }
            if $0.1.time != $1.1.time { return $0.1.time > $1.1.time }
            return $0.0 < $1.0
        }
        .map { $0.1 }
    }

    static func resolveMixOutAnchor(
        _ analysis: ReChordTrackAnalysis,
        contentEnd: Double = 0,
        duration: Double = 0
    ) -> ReChordMixOutAnchor {
        let end = resolveContentEnd(analysis, contentEnd: contentEnd, duration: duration)
        let best = rankMixOutCandidates(analysis, contentEnd: end, duration: duration).first
        return ReChordMixOutAnchor(
            time: best?.time ?? end,
            type: best?.type ?? "content_end",
            discardedMusicSeconds: best?.discardedMusicSeconds ?? 0
        )
    }

    static func assessTransitionTier(
        outgoing: ReChordTrackAnalysis,
        incoming: ReChordTrackAnalysis,
        advanced: Bool = false
    ) -> ReChordTransitionPolicyVerdict {
        _ = advanced
        let outgoingBPM = orZero(outgoing.bpm)
        let incomingBPM = orZero(incoming.bpm)
        let outgoingConfidence = orZero(outgoing.beatConfidence)
        let incomingConfidence = orZero(incoming.beatConfidence)
        let floorConfidence = min(outgoingConfidence, incomingConfidence)
        var reasons: [String] = []
        if outgoingBPM < minBPM || outgoingBPM > maxBPM { reasons.append("outgoing-tempo") }
        if incomingBPM < minBPM || incomingBPM > maxBPM { reasons.append("incoming-tempo") }
        if !reasons.isEmpty {
            return ReChordTransitionPolicyVerdict(tier: .plainCrossfade, reasons: reasons, beatConfidence: floorConfidence)
        }
        if outgoingConfidence < minDJConfidence && incomingConfidence < minDJConfidence {
            return ReChordTransitionPolicyVerdict(tier: .plainCrossfade, reasons: ["beat-confidence"], beatConfidence: floorConfidence)
        }
        if !stretchReachable(outgoingBPM: outgoingBPM, incomingBPM: incomingBPM) {
            reasons.append("tempo-distance")
        }
        if outgoingConfidence < minBeatmatchConfidence || incomingConfidence < minBeatmatchConfidence {
            reasons.append("beat-confidence")
        }
        return ReChordTransitionPolicyVerdict(
            tier: reasons.isEmpty ? .beatmatched : .djAssisted,
            reasons: reasons,
            beatConfidence: floorConfidence
        )
    }
}
