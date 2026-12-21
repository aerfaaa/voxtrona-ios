import Foundation

/// NTP-style offset from the Listen Together server, measured on a monotonic clock.
final class ReChordServerClock {
    private struct Sample {
        let offsetMs: Int64
        let roundTripMs: Int64
        let takenAtMs: Int64
    }

    private let lock = NSLock()
    private let localNowMs: () -> Int64
    private var samples: [Sample] = []
    private var storedOffsetMs: Int64?
    private var storedRoundTripMs: Int64 = 0

    init(localNowMs: @escaping () -> Int64 = {
        Int64(ProcessInfo.processInfo.systemUptime * 1_000)
    }) {
        self.localNowMs = localNowMs
    }

    var offsetMs: Int64? {
        lock.lock()
        defer { lock.unlock() }
        return storedOffsetMs
    }

    var roundTripMs: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return storedRoundTripMs
    }

    var synced: Bool { offsetMs != nil }

    func record(sentAtLocalMs: Int64, serverMs: Int64, receivedAtLocalMs: Int64) {
        lock.lock()
        defer { lock.unlock() }

        let roundTrip = max(0, receivedAtLocalMs - sentAtLocalMs)
        let midpoint = sentAtLocalMs + roundTrip / 2
        samples.append(Sample(
            offsetMs: serverMs - midpoint,
            roundTripMs: roundTrip,
            takenAtMs: receivedAtLocalMs
        ))
        if samples.count > 12 { samples.removeFirst(samples.count - 12) }

        let cutoff = receivedAtLocalMs - 120_000
        let usable = samples.filter { $0.takenAtMs >= cutoff }
        let candidates = usable.isEmpty ? samples : usable
        guard let best = candidates.enumerated().min(by: {
            if $0.element.roundTripMs != $1.element.roundTripMs {
                return $0.element.roundTripMs < $1.element.roundTripMs
            }
            return $0.offset < $1.offset
        })?.element else { return }
        storedOffsetMs = best.offsetMs
        storedRoundTripMs = best.roundTripMs
    }

    func serverNowMs() -> Int64? {
        lock.lock()
        let offset = storedOffsetMs
        lock.unlock()
        return offset.map { localNowMs() + $0 }
    }

    func reset() {
        lock.lock()
        samples.removeAll()
        storedOffsetMs = nil
        storedRoundTripMs = 0
        lock.unlock()
    }

    func nowMs() -> Int64 { localNowMs() }
}
