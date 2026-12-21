import Foundation

/// Shared ReChord queue tier values.
enum ReChordQueueTier: String, Codable, CaseIterable, Equatable {
    case userQueue = "USER_QUEUE"
    case context = "CONTEXT"
    case appendQueue = "APPEND_QUEUE"
    case autoplay = "AUTOPLAY"

    var isManualQueue: Bool {
        self == .userQueue || self == .appendQueue
    }
}

/// Identity of one occurrence in a live queue, independent of its timeline index.
struct ReChordQueueEntryIdentity: Equatable, Hashable, Codable {
    let mediaID: String
    let queueEntryID: String?
    /// Zero-based occurrence among entries with the same media and queue-entry IDs.
    let occurrence: Int
}

/// A shared stretch between two versions of a track.
struct ReChordVersionTimeSegment: Equatable, Codable {
    let fromStartMs: Int64
    let toStartMs: Int64
    let durationMs: Int64
}

/// Maps a playhead position in one version of a track to the corresponding
/// position in another version. Direct translation of VersionTimeMap.kt.
struct ReChordVersionTimeMap: Equatable, Codable {
    let segments: [ReChordVersionTimeSegment]

    enum ValidationError: Error {
        case emptySegments
    }

    init(segments: [ReChordVersionTimeSegment]) throws {
        guard !segments.isEmpty else { throw ValidationError.emptySegments }
        self.segments = segments.enumerated()
            .sorted {
                if $0.element.fromStartMs != $1.element.fromStartMs {
                    return $0.element.fromStartMs < $1.element.fromStartMs
                }
                return $0.offset < $1.offset
            }
            .map { $0.element }
    }

    func map(positionMs: Int64) -> Int64 {
        for segment in segments {
            if positionMs < segment.fromStartMs {
                return segment.toStartMs
            }
            let into = positionMs - segment.fromStartMs
            if into < segment.durationMs {
                return segment.toStartMs + into
            }
        }
        guard let last = segments.last else { return 0 }
        return last.toStartMs + last.durationMs
    }

    func inverted() throws -> ReChordVersionTimeMap {
        try ReChordVersionTimeMap(segments: segments.map {
            ReChordVersionTimeSegment(
                fromStartMs: $0.toStartMs,
                toStartMs: $0.fromStartMs,
                durationMs: $0.durationMs
            )
        })
    }
}
