import Foundation

struct ReChordWatchTarget: Codable, Equatable {
    let playlistId: String
    var videoId: String?
    var params: String?
}

enum ReChordTopPickKind: String, Codable, CaseIterable {
    case continueListening = "CONTINUE_LISTENING"
    case relatedSong = "RELATED_SONG"
    case latestRelease = "LATEST_RELEASE"
    case personalStation = "PERSONAL_STATION"
    case mood = "MOOD"
    case artistAndSimilar = "ARTIST_AND_SIMILAR"
    case featuredArtist = "FEATURED_ARTIST"
    case newReleaseMix = "NEW_RELEASE_MIX"
    case discoveryStation = "DISCOVERY_STATION"
    case rediscoverLiked = "REDISCOVER_LIKED"
}

enum ReChordAutoplayMode: String, Codable {
    case familiar = "FAMILIAR"
    case discovery = "DISCOVERY"
}

enum ReChordTopPickMood: String, Codable, CaseIterable {
    case energy = "ENERGY"
    case relax = "RELAX"
    case feelingBlue = "FEELING_BLUE"
    case feelGood = "FEEL_GOOD"
    case focus = "FOCUS"
    case heartbreak = "HEARTBREAK"
    case love = "LOVE"
    case afterHours = "AFTER_HOURS"
    case aloneTime = "ALONE_TIME"
    case chill = "CHILL"
    case commuting = "COMMUTING"
    case eatingCooking = "EATING_COOKING"
    case evening = "EVENING"
    case fitness = "FITNESS"
    case gaming = "GAMING"
    case home = "HOME"
    case morning = "MORNING"
    case motivation = "MOTIVATION"
    case outdoors = "OUTDOORS"
    case party = "PARTY"
    case sleep = "SLEEP"
    case social = "SOCIAL"
    case sports = "SPORTS"
    case summertime = "SUMMERTIME"
    case holiday = "HOLIDAY"
    case weekend = "WEEKEND"
    case wellbeing = "WELLBEING"
    case work = "WORK"

    static let categoryBrowseID = "FEmusic_moods_and_genres_category"

    var isCoreMood: Bool {
        guard let index = Self.allCases.firstIndex(of: self),
              let lastCore = Self.allCases.firstIndex(of: .love) else { return false }
        return index <= lastCore
    }

    var params: String {
        switch self {
        case .energy, .motivation, .sports: return "ggMPOg1uX2lRZUZiMnNrQnJW"
        case .relax, .afterHours, .aloneTime, .chill, .eatingCooking, .evening,
             .home, .wellbeing: return "ggMPOg1uX1JOQWZFeDByc2Jm"
        case .feelingBlue, .heartbreak: return "ggMPOg1uX0JLQ0gySWZKZVY1"
        case .feelGood, .morning, .summertime, .holiday: return "ggMPOg1uXzZQbDB5eThLRTQ3"
        case .focus, .work: return "ggMPOg1uX0NvNGNhWThMYWRh"
        case .commuting: return "ggMPOg1uX044Z2o5WERLckpU"
        case .fitness, .outdoors: return "ggMPOg1uX09LWkhnTjRGRUJh"
        case .gaming: return "ggMPOg1uX3NmUVV4Vzl3WGQ0"
        case .party, .social, .weekend: return "ggMPOg1uX0pmQ0s2V0JRclZs"
        case .love: return "ggMPOg1uX0FzQ2FhZWtUY211"
        case .sleep: return "ggMPOg1uX1MxaFQ3Z0JMZkN4"
        }
    }

    var shelfWords: [String] {
        switch self {
        case .energy, .feelGood, .focus, .love, .party, .sleep, .gaming, .commuting:
            return []
        case .relax: return ["unwind", "peaceful", "relaxing", "laidback"]
        case .feelingBlue: return ["sad", "melanchol", "lonely"]
        case .heartbreak: return ["heartbreak", "breakup", "break-up", "broken", "heartache"]
        case .afterHours: return ["deep grooves", "electronic", "jazz", "r&b"]
        case .aloneTime: return ["mellow", "acoustic", "laidback"]
        case .chill: return ["chill", "chilled"]
        case .eatingCooking: return ["coffee", "soul", "jazz", "r&b"]
        case .evening: return ["unwind", "acoustic", "laidback", "jazz"]
        case .fitness: return ["gym", "cardio", "essentials"]
        case .home: return ["coffee shop", "chill pop", "laidback"]
        case .morning: return ["happy", "confident", "pop"]
        case .motivation: return ["motivation", "power", "beast"]
        case .outdoors: return ["outdoor", "running"]
        case .social: return ["party today", "chill party", "throwback"]
        case .sports: return ["beast", "power", "hip-hop"]
        case .summertime: return ["dance", "kicking back", "feel-good pop"]
        case .holiday: return ["throwback", "happy"]
        case .weekend: return ["party today", "dance"]
        case .wellbeing: return ["mindfulness", "meditation", "yoga"]
        case .work: return ["flow", "instrumental", "reading"]
        }
    }
}

struct ReChordTopPickSong: Codable, Equatable {
    let videoId: String
    let title: String
    let artist: String
    let thumbnailUrl: String?
    var durationText: String?
    var artistId: String?
    var albumId: String?
    var albumName: String?
}

/// A Home "Top Picks for You" card and the action its tap initiates.
struct ReChordTopPick: Codable, Equatable {
    let kind: ReChordTopPickKind
    var title: String = ""
    var subtitle: String = ""
    var artistName: String?
    var artistBrowseId: String?
    var images: [String] = []
    var browseId: String?
    var watch: ReChordWatchTarget?
    var mood: ReChordTopPickMood?
    var exclude: [String] = []
    var hints: [String] = []
    var recommendations: [ReChordTopPickSong] = []
    var likedSeed: Bool = false
    var seedTitle: String?
    var radioContinuation: String?

    var carouselKey: String {
        let identity: String
        switch kind {
        case .relatedSong:
            identity = recommendations.first?.videoId ?? title
        case .artistAndSimilar:
            identity = artistBrowseId ?? title
        case .continueListening:
            identity = kind.rawValue
        default:
            identity = browseId ?? title
        }
        return "\(kind.rawValue):\(identity)"
    }
}
