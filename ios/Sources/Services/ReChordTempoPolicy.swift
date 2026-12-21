import Foundation

/// Confidence and tempo thresholds used by ReChord's transition policy.
enum ReChordTempoPolicy {
    static let minBeatmatchConfidence = 0.55
    static let minDJConfidence = 0.2
    static let minBPM = 40.0
    static let maxBPM = 220.0
    static let minIncomingRate = 0.9
    static let maxIncomingRate = 1.25
    static let vocalActiveThreshold = 0.25
    static let maxDiscardedMusicSeconds = 12.0
    static let vocalClashTolerance = 0.05

    static func incomingRateBetween(outgoingBPM: Double, incomingBPM: Double) -> Double {
        guard outgoingBPM > 0, incomingBPM > 0 else { return .nan }
        return outgoingBPM / alignTempoOctave(outgoingBPM: outgoingBPM, incomingBPM: incomingBPM)
    }

    static func stretchReachable(outgoingBPM: Double, incomingBPM: Double) -> Bool {
        let rate = incomingRateBetween(outgoingBPM: outgoingBPM, incomingBPM: incomingBPM)
        return rate.isFinite &&
            rate >= minIncomingRate - 1e-9 &&
            rate <= maxIncomingRate + 1e-9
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
        let clamped = min(max(value, 0), 1)
        let heuristicThreshold = 0.6
        if clamped < heuristicThreshold {
            return clamped / heuristicThreshold * vocalActiveThreshold
        }
        return vocalActiveThreshold +
            (clamped - heuristicThreshold) / (1 - heuristicThreshold) * (1 - vocalActiveThreshold)
    }

    static func vocalOverlapAmount(outgoingActivity: Double?, incomingActivity: Double?) -> Double {
        guard let outgoingActivity, let incomingActivity else { return 0 }
        let both = min(outgoingActivity, incomingActivity)
        guard both > vocalActiveThreshold else { return 0 }
        return min(max((both - vocalActiveThreshold) / (1 - vocalActiveThreshold), 0), 1)
    }

    static func isVocalClash(outgoingActivity: Double?, incomingActivity: Double?) -> Bool {
        guard let outgoingActivity, let incomingActivity else { return false }
        return outgoingActivity >= vocalActiveThreshold && incomingActivity >= vocalActiveThreshold
    }

    static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        value.isFinite ? Swift.max(lower, Swift.min(upper, value)) : lower
    }

    static func orZero(_ value: Double) -> Double {
        value.isFinite ? value : 0
    }

    static func orZero(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return value
    }
}
