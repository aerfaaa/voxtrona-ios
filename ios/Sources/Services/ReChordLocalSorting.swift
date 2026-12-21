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
        let hours = capture(#"\\b\\d+\\s*(?:hours?|hrs?|hr|h)\\b"#)
        let minutes = capture(#"\\b\\d+\\s*(?:minutes?|mins?|min|m)\\b"#)
        let seconds = capture(#"\\b\\d+\\s*(?:seconds?|secs?|sec|s)\\b"#)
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
