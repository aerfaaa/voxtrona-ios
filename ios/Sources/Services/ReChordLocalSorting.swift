//
// ReChordLocalSorting.swift
// Adapted from ReChord's LocalSongSorting.kt (dabestakoh/ReChord).
// Copyright (C) ReChord contributors.
// This file is distributed under the GNU General Public License v3.0.
// https://www.gnu.org/licenses/gpl-3.0.html
//
// Native Swift adaptation: Android/MediaStore-only fields are intentionally
// omitted until their iOS equivalents are implemented.
import Foundation

enum ReChordLocalSort: CaseIterable {
    case titleAscending
    case titleDescending
    case artistAscending
    case artistDescending
    case albumAscending
    case albumDescending
    case yearAscending
    case yearDescending
    case trackNumberAscending
    case trackNumberDescending
    case durationAscending
    case durationDescending
    case fileSizeAscending
    case fileSizeDescending
}

enum ReChordLocalSorting {
    /// Port of ReChord's human-readable duration parser.
    /// Accepts mm:ss, hh:mm:ss, and values such as "2 hr 43 min", "45 min", "1h 12m".
    static func parseDurationSeconds(_ text: String?) -> Int? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2, let minutes = Int(parts[0]), let seconds = Int(parts[1]) {
            return minutes * 60 + seconds
        }
        if parts.count == 3,
           let hours = Int(parts[0]), let minutes = Int(parts[1]), let seconds = Int(parts[2]) {
            return hours * 3600 + minutes * 60 + seconds
        }

        func capture(_ pattern: String) -> Int? {
            guard let range = value.range(of: pattern, options: [.regularExpression, .caseInsensitive]),
                  let match = Int(value[range].filter(\.isNumber)) else { return nil }
            return match
        }
        let hours = capture(#"\b\d+\s*(?:hours?|hrs?|hr|h)\b"#)
        let minutes = capture(#"\b\d+\s*(?:minutes?|mins?|min|m)\b"#)
        let seconds = capture(#"\b\d+\s*(?:seconds?|secs?|sec|s)\b"#)
        guard hours != nil || minutes != nil || seconds != nil else { return nil }
        return (hours ?? 0) * 3600 + (minutes ?? 0) * 60 + (seconds ?? 0)
    }

    private static func clean(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func compareText(_ lhs: String, _ rhs: String) -> ComparisonResult {
        lhs.compare(rhs, options: [.numeric, .caseInsensitive, .diacriticInsensitive],
                    range: nil, locale: Locale.current)
    }

    /// Optional values stay at the end in both directions, matching ReChord's
    /// missing-metadata normalization rather than reversing nil to the front.
    private static func compareOptional<T: Comparable>(
        _ lhs: T?, _ rhs: T?, descending: Bool
    ) -> ComparisonResult {
        switch (lhs, rhs) {
        case let (left?, right?):
            if left == right { return .orderedSame }
            let result: ComparisonResult = left < right ? .orderedAscending : .orderedDescending
            return descending ? (result == .orderedAscending ? .orderedDescending : .orderedAscending) : result
        case (nil, nil): return .orderedSame
        case (nil, _?): return .orderedDescending
        case (_?, nil): return .orderedAscending
        }
    }

    private static func compareOptionalText(
        _ lhs: String?, _ rhs: String?, descending: Bool
    ) -> ComparisonResult {
        switch (lhs, rhs) {
        case let (left?, right?):
            let result = compareText(left, right)
            guard descending else { return result }
            if result == .orderedAscending { return .orderedDescending }
            if result == .orderedDescending { return .orderedAscending }
            return .orderedSame
        case (nil, nil): return .orderedSame
        case (nil, _?): return .orderedDescending
        case (_?, nil): return .orderedAscending
        }
    }

    static func sorted(_ songs: [Song], by order: ReChordLocalSort) -> [Song] {
        songs.sorted { lhs, rhs in
            let result: ComparisonResult
            switch order {
            case .titleAscending, .titleDescending:
                result = compareText(lhs.title, rhs.title)
                if result != .orderedSame {
                    return order == .titleAscending ? result == .orderedAscending : result == .orderedDescending
                }
            case .artistAscending, .artistDescending:
                result = compareOptionalText(clean(lhs.artist), clean(rhs.artist),
                                             descending: order == .artistDescending)
                if result != .orderedSame { return result == .orderedAscending }
            case .albumAscending, .albumDescending:
                result = compareOptionalText(clean(lhs.album), clean(rhs.album),
                                             descending: order == .albumDescending)
                if result != .orderedSame { return result == .orderedAscending }
            case .yearAscending, .yearDescending:
                result = compareOptional(lhs.releaseYear > 0 ? lhs.releaseYear : nil,
                                         rhs.releaseYear > 0 ? rhs.releaseYear : nil,
                                         descending: order == .yearDescending)
                if result != .orderedSame { return result == .orderedAscending }
            case .trackNumberAscending, .trackNumberDescending:
                result = compareOptional(lhs.trackNumber > 0 ? lhs.trackNumber : nil,
                                         rhs.trackNumber > 0 ? rhs.trackNumber : nil,
                                         descending: order == .trackNumberDescending)
                if result != .orderedSame { return result == .orderedAscending }
            case .durationAscending, .durationDescending:
                result = compareOptional(lhs.duration > 0 ? lhs.duration : nil,
                                         rhs.duration > 0 ? rhs.duration : nil,
                                         descending: order == .durationDescending)
                if result != .orderedSame { return result == .orderedAscending }
            case .fileSizeAscending, .fileSizeDescending:
                result = compareOptional(lhs.bytes > 0 ? lhs.bytes : nil,
                                         rhs.bytes > 0 ? rhs.bytes : nil,
                                         descending: order == .fileSizeDescending)
                if result != .orderedSame { return result == .orderedAscending }
            }
            // Match the source's stable deterministic fallback: title, then UUID.
            let titleResult = compareText(lhs.title, rhs.title)
            if titleResult != .orderedSame { return titleResult == .orderedAscending }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}




// MARK: - ReChord LocalGroups.kt stable page identity source port

/// Browse type used by ReChord's local grouping pages.
enum ReChordLocalBrowseType: Equatable {
    case album
    case playlist
    case other
}

/// Stable page identifiers shared with ReChord's LocalGroups implementation.
/// The folder segment is the part after "local:"; the remaining name is allowed
/// to contain colons and is therefore parsed with a three-part limit.
enum ReChordLocalGroupIdentity {
    static let prefix = "local:group:"
    static let variousArtists = "Various Artists"

    private enum Kind: String, CaseIterable {
        case album
        case artist
        case albumArtist = "album-artist"
        case release
        case folder
        case genre
        case year
    }

    private struct Parsed {
        let kind: Kind
        let folderID: String
        let name: String
    }

    static func albumPageID(folderID: String, name: String) -> String {
        pageID(kind: .album, folderID: folderID, name: name)
    }

    static func artistPageID(folderID: String, name: String) -> String {
        pageID(kind: .artist, folderID: folderID, name: name)
    }

    static func albumArtistPageID(folderID: String, name: String) -> String {
        pageID(kind: .albumArtist, folderID: folderID, name: name)
    }

    static func directoryPageID(folderID: String, path: String) -> String {
        pageID(kind: .folder, folderID: folderID, name: path)
    }

    static func genrePageID(folderID: String, name: String) -> String {
        pageID(kind: .genre, folderID: folderID, name: name)
    }

    static func yearPageID(folderID: String, year: String) -> String {
        pageID(kind: .year, folderID: folderID, name: year)
    }

    private static func pageID(kind: Kind, folderID: String, name: String) -> String {
        prefix + kind.rawValue + ":" + String(folderID.hasPrefix("local:") ? folderID.dropFirst(6) : Substring(folderID)) + ":" + name
    }

    private static func parse(_ browseID: String?) -> Parsed? {
        guard let browseID, browseID.hasPrefix(prefix) else { return nil }
        let remainder = String(browseID.dropFirst(prefix.count))
        let parts = remainder.components(separatedBy: ":")
        guard parts.count >= 3,
              let kind = Kind(rawValue: parts[0]),
              !parts[1].isEmpty else { return nil }
        return Parsed(kind: kind, folderID: "local:" + parts[1],
                      name: parts.dropFirst(2).joined(separator: ":"))
    }

    static func folderOf(_ browseID: String?) -> String? {
        parse(browseID)?.folderID
    }

    static func typeOf(_ browseID: String) -> ReChordLocalBrowseType? {
        guard let kind = parse(browseID)?.kind else { return nil }
        switch kind {
        case .album, .release: return .album
        case .folder, .genre, .year: return .playlist
        case .artist, .albumArtist: return .other
        }
    }

    static func isArtist(_ browseID: String?) -> Bool {
        guard let kind = parse(browseID)?.kind else { return false }
        return kind == .artist || kind == .albumArtist
    }

    static func isAlbumArtist(_ browseID: String?) -> Bool {
        parse(browseID)?.kind == .albumArtist
    }

    static func isAlbum(_ browseID: String?) -> Bool {
        guard let kind = parse(browseID)?.kind else { return false }
        return kind == .album || kind == .release
    }

    static func isDirectory(_ browseID: String?) -> Bool {
        parse(browseID)?.kind == .folder
    }

    static func isGenre(_ browseID: String?) -> Bool {
        parse(browseID)?.kind == .genre
    }

    static func isYear(_ browseID: String?) -> Bool {
        parse(browseID)?.kind == .year
    }
}

// MARK: - ReChord LocalArtistSplitter.kt source port

/// Swift translation of ReChord's
/// app/src/main/java/com/music/bitchord/data/LocalArtistSplitter.kt.
/// Keep delimiter, masking, boundary, suffix, and de-duplication rules aligned
/// with the Kotlin source. Do not simplify this into a generic comma split.
enum ReChordLocalArtistSplitter {
    private static let builtInAtomicArtists = [
        "Crosby, Stills, Nash & Young",
        "Crosby, Stills & Nash",
        "Tyler, The Creator",
        "Earth, Wind & Fire",
        "Blood, Sweat & Tears",
        "Emerson, Lake & Palmer",
        "Peter, Paul & Mary",
        "Black Country, New Road",
        "Daryl Hall & John Oates",
        "Booker T. & the M.G.'s",
        "Sly & the Family Stone",
        "Tom Petty and the Heartbreakers",
        "Huey Lewis & the News",
        "Gladys Knight & the Pips",
        "Bob Marley & the Wailers",
        "King Gizzard & the Lizard Wizard",
        "Nick Cave & the Bad Seeds",
        "Me First and the Gimme Gimmes",
        "KC and the Sunshine Band",
        "Florence + The Machine",
        "Florence and the Machine",
        "The Mamas & the Papas",
        "Hootie & the Blowfish",
        "Siouxsie and the Banshees",
        "Echo & the Bunnymen",
        "Simon & Garfunkel",
        "Kool & The Gang",
        "Mike + The Mechanics",
        "Tears for Fears",
        "Mumford & Sons",
        "Belle and Sebastian",
        "Above & Beyond",
        "Chase & Status",
        "Hall & Oates",
        "Iron & Wine",
        "Tegan and Sara",
        "Portugal. The Man",
        "Now, Now",
        "Yoko Shimomura, ACE",
        "M/A/R/R/S",
        "AC/DC",
        "D/A/D",
        "K/DA",
        "B/W",
        "P/A",
        "24/7",
        "9/11",
        "N/A"
    ]

    private static let hardDelimiterPattern =
        #"(?i)(?:\u0000|\s*;\s*|\s*//\s*|\s+/\s+|\s*\(\s*(?:feat\.?|ft\.?|featuring)\s+|\s*\[\s*(?:feat\.?|ft\.?|featuring)\s+|\s+\b(?:feat(?:\.|\b)|ft(?:\.|\b)|featuring\b)\s+)"#
    private static let commaSuffixPattern =
        #"(?i)^(?:the|jr\.?|sr\.?|inc\.?|ltd\.?|llc|ii|iii|iv|esq\.?)$"#
    private static let placeholderStart: Character = "\u{E000}"
    private static let placeholderEnd: Character = "\u{E001}"

    /// Port of LocalArtistSplitter.protectedNamesFromLibrary.
    /// Only explicit ALBUMARTIST tags may teach the splitter atomic artist names.
    /// A missing tag must not be replaced by the track artist here.
    static func protectedNamesFromLibrary(_ songs: [Song]) -> Set<String> {
        guard !songs.isEmpty else { return [] }
        var result = Set<String>()
        for song in songs {
            guard let raw = normalizeAlbumArtist(song.albumArtist) else { continue }
            if raw.compare("Various Artists", options: [.caseInsensitive]) == .orderedSame {
                continue
            }
            if (raw.contains(",") || raw.contains("/"))
                && !raw.contains(";")
                && !raw.localizedCaseInsensitiveContains("feat.")
                && !raw.localizedCaseInsensitiveContains("ft.")
                && !raw.localizedCaseInsensitiveContains("featuring") {
                result.insert(raw)
            }
        }
        return result
    }

    /// Port of LocalArtistSplitter.split. Returns no entries for nil/blank input;
    /// otherwise returns at least one non-empty credit.
    static func split(_ raw: String?, libraryProtected: Set<String> = []) -> [String] {
        guard let raw else { return [] }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if !trimmed.contains(",") && !trimmed.contains(";")
            && !trimmed.contains("/") && !trimmed.contains("\u{0000}")
            && !trimmed.localizedCaseInsensitiveContains("feat")
            && !trimmed.localizedCaseInsensitiveContains("ft.")
            && !trimmed.localizedCaseInsensitiveContains(" ft ") {
            return [trimmed]
        }

        var placeholders: [String] = []
        var masked = trimmed
        for atomic in buildProtectionList(text: masked, libraryProtected: libraryProtected) {
            masked = maskAtomicAtBoundary(masked, atomic: atomic, placeholders: &placeholders)
        }

        let primaryParts = regexSplit(masked, pattern: hardDelimiterPattern)
        var result: [String] = []
        var seenLower = Set<String>()

        func emit(_ token: String) {
            let restored = trimUnbalancedBrackets(
                restorePlaceholders(in: token, placeholders: placeholders)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: ",;/&-"))
            )
            guard !restored.isEmpty else { return }
            let key = restored.lowercased(with: Locale(identifier: "en_US_POSIX"))
            if seenLower.insert(key).inserted {
                result.append(restored)
            }
        }

        for rawPart in primaryParts {
            let cleanedPart = trimUnbalancedBrackets(rawPart)
            guard !cleanedPart.isEmpty else { continue }
            let slashParts = cleanedPart.contains("/") ? cleanedPart.components(separatedBy: "/") : [cleanedPart]
            for slashPart in slashParts {
                let segment = slashPart.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !segment.isEmpty else { continue }
                if !segment.contains(",") {
                    emit(segment)
                } else {
                    for token in splitCommaRespectingSuffixes(segment) {
                        emit(token)
                    }
                }
            }
        }

        return result.isEmpty ? [trimmed] : result
    }

    private static func normalizeAlbumArtist(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        let aliases: Set<String> = ["various artists", "various", "va", "v.a.", "v.a"]
        return aliases.contains(value.lowercased(with: Locale(identifier: "en_US_POSIX")))
            ? "Various Artists" : value
    }

    private static func buildProtectionList(text: String, libraryProtected: Set<String>) -> [String] {
        var matches = builtInAtomicArtists.filter {
            text.range(of: $0, options: [.caseInsensitive]) != nil
        }
        matches.append(contentsOf: libraryProtected.filter {
            text.range(of: $0, options: [.caseInsensitive]) != nil
        })
        if matches.count > 1 {
            matches.sort { $0.count > $1.count }
        }
        return matches
    }

    private static func isBoundaryBefore(_ text: String, at index: String.Index) -> Bool {
        guard index > text.startIndex else { return true }
        let character = text[text.index(before: index)]
        return character.isWhitespace || [",", ";", "/", "(", "[", "\u{0000}"].contains(character)
    }

    private static func isBoundaryAfter(_ text: String, at index: String.Index) -> Bool {
        guard index < text.endIndex else { return true }
        let character = text[index]
        return character.isWhitespace || [",", ";", "/", ")", "]", "(", "[", "\u{0000}"].contains(character)
    }

    private static func maskAtomicAtBoundary(
        _ input: String,
        atomic: String,
        placeholders: inout [String]
    ) -> String {
        var searchStart = input.startIndex
        var cursor = input.startIndex
        var output = ""
        var didMask = false

        while searchStart < input.endIndex,
              let range = input.range(of: atomic, options: [.caseInsensitive], range: searchStart..<input.endIndex) {
            if isBoundaryBefore(input, at: range.lowerBound)
                && isBoundaryAfter(input, at: range.upperBound) {
                output += input[cursor..<range.lowerBound]
                let tokenIndex = placeholders.count
                placeholders.append(String(input[range]))
                output += String(placeholderStart) + String(tokenIndex) + String(placeholderEnd)
                cursor = range.upperBound
                searchStart = range.upperBound
                didMask = true
            } else {
                searchStart = input.index(after: range.lowerBound)
            }
        }
        guard didMask else { return input }
        output += input[cursor..<input.endIndex]
        return output
    }

    private static func splitCommaRespectingSuffixes(_ segment: String) -> [String] {
        let pieces = segment.components(separatedBy: ",")
        guard pieces.count > 1 else { return pieces }
        var merged: [String] = []
        for piece in pieces {
            let value = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            if !merged.isEmpty && regexMatchesEntire(value, pattern: commaSuffixPattern) {
                merged[merged.count - 1] += ", " + value
            } else {
                merged.append(value)
            }
        }
        return merged
    }

    private static func trimUnbalancedBrackets(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while !value.isEmpty {
            if value.hasSuffix(")") && !value.contains("(") {
                value = String(value.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if value.hasSuffix("]") && !value.contains("[") {
                value = String(value.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if value.hasPrefix("(") && !value.contains(")") {
                value = String(value.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if value.hasPrefix("[") && !value.contains("]") {
                value = String(value.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                break
            }
        }
        return value
    }

    private static func restorePlaceholders(in text: String, placeholders: [String]) -> String {
        guard !placeholders.isEmpty, text.contains(placeholderStart) else { return text }
        let characters = Array(text)
        var output = ""
        var index = 0
        while index < characters.count {
            if characters[index] == placeholderStart {
                var end = index + 1
                while end < characters.count && characters[end] != placeholderEnd { end += 1 }
                if end > index + 1 && end < characters.count {
                    let number = String(characters[(index + 1)..<end])
                    if let tokenIndex = Int(number), placeholders.indices.contains(tokenIndex) {
                        output += placeholders[tokenIndex]
                        index = end + 1
                        continue
                    }
                }
            }
            output.append(characters[index])
            index += 1
        }
        return output
    }

    private static func regexSplit(_ text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [text] }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, range: fullRange)
        guard !matches.isEmpty else { return [text] }
        var output: [String] = []
        var cursor = text.startIndex
        for match in matches {
            guard let range = Range(match.range, in: text) else { continue }
            output.append(String(text[cursor..<range.lowerBound]))
            cursor = range.upperBound
        }
        output.append(String(text[cursor..<text.endIndex]))
        return output
    }

    private static func regexMatchesEntire(_ text: String, pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, range: range)?.range == range
    }
}


// MARK: - ReChord LocalGroups.kt album-credit resolution

/// The metadata fields consumed by LocalGroups.resolvedAlbumCredit.
/// Keep the raw album-artist tag separate from the track artist: an absent
/// ALBUMARTIST tag must not be silently converted into an explicit credit.
struct ReChordLocalTrackCredit {
    let artist: String?
    let albumArtist: String?
}

/// Port of LocalGroups.normalizeAlbumArtist and resolvedAlbumCredit.
/// Explicit album-artist tags take precedence; otherwise artist intersections
/// are resolved with the same strict lead-majority rule as the Kotlin source.
enum ReChordLocalAlbumCredit {
    static let variousArtists = "Various Artists"

    static func normalize(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        let aliases: Set<String> = ["various artists", "various", "va", "v.a.", "v.a"]
        return aliases.contains(value.lowercased(with: Locale(identifier: "en_US_POSIX")))
            ? variousArtists : value
    }

    static func resolve(
        _ tracks: [ReChordLocalTrackCredit],
        libraryProtected: Set<String> = []
    ) -> String {
        guard !tracks.isEmpty else { return "" }

        var explicitByKey: [String: String] = [:]
        var explicitOrder: [String] = []
        for track in tracks {
            guard let normalized = normalize(track.albumArtist) else { continue }
            if normalized == variousArtists { return variousArtists }
            let key = normalized.lowercased(with: Locale(identifier: "en_US_POSIX"))
            if explicitByKey[key] == nil {
                explicitByKey[key] = normalized
                explicitOrder.append(key)
            }
            if explicitByKey.count > 1 { return variousArtists }
        }
        if let only = explicitOrder.first, explicitOrder.count == 1 {
            return explicitByKey[only] ?? ""
        }

        var commonKeys: Set<String>?
        var displayByKey: [String: String] = [:]
        var leadCounts: [String: Int] = [:]
        var leadOrder: [String] = []
        var creditedTracks = 0

        for track in tracks {
            let parts = ReChordLocalArtistSplitter.split(track.artist, libraryProtected: libraryProtected)
            guard !parts.isEmpty else { continue }
            creditedTracks += 1
            var trackKeys = Set<String>()
            for (index, rawPart) in parts.enumerated() {
                let normalized = normalize(rawPart) ?? rawPart
                if normalized == variousArtists { return variousArtists }
                let key = normalized.lowercased(with: Locale(identifier: "en_US_POSIX"))
                trackKeys.insert(key)
                if displayByKey[key] == nil { displayByKey[key] = normalized }
                if index == 0 {
                    if leadCounts[key] == nil { leadOrder.append(key) }
                    leadCounts[key, default: 0] += 1
                }
            }
            if commonKeys == nil {
                commonKeys = trackKeys
            } else {
                commonKeys!.formIntersection(trackKeys)
                if commonKeys!.isEmpty { return variousArtists }
            }
        }

        guard let winners = commonKeys, !winners.isEmpty else { return "" }
        let bestKey = leadOrder.first { winners.contains($0) && leadCounts[$0] == winners.map { leadCounts[$0] ?? 0 }.max() }
            ?? winners.first!
        let bestLeads = leadCounts[bestKey, default: 0]
        guard bestLeads > creditedTracks / 2 else { return variousArtists }
        return displayByKey[bestKey] ?? ""
    }
}


// MARK: - ReChord LocalGroups search and album-order source port

/// Accent-insensitive search term, constructed once and reused across rows.
/// Mirrors LocalGroups.kt's fast plain-text check before the Unicode fold.
struct ReChordSearchTerm {
    private let plain: String
    private let folded: String
    private let termNeedsFold: Bool

    init(_ raw: String) {
        plain = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        folded = Self.foldAccents(plain)
        termNeedsFold = plain.unicodeScalars.contains { $0.value > 127 }
    }

    func matches(_ field: String?) -> Bool {
        guard let field, !field.isEmpty, !plain.isEmpty else { return false }
        if field.range(of: plain, options: [.caseInsensitive]) != nil { return true }
        let fieldNeedsFold = field.unicodeScalars.contains { $0.value > 127 }
        guard termNeedsFold || fieldNeedsFold else { return false }
        return Self.foldAccents(field).range(of: folded, options: [.caseInsensitive]) != nil
    }

    static func foldAccents(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
}

extension Song {
    /// Matches the same metadata fields as ReChord. The current iOS Song model
    /// stores the imported filename rather than Android's full localPath.
    func rechordMatchesSearch(_ term: ReChordSearchTerm) -> Bool {
        term.matches(title)
            || term.matches(artist)
            || term.matches(album)
            || term.matches(albumArtist.isEmpty ? artist : albumArtist)
            || term.matches(filename)
    }

    func rechordMatchesSearch(_ query: String) -> Bool {
        rechordMatchesSearch(ReChordSearchTerm(query))
    }
}

enum ReChordLocalGroupSongOrdering {
    /// Release order: Disc -> Track -> natural filename -> title.
    /// Rows with no track/disc tags sort after tagged rows. When no tags exist,
    /// imported local files use natural filename order.
    static func sortedForAlbum(_ songs: [Song]) -> [Song] {
        guard !songs.isEmpty else { return songs }
        let hasTrackTags = songs.contains { $0.trackNumber > 0 || $0.discNumber > 0 }
        guard hasTrackTags else {
            return songs.enumerated().sorted { lhs, rhs in
                let filename = ReChordLocalAlphabet.compareNaturalIgnoreCase(
                    lhs.element.filename, rhs.element.filename
                )
                if filename != 0 { return filename < 0 }
                let title = ReChordLocalAlphabet.compareNaturalIgnoreCase(
                    lhs.element.title, rhs.element.title
                )
                if title != 0 { return title < 0 }
                return lhs.offset < rhs.offset
            }.map(\.element)
        }

        return songs.enumerated().sorted { lhs, rhs in
            let a = lhs.element
            let b = rhs.element
            let aUntagged = a.trackNumber <= 0 && a.discNumber <= 0
            let bUntagged = b.trackNumber <= 0 && b.discNumber <= 0
            if aUntagged != bUntagged { return !aUntagged }
            let discA = a.discNumber > 0 ? a.discNumber : 1
            let discB = b.discNumber > 0 ? b.discNumber : 1
            if discA != discB { return discA < discB }
            let trackA = a.trackNumber > 0 ? a.trackNumber : Int.max
            let trackB = b.trackNumber > 0 ? b.trackNumber : Int.max
            if trackA != trackB { return trackA < trackB }
            let filename = ReChordLocalAlphabet.compareNaturalIgnoreCase(a.filename, b.filename)
            if filename != 0 { return filename < 0 }
            let title = ReChordLocalAlphabet.compareNaturalIgnoreCase(a.title, b.title)
            if title != 0 { return title < 0 }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// True only when every row belongs to one album and at least one row has
    /// a positive track tag, matching ReChord's display-number decision.
    static func useTrackTags(_ songs: [Song]) -> Bool {
        guard let first = songs.first, songs.contains(where: { $0.trackNumber > 0 }) else {
            return false
        }
        let album = first.album.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !album.isEmpty else { return false }
        let key = album.lowercased(with: Locale(identifier: "en_US_POSIX"))
        return songs.allSatisfy {
            $0.album.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased(with: Locale(identifier: "en_US_POSIX")) == key
        }
    }
}


/// Inputs to ReChord's HiBy-style compilation/release identity grouping.
/// albumRoot must be the normalized containing directory (disc subfolders
/// collapsed by the caller); song IDs preserve per-row identity.
struct ReChordReleaseIdentityInput: Equatable {
    let songID: UUID
    let albumTitle: String?
    let albumRoot: String
    let albumArtist: String?
}

enum ReChordLocalReleaseIdentity {
    /// Port of LocalGroups.releaseKeysFor. Albums sharing a title and root stay
    /// together unless that bucket contains multiple explicit non-Various
    /// album-artist tags, in which case each explicit artist gets its own key.
    static func releaseKeys(
        for tracks: [ReChordReleaseIdentityInput]
    ) -> [UUID: String] {
        var explicitArtistsByFolderAlbum: [String: Set<String>] = [:]

        func normalizedTitle(_ raw: String?) -> String? {
            guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else { return nil }
            return value.lowercased(with: Locale(identifier: "en_US_POSIX"))
        }

        func normalizedExplicitArtist(_ raw: String?) -> String? {
            guard let value = ReChordLocalAlbumCredit.normalize(raw),
                  value != ReChordLocalAlbumCredit.variousArtists else { return nil }
            return value.lowercased(with: Locale(identifier: "en_US_POSIX"))
        }

        func folderAlbumKey(_ title: String, _ root: String) -> String {
            "\(title.utf16.count):\(title)|\(root)"
        }

        for track in tracks {
            guard let title = normalizedTitle(track.albumTitle),
                  let artist = normalizedExplicitArtist(track.albumArtist) else { continue }
            explicitArtistsByFolderAlbum[folderAlbumKey(title, track.albumRoot), default: []]
                .insert(artist)
        }

        var result: [UUID: String] = [:]
        for track in tracks {
            guard let title = normalizedTitle(track.albumTitle) else {
                result[track.songID] = "untagged"
                continue
            }
            let root = track.albumRoot
            let bucket = folderAlbumKey(title, root)
            let needsArtistSplit = (explicitArtistsByFolderAlbum[bucket]?.count ?? 0) > 1
            let discriminator = needsArtistSplit
                ? normalizedExplicitArtist(track.albumArtist) ?? ""
                : ""
            result[track.songID] = [title, discriminator, root]
                .map { "\($0.utf16.count):\($0)" }
                .joined()
        }
        return result
    }
}


struct ReChordLocalHubCountInput: Equatable {
    let songID: UUID
    let albumTitle: String?
    let albumRoot: String
    let artist: String
    let albumArtist: String?
}

enum ReChordLocalHubCounts {
    /// Mirrors LocalGroups.hubAlbumCountsOf without constructing UI groups or
    /// artwork. Release buckets use the exact same release-key function as albums.
    static func counts(for songs: [ReChordLocalHubCountInput]) -> (albums: Int, albumArtists: Int) {
        guard !songs.isEmpty else { return (0, 0) }
        let identities = songs.map {
            ReChordReleaseIdentityInput(
                songID: $0.songID, albumTitle: $0.albumTitle,
                albumRoot: $0.albumRoot, albumArtist: $0.albumArtist
            )
        }
        let keys = ReChordLocalReleaseIdentity.releaseKeys(for: identities)
        var albums = Set<String>()
        var buckets: [String: [ReChordLocalHubCountInput]] = [:]

        for song in songs {
            let key = keys[song.songID] ?? "untagged"
            if let title = song.albumTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
               !title.isEmpty, key != "untagged" {
                albums.insert(key)
            }
            if key != "untagged" {
                buckets[key, default: []].append(song)
            }
        }

        // LocalGroups.effectiveAlbumArtistsFor builds this protection set from
        // each row's effective album artist (explicit ALBUMARTIST, else artist).
        // Without it, atomic comma-band names such as "Tyler, The Creator" are
        // split into separate credits and can be merged with an unrelated "Tyler".
        let libraryProtected = Set(songs.compactMap { song -> String? in
            // Kotlin learns protected names from explicit ALBUMARTIST tags only;
            // a missing tag must not turn a track's artist string into an atomic name.
            guard let raw = song.albumArtist,
                  let value = ReChordLocalAlbumCredit.normalize(raw),
                  value != ReChordLocalAlbumCredit.variousArtists,
                  (value.contains(",") || value.contains("/")),
                  !value.contains(";"),
                  !value.localizedCaseInsensitiveContains("feat."),
                  !value.localizedCaseInsensitiveContains("ft."),
                  !value.localizedCaseInsensitiveContains("featuring") else { return nil }
            return value
        })

        var creditByRelease: [String: String] = [:]
        for (key, group) in buckets {
            creditByRelease[key] = ReChordLocalAlbumCredit.resolve(
                group.map { ReChordLocalTrackCredit(artist: $0.artist, albumArtist: $0.albumArtist) },
                libraryProtected: libraryProtected
            )
        }

        var albumArtists = Set<String>()
        for song in songs {
            let explicit = ReChordLocalAlbumCredit.normalize(song.albumArtist)
            let key = keys[song.songID] ?? "untagged"
            let resolved = key == "untagged" ? "" : creditByRelease[key] ?? ""
            let credit = (explicit ?? (resolved.isEmpty ? song.artist : resolved))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !credit.isEmpty {
                albumArtists.insert(credit.lowercased(with: Locale(identifier: "en_US_POSIX")))
            }
        }
        return (albums.count, albumArtists.count)
    }
}
