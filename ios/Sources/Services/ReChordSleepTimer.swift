import Foundation

/// Deadline-based sleep timer using an injected monotonic clock.
final class ReChordSleepTimer {
    static let presets = [15, 30, 45, 60]
    static let stepMinutes = 5
    static let maxMinutes = 720
    static let fadeOutDurationMs: Int64 = 30_000

    private let monotonicNowMs: () -> Int64
    private(set) var deadlineMs: Int64?
    private(set) var minutes: Int?
    private(set) var afterTrack = false

    init(monotonicNowMs: @escaping () -> Int64 = {
        Int64(ProcessInfo.processInfo.systemUptime * 1_000)
    }) {
        self.monotonicNowMs = monotonicNowMs
    }

    static func minutesAt(fraction: Float) -> Int {
        let clamped = min(max(fraction, 0), 1)
        let raw = Float(stepMinutes) + clamped * Float(maxMinutes - stepMinutes)
        return Int((raw / Float(stepMinutes)).rounded(.toNearestOrAwayFromZero)) * stepMinutes
    }

    static func fractionOf(minutes: Int) -> Float {
        Float(minutes - stepMinutes) / Float(maxMinutes - stepMinutes)
    }

    var isRunning: Bool { deadlineMs != nil || afterTrack }

    func start(minutes: Int) {
        afterTrack = false
        self.minutes = minutes
        deadlineMs = monotonicNowMs() + Int64(minutes) * 60_000
    }

    func startAfterTrack() {
        minutes = nil
        deadlineMs = nil
        afterTrack = true
    }

    func cancel() {
        minutes = nil
        deadlineMs = nil
        afterTrack = false
    }

    func remainingMs() -> Int64? {
        deadlineMs.map { max($0 - monotonicNowMs(), 0) }
    }

    static func calculateFadeVolume(
        remainingMs: Int64,
        fadeDurationMs: Int64 = fadeOutDurationMs,
        fadeOutEnabled: Bool = true
    ) -> Float {
        if !fadeOutEnabled || remainingMs >= fadeDurationMs { return 1 }
        if remainingMs <= 0 || fadeDurationMs <= 0 { return 0 }
        return min(max(Float(remainingMs) / Float(fadeDurationMs), 0), 1)
    }
}
