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


extension ReChordPartyTrack {
    enum CodingKeys: String, CodingKey { case videoId, title, artist, thumbnailUrl, durationMs, fromAutoplay }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        videoId = try c.decode(String.self, forKey: .videoId)
        title = try c.decodeOrDefault(String.self, forKey: .title, default: "")
        artist = try c.decodeOrDefault(String.self, forKey: .artist, default: "")
        thumbnailUrl = try c.decodeIfPresent(String.self, forKey: .thumbnailUrl)
        durationMs = try c.decodeIfPresent(Int64.self, forKey: .durationMs)
        fromAutoplay = try c.decodeOrDefault(Bool.self, forKey: .fromAutoplay, default: false)
    }
}

extension ReChordPartyMember {
    enum CodingKeys: String, CodingKey { case memberId, userId, displayName, avatarUrl, isHost, connected, joinedAtMs, lastSeenMs }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        memberId = try c.decode(String.self, forKey: .memberId)
        userId = try c.decodeOrDefault(String.self, forKey: .userId, default: "")
        displayName = try c.decodeOrDefault(String.self, forKey: .displayName, default: "")
        avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
        isHost = try c.decodeOrDefault(Bool.self, forKey: .isHost, default: false)
        connected = try c.decodeOrDefault(Bool.self, forKey: .connected, default: false)
        joinedAtMs = try c.decodeOrDefault(Int64.self, forKey: .joinedAtMs, default: 0)
        lastSeenMs = try c.decodeOrDefault(Int64.self, forKey: .lastSeenMs, default: 0)
    }
}

extension ReChordPartyPlayback {
    enum CodingKeys: String, CodingKey { case seq, track, queueSeq, queueLength, queueIndex, isPlaying, positionMs, anchorMs, effectivePositionMs, updatedBy, startedBy, startedByName, autoplayEnabled, updatedAtMs }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seq = try c.decodeOrDefault(Int64.self, forKey: .seq, default: 0)
        track = try c.decodeIfPresent(ReChordPartyTrack.self, forKey: .track)
        queueSeq = try c.decodeOrDefault(Int64.self, forKey: .queueSeq, default: 0)
        queueLength = try c.decodeOrDefault(Int.self, forKey: .queueLength, default: 0)
        queueIndex = try c.decodeOrDefault(Int.self, forKey: .queueIndex, default: -1)
        isPlaying = try c.decodeOrDefault(Bool.self, forKey: .isPlaying, default: false)
        positionMs = try c.decodeOrDefault(Int64.self, forKey: .positionMs, default: 0)
        anchorMs = try c.decodeOrDefault(Int64.self, forKey: .anchorMs, default: 0)
        effectivePositionMs = try c.decodeOrDefault(Int64.self, forKey: .effectivePositionMs, default: 0)
        updatedBy = try c.decodeIfPresent(String.self, forKey: .updatedBy)
        startedBy = try c.decodeIfPresent(String.self, forKey: .startedBy)
        startedByName = try c.decodeIfPresent(String.self, forKey: .startedByName)
        autoplayEnabled = try c.decodeOrDefault(Bool.self, forKey: .autoplayEnabled, default: false)
        updatedAtMs = try c.decodeOrDefault(Int64.self, forKey: .updatedAtMs, default: 0)
    }
}

extension ReChordPartyQueue {
    enum CodingKeys: String, CodingKey { case seq, index, items }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seq = try c.decodeOrDefault(Int64.self, forKey: .seq, default: 0)
        index = try c.decodeOrDefault(Int.self, forKey: .index, default: -1)
        items = try c.decodeOrDefault([ReChordPartyTrack].self, forKey: .items, default: [])
    }
}

extension ReChordPartySnapshot {
    enum CodingKeys: String, CodingKey { case code, createdAtMs, maxMembers, hostOnlyControl, members, playback, queue, serverMs }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decodeOrDefault(String.self, forKey: .code, default: "")
        createdAtMs = try c.decodeOrDefault(Int64.self, forKey: .createdAtMs, default: 0)
        maxMembers = try c.decodeOrDefault(Int.self, forKey: .maxMembers, default: 5)
        hostOnlyControl = try c.decodeOrDefault(Bool.self, forKey: .hostOnlyControl, default: false)
        members = try c.decodeOrDefault([ReChordPartyMember].self, forKey: .members, default: [])
        playback = try c.decodeOrDefault(ReChordPartyPlayback.self, forKey: .playback, default: .init())
        queue = try c.decodeOrDefault(ReChordPartyQueue.self, forKey: .queue, default: .init())
        serverMs = try c.decodeOrDefault(Int64.self, forKey: .serverMs, default: 0)
    }
}

extension ReChordPartyPreviewMember {
    enum CodingKeys: String, CodingKey { case displayName, avatarUrl, isHost }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try c.decodeOrDefault(String.self, forKey: .displayName, default: "")
        avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
        isHost = try c.decodeOrDefault(Bool.self, forKey: .isHost, default: false)
    }
}

extension ReChordPartyPreview {
    enum CodingKeys: String, CodingKey { case code, hostName, memberCount, maxMembers, isFull, members }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decodeOrDefault(String.self, forKey: .code, default: "")
        hostName = try c.decodeOrDefault(String.self, forKey: .hostName, default: "")
        memberCount = try c.decodeOrDefault(Int.self, forKey: .memberCount, default: 0)
        maxMembers = try c.decodeOrDefault(Int.self, forKey: .maxMembers, default: 5)
        isFull = try c.decodeOrDefault(Bool.self, forKey: .isFull, default: false)
        members = try c.decodeOrDefault([ReChordPartyPreviewMember].self, forKey: .members, default: [])
    }
}

extension ReChordPartyMembership {
    enum CodingKeys: String, CodingKey { case code, token, you, party, serverMs }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decode(String.self, forKey: .code)
        token = try c.decode(String.self, forKey: .token)
        you = try c.decode(ReChordPartyMember.self, forKey: .you)
        party = try c.decode(ReChordPartySnapshot.self, forKey: .party)
        serverMs = try c.decodeOrDefault(Int64.self, forKey: .serverMs, default: 0)
    }
}

extension ReChordPartyActivity {
    enum CodingKeys: String, CodingKey { case action, by, atMs, detail }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        action = try c.decode(String.self, forKey: .action)
        by = try c.decode(String.self, forKey: .by)
        atMs = try c.decode(Int64.self, forKey: .atMs)
        detail = try c.decodeOrDefault(String.self, forKey: .detail, default: "")
    }
}

extension ReChordJoinRequest {
    enum CodingKeys: String, CodingKey { case userId, deviceId, displayName, avatarUrl, maxMembers, autoplayEnabled }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = try c.decode(String.self, forKey: .userId)
        deviceId = try c.decode(String.self, forKey: .deviceId)
        displayName = try c.decode(String.self, forKey: .displayName)
        avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
        maxMembers = try c.decodeIfPresent(Int.self, forKey: .maxMembers)
        autoplayEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoplayEnabled)
    }
}

extension ReChordAPIError {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decodeOrDefault(String.self, forKey: .code, default: "")
        message = try c.decodeOrDefault(String.self, forKey: .message, default: "")
    }
}

private extension KeyedDecodingContainer {
    func decodeOrDefault<T: Decodable>(
        _ type: T.Type,
        forKey key: Key,
        default defaultValue: T
    ) throws -> T {
        if contains(key) {
            return try decode(type, forKey: key)
        }
        return defaultValue
    }
}
