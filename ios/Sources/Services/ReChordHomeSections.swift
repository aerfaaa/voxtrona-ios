import Foundation

enum ReChordShelfLayout: String, Codable {
    case cards
    case list
    case video
}

struct ReChordShelfItem: Equatable, Codable {
    let title: String
    let subtitle: String
    let thumbnailUrl: String?
    let videoId: String?
    let browseId: String?
    var isVideo: Bool = false
    var albumTitle: String?
}

struct ReChordHomeShelf: Equatable, Codable {
    let title: String
    var items: [ReChordShelfItem]
    var subtitle: String = ""
    var moreBrowseId: String?
    var moreParams: String?
    var layout: ReChordShelfLayout = .cards
    var subjectBrowseId: String?
}

/// ReChord's Home feed section filtering and editorial ordering.
enum ReChordHomeSections {
    static let carousel = "carousel"
    static let continueListening = "continue"
    static let release = "release"
    static let song = "song"
    static let artist = "artist"
    static let recents = "recents"
    static let explore = "explore"
    static let radio = "radio"
    static let quickPicks = "quick-picks"
    static let moods = "moods"
    static let topSongs = "top-songs"
    static let trending = "trending"

    static let cards = [continueListening, release, song, artist]
    static let shelves = [recents, explore, radio, quickPicks, moods, topSongs, trending]

    private static let editorialOrder = [
        recents, quickPicks, "feed:mixed for you", "feed:your daily discover",
        "feed:fresh finds, old favorites", "feed:listen again", "feed:from your library",
        "feed:from the community"
    ]

    private static let removedTitles: Set<String> = [
        "music videos", "new music videos", "albums & singles", "new albums & singles",
        "albums and singles", "new albums and singles", "new releases", "bản phát hành mới", "最新リリース",
        "video âm nhạc", "video âm nhạc mới", "ミュージック ビデオ", "新しいミュージック ビデオ"
    ]

    private static let generalShelfTitles: Set<String> = [
        "recents", "recently played", "quick picks", "mixed for you", "your daily discover",
        "daily discover", "fresh finds, old favorites", "listen again", "from your library",
        "from the community", "forgotten favorites", "featured playlist", "featured playlists",
        "find your mood", "top songs", "trending"
    ]

    static func visible(key: String, overrides: [String: Bool]) -> Bool {
        overrides[key] ?? (key != topSongs && key != trending)
    }

    static func removed(title: String) -> Bool {
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return removedTitles.contains(normalized) ||
            normalized.contains(" - ") || normalized.contains(" – ") || normalized.contains(" — ")
    }

    static func retainLegacyLabel(key: String, title: String) -> Bool {
        shelves.contains(key) || editorialOrder.contains(key) ||
            generalShelfTitles.contains(title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private static func isArtistOrAlbumShelf(_ shelf: ReChordHomeShelf) -> Bool {
        let title = shelf.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if retainLegacyLabel(key: key(shelf), title: title) { return false }

        func isSubject(_ id: String?) -> Bool {
            guard let id else { return false }
            return id.hasPrefix("UC") || id.hasPrefix("MPRE") || id.hasPrefix("OLAK5uy")
        }
        if isSubject(shelf.subjectBrowseId) || isSubject(shelf.moreBrowseId) { return true }

        func sameTitle(_ value: String?) -> Bool {
            value?.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(title) == .orderedSame
        }
        if shelf.items.contains(where: { sameTitle($0.title) && isSubject($0.browseId) }) {
            return true
        }

        let tracks = shelf.items.filter { $0.videoId != nil }
        guard !tracks.isEmpty, tracks.count == shelf.items.count else { return false }
        let allBylineMatches = tracks.allSatisfy { item in
            item.subtitle.split(whereSeparator: { $0 == "•" || $0 == "·" })
                .contains { sameTitle(String($0)) }
        }
        let allAlbumMatches = tracks.allSatisfy { sameTitle($0.albumTitle) }
        return allBylineMatches || allAlbumMatches
    }

    static func isRecurring(_ shelf: ReChordHomeShelf) -> Bool {
        if removed(title: shelf.title) || isArtistOrAlbumShelf(shelf) { return false }
        return retainLegacyLabel(key: key(shelf), title: shelf.title) || shelf.items.count > 1
    }

    static func arrange(_ feed: [ReChordHomeShelf], overrides: [String: Bool]) -> [ReChordHomeShelf] {
        feed.enumerated()
            .filter { isRecurring($0.element) && visible(key: key($0.element), overrides: overrides) }
            .sorted {
                let lhs = editorialOrder.firstIndex(of: key($0.element)) ?? editorialOrder.count
                let rhs = editorialOrder.firstIndex(of: key($1.element)) ?? editorialOrder.count
                return lhs == rhs ? $0.offset < $1.offset : lhs < rhs
            }
            .map { $0.element }
    }

    static func key(_ shelf: ReChordHomeShelf) -> String {
        let title = shelf.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch title {
        case "recents", "recently played", "gần đây", "nghe gần đây", "最近", "最近再生した曲":
            return recents
        case "quick picks", "lựa chọn nhanh", "chọn nhanh đài phát", "クイック ミックス":
            return quickPicks
        case "top songs", "bài hát hàng đầu", "人気の曲", "トップ ソング":
            return topSongs
        case "trending", "thịnh hành", "đang thịnh hành", "急上昇":
            return trending
        case "mixed for you", "dành riêng cho bạn", "ミックス":
            return "feed:mixed for you"
        case "listen again", "nghe lại", "もう一度聴く":
            return "feed:listen again"
        case "from your library", "từ thư viện của bạn", "ライブラリから":
            return "feed:from your library"
        default:
            let browse = shelf.moreBrowseId.map { "\($0):\(shelf.moreParams ?? \"\")" }
            return "feed:" + (browse ?? title)
        }
    }
}
