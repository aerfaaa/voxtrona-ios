import Foundation

/// Pure metadata normalisation rules translated from ReChord's FastAudioTagReader.kt.
enum ReChordTagNormalization {
    private static let id3v1Genres: [String] = [
        "Blues",
        "Classic Rock",
        "Country",
        "Dance",
        "Disco",
        "Funk",
        "Grunge",
        "Hip-Hop",
        "Jazz",
        "Metal",
        "New Age",
        "Oldies",
        "Other",
        "Pop",
        "R&B",
        "Rap",
        "Reggae",
        "Rock",
        "Techno",
        "Industrial",
        "Alternative",
        "Ska",
        "Death Metal",
        "Pranks",
        "Soundtrack",
        "Euro-Techno",
        "Ambient",
        "Trip-Hop",
        "Vocal",
        "Jazz+Funk",
        "Fusion",
        "Trance",
        "Classical",
        "Instrumental",
        "Acid",
        "House",
        "Game",
        "Sound Clip",
        "Gospel",
        "Noise",
        "AlternRock",
        "Bass",
        "Soul",
        "Punk",
        "Space",
        "Meditative",
        "Instrumental Pop",
        "Instrumental Rock",
        "Ethnic",
        "Gothic",
        "Darkwave",
        "Techno-Industrial",
        "Electronic",
        "Pop-Folk",
        "Eurodance",
        "Dream",
        "Southern Rock",
        "Comedy",
        "Cult",
        "Gangsta",
        "Top 40",
        "Christian Rap",
        "Pop/Funk",
        "Jungle",
        "Native American",
        "Cabaret",
        "New Wave",
        "Psychedelic",
        "Rave",
        "Showtunes",
        "Trailer",
        "Lo-Fi",
        "Tribal",
        "Acid Punk",
        "Acid Jazz",
        "Polka",
        "Retro",
        "Musical",
        "Rock & Roll",
        "Hard Rock",
        "Folk",
        "Folk-Rock",
        "National Folk",
        "Swing",
        "Fast Fusion",
        "Bebob",
        "Latin",
        "Revival",
        "Celtic",
        "Bluegrass",
        "Avantgarde",
        "Gothic Rock",
        "Progressive Rock",
        "Psychedelic Rock",
        "Symphonic Rock",
        "Slow Rock",
        "Big Band",
        "Chorus",
        "Easy Listening",
        "Acoustic",
        "Humour",
        "Speech",
        "Chanson",
        "Opera",
        "Chamber Music",
        "Sonata",
        "Symphony",
        "Booty Bass",
        "Primus",
        "Porn Groove",
        "Satire",
        "Slow Jam",
        "Club",
        "Tango",
        "Samba",
        "Folklore",
        "Ballad",
        "Power Ballad",
        "Rhythmic Soul",
        "Freestyle",
        "Duet",
        "Punk Rock",
        "Drum Solo",
        "A capella",
        "Euro-House",
        "Dance Hall",
        "Goa",
        "Drum & Bass",
        "Club-House",
        "Hardcore",
        "Terror",
        "Indie",
        "BritPop",
        "Negerpunk",
        "Polsk Punk",
        "Beat",
        "Christian Gangsta Rap",
        "Heavy Metal",
        "Black Metal",
        "Crossover",
        "Contemporary Christian",
        "Christian Rock",
        "Merengue",
        "Salsa",
        "Thrash Metal",
        "Anime",
        "JPop",
        "Synthpop",
        "Abstract",
        "Art Rock",
        "Baroque",
        "Bhangra",
        "Big Beat",
        "Breakbeat",
        "Chillout",
        "Downtempo",
        "Dub",
        "EBM",
        "Eclectic",
        "Electro",
        "Electroclash",
        "Emo",
        "Experimental",
        "Garage",
        "Global",
        "IDM",
        "Illbient",
        "Industro-Goth",
        "Jam Band",
        "Krautrock",
        "Leftfield",
        "Lounge",
        "Math Rock",
        "New Romantic",
        "Nu-Breakz",
        "Post-Punk",
        "Post-Rock",
        "Psytrance",
        "Shoegaze",
        "Space Rock",
        "Trop Rock",
        "World Music",
        "Neoclassical",
        "Audiobook",
        "Audio Theatre",
        "Neue Deutsche Welle",
        "Podcast",
        "Indie Rock",
        "G-Funk",
        "Dubstep",
        "Garage Rock",
        "Psybient"
    ]

    static func parseYear(_ raw: String?) -> Int? {
        guard let raw, let regex = try? NSRegularExpression(pattern: #"\\b(1\\d{3}|2\\d{3})\\b"#) else { return nil }
        let range = NSRange(raw.startIndex..., in: raw)
        guard let match = regex.firstMatch(in: raw, range: range),
              let yearRange = Range(match.range(at: 1), in: raw),
              let year = Int(raw[yearRange]), (1000...2999).contains(year) else { return nil }
        return year
    }

    static func cleanID3Genre(_ raw: String?, allowBareNumeric: Bool = true) -> String? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.caseInsensitiveCompare("<unknown>").isOrderedSame else { return nil }

        if text.hasPrefix("((") {
            let escaped = String(text.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            return escaped.isEmpty ? nil : escaped
        }

        if allowBareNumeric {
            if text.caseInsensitiveCompare("RX") == .orderedSame { return "Remix" }
            if text.caseInsensitiveCompare("CR") == .orderedSame { return "Cover" }
            if let code = Int(text) { return id3v1GenreName(code) ?? text }
        }

        let pattern = #"^\\((\\d+|RX|CR)\\)(?:\\((?:\\d+|RX|CR)\\))*\\s*"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.range.location == 0,
              let tokenRange = Range(match.range(at: 1), in: text) else { return text }

        let remainderStart = text.index(text.startIndex, offsetBy: match.range.length)
        let remainder = String(text[remainderStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
        if !remainder.isEmpty { return remainder }

        let token = String(text[tokenRange])
        if token.caseInsensitiveCompare("RX") == .orderedSame { return "Remix" }
        if token.caseInsensitiveCompare("CR") == .orderedSame { return "Cover" }
        return Int(token).flatMap(id3v1GenreName)
    }

    static func id3v1GenreName(_ index: Int) -> String? {
        id3v1Genres.indices.contains(index) ? id3v1Genres[index] : nil
    }

    static func parseReplayGainDB(_ raw: String?) -> Float? {
        guard let raw else { return nil }
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "dB", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "LU", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Float(cleaned), value.isFinite, (-40...40).contains(value) else { return nil }
        return value
    }

    static func parseReplayGainPeak(_ raw: String?) -> Float? {
        guard let raw, let value = Float(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              value.isFinite, value > 0, value <= 4 else { return nil }
        return value
    }

    static func parseTrackOrDisc(_ raw: String?) -> Int? {
        guard let raw else { return nil }
        let head = raw.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let value = Int(head), (1...999).contains(value) else { return nil }
        return value
    }

    static func isHiResAudio(
        extension fileExtension: String?,
        sampleRateHz: Int?,
        bitsPerSample: Int?,
        codec: String? = nil,
        isLossless: Bool? = nil
    ) -> Bool {
        let ext = fileExtension?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if ext == "dsf" || ext == "dff" { return true }
        if codec?.caseInsensitiveCompare("DSD") == .orderedSame { return true }
        guard ReChordAudioFileFormats.isLossless(extension: ext, codec: codec, isLosslessHint: isLossless) else {
            return false
        }
        return (bitsPerSample ?? 0) > 16 || (sampleRateHz ?? 0) > 44_100
    }
}
