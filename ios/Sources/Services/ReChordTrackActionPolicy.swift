import Foundation

/// ReChord's destination for Like and Add-to-Playlist mutations.
enum ReChordTrackMutationTarget: Equatable {
    case youtube
    case offline
    case none
}

enum ReChordSpotifyMatch {
    static let pendingPrefix = "sp:"
    static let missingPrefix = "sp-miss:"

    static func isPending(_ videoID: String) -> Bool {
        videoID.hasPrefix(pendingPrefix)
    }

    static func isMissing(_ videoID: String) -> Bool {
        videoID.hasPrefix(missingPrefix)
    }

    static func isUnresolved(_ videoID: String) -> Bool {
        isPending(videoID) || isMissing(videoID)
    }
}

enum ReChordTrackActionPolicy {
    static func isYouTubeVideoID(_ videoID: String) -> Bool {
        !videoID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !videoID.hasPrefix(ReChordSpotifyMatch.pendingPrefix) &&
        !videoID.hasPrefix(ReChordSpotifyMatch.missingPrefix) &&
        !videoID.hasPrefix("src:") &&
        !videoID.hasPrefix("content://") &&
        !videoID.hasPrefix("file://") &&
        !videoID.hasPrefix("smb:") &&
        !videoID.hasPrefix("webdav:") &&
        !videoID.hasPrefix("local:")
    }

    static func isNonYouTubeTrack(videoID: String, clipStartMs: Int64?, clipEndMs: Int64?) -> Bool {
        !isYouTubeVideoID(videoID) || clipStartMs != nil || clipEndMs != nil
    }

    static func resolveMutationTarget(
        videoID: String,
        localURI: String?,
        clipStartMs: Int64? = nil,
        clipEndMs: Int64? = nil,
        signedIn: Bool,
        localOnlyMode: Bool
    ) -> ReChordTrackMutationTarget {
        if videoID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ReChordSpotifyMatch.isUnresolved(videoID) {
            return .none
        }
        let hasLocalCopy = !(localURI ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isNonYouTubeTrack(videoID: videoID, clipStartMs: clipStartMs, clipEndMs: clipEndMs) {
            return hasLocalCopy ? .offline : .none
        }
        if signedIn && !localOnlyMode { return .youtube }
        return hasLocalCopy ? .offline : .none
    }
}
