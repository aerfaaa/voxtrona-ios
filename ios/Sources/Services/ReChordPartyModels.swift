import Foundation

/// The Listen Together server's camelCase wire models.
struct ReChordPartyTrack: Codable, Equatable {
    var videoId: String
    var title: String = ""
    var artist: String = ""
    var thumbnailUrl: String?
    var durationMs: Int64?
    var fromAutoplay: Bool = false
}

struct ReChordPartyMember: Codable, Equatable {
    var memberId: String
    var userId: String = ""
    var displayName: String = ""
    var avatarUrl: String?
    var isHost: Bool = false
    var connected: Bool = false
    var joinedAtMs: Int64 = 0
    var lastSeenMs: Int64 = 0
}

struct ReChordPartyPlayback: Codable, Equatable {
    var seq: Int64 = 0
    var track: ReChordPartyTrack?
    var queueSeq: Int64 = 0
    var queueLength: Int = 0
    var queueIndex: Int = -1
    var isPlaying: Bool = false
    var positionMs: Int64 = 0
    var anchorMs: Int64 = 0
    var effectivePositionMs: Int64 = 0
    var updatedBy: String?
    var startedBy: String?
    var startedByName: String?
    var autoplayEnabled: Bool = false
    var updatedAtMs: Int64 = 0
}

struct ReChordPartyQueue: Codable, Equatable {
    var seq: Int64 = 0
    var index: Int = -1
    var items: [ReChordPartyTrack] = []
}

struct ReChordPartySnapshot: Codable, Equatable {
    var code: String = ""
    var createdAtMs: Int64 = 0
    var maxMembers: Int = 5
    var hostOnlyControl: Bool = false
    var members: [ReChordPartyMember] = []
    var playback: ReChordPartyPlayback = .init()
    var queue: ReChordPartyQueue = .init()
    var serverMs: Int64 = 0
}

struct ReChordPartyPreviewMember: Codable, Equatable {
    var displayName: String = ""
    var avatarUrl: String?
    var isHost: Bool = false
}

struct ReChordPartyPreview: Codable, Equatable {
    var code: String = ""
    var hostName: String = ""
    var memberCount: Int = 0
    var maxMembers: Int = 5
    var isFull: Bool = false
    var members: [ReChordPartyPreviewMember] = []
}

struct ReChordPartyMembership: Codable, Equatable {
    var code: String
    var token: String
    var you: ReChordPartyMember
    var party: ReChordPartySnapshot
    var serverMs: Int64 = 0
}

struct ReChordPartyActivity: Codable, Equatable {
    var action: String
    var by: String
    var atMs: Int64
    var detail: String = ""
}

struct ReChordJoinRequest: Codable, Equatable {
    var userId: String
    var deviceId: String
    var displayName: String
    var avatarUrl: String?
    var maxMembers: Int?
    var autoplayEnabled: Bool?
}

struct ReChordAPIError: Codable, Equatable {
    var code: String = ""
    var message: String = ""

    enum CodingKeys: String, CodingKey {
        case code = "error"
        case message
    }
}

/// ReChord's queue-history-aware index resolution.
enum ReChordPartyQueueReading {
    static func indexOf(
        queue: ReChordPartyQueue,
        playback: ReChordPartyPlayback,
        videoID: String?
    ) -> Int {
        guard let videoID else { return -1 }
        let hint = playback.queueSeq == queue.seq ? playback.queueIndex : queue.index
        if queue.items.indices.contains(hint), queue.items[hint].videoId == videoID {
            return hint
        }

        var best = -1
        var bestDistance = Int.max
        for index in queue.items.indices where queue.items[index].videoId == videoID {
            let distance = index >= hint ? index - hint : (hint - index) * 2 + 1
            if distance < bestDistance {
                best = index
                bestDistance = distance
            }
        }
        return best
    }

    static func upcomingAfter(
        queue: ReChordPartyQueue,
        playback: ReChordPartyPlayback,
        videoID: String?
    ) -> [ReChordPartyTrack] {
        let index = indexOf(queue: queue, playback: playback, videoID: videoID)
        guard index >= 0 else { return [] }
        return Array(queue.items.dropFirst(index + 1))
    }
}
