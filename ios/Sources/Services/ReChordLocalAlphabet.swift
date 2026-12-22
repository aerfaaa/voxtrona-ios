//
// ReChordLocalAlphabet.swift
// Swift port of ReChord's LocalAlphabet.kt.
// Copyright (C) ReChord contributors.
// Licensed under the GNU General Public License v3.0.
// https://www.gnu.org/licenses/gpl-3.0.html
//
// Foundation's locale collation is used at the iOS boundary. Unicode script
// grouping, article handling, explicit sort tags, and natural-number ordering
// follow the Kotlin implementation. ICU/Java collation can differ by OS locale
// data version; that platform boundary is recorded in the port ledger.
import Foundation

struct ReChordLocalAlphabet {
    enum ScriptGroup: Int, CaseIterable {
        case symbol
        case latin
        case greek
        case cyrillic
        case arabic
        case hebrew
        case devanagari
        case thai
        case hangul
        case hiragana
        case katakana
        case han
        case other

        var railLabel: String? {
            switch self {
            case .symbol: return "#"
            case .latin, .other: return nil
            case .greek: return "Α"
            case .cyrillic: return "А"
            case .arabic: return "ع"
            case .hebrew: return "א"
            case .devanagari: return "अ"
            case .thai: return "ก"
            case .hangul: return "한"
            case .hiragana: return "あ"
            case .katakana: return "ア"
            case .han: return "漢"
            }
        }

        var locale: Locale? {
            switch self {
            case .greek: return Locale(identifier: "el")
            case .cyrillic: return Locale(identifier: "ru")
            case .arabic: return Locale(identifier: "ar")
            case .hebrew: return Locale(identifier: "he")
            case .devanagari: return Locale(identifier: "hi")
            case .thai: return Locale(identifier: "th")
            case .hangul: return Locale(identifier: "ko")
            case .hiragana, .katakana, .han: return Locale(identifier: "ja")
            default: return nil
            }
        }
    }

    let locale: Locale
    let ignoreThe: Bool
    let ignoreAAndAn: Bool

    init(locale: Locale = .current, ignoreThe: Bool = false, ignoreAAndAn: Bool = false) {
        self.locale = locale
        self.ignoreThe = ignoreThe
        self.ignoreAAndAn = ignoreAAndAn
    }

    var cacheKey: String {
        "\(locale.identifier)|\(ignoreThe)|\(ignoreAAndAn)"
    }

    static func forArticles(locale: Locale = .current, mode: ArticleMode,
                            allowArticleStripping: Bool = true) -> ReChordLocalAlphabet {
        guard allowArticleStripping else {
            return ReChordLocalAlphabet(locale: locale)
        }
        switch mode {
        case .off: return ReChordLocalAlphabet(locale: locale)
        case .the: return ReChordLocalAlphabet(locale: locale, ignoreThe: true)
        case .all: return ReChordLocalAlphabet(locale: locale, ignoreThe: true, ignoreAAndAn: true)
        }
    }

    enum ArticleMode {
        case off
        case the
        case all
    }

    func key(_ name: String) -> String {
        let trimmed = String(name.drop(while: { $0.isWhitespace }))
        if ignoreThe, hasArticle("The", in: trimmed, length: 3) {
            let remainder = String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            return remainder.isEmpty ? trimmed : remainder
        }
        if ignoreAAndAn {
            if hasArticle("An", in: trimmed, length: 2) {
                let remainder = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                return remainder.isEmpty ? trimmed : remainder
            }
            if hasArticle("A", in: trimmed, length: 1) {
                let remainder = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                return remainder.isEmpty ? trimmed : remainder
            }
        }
        return trimmed
    }

    private func hasArticle(_ article: String, in text: String, length: Int) -> Bool {
        guard text.count > length,
              text.prefix(length).caseInsensitiveCompare(article) == .orderedSame,
              let next = text.dropFirst(length).first else { return false }
        return next.isWhitespace
    }

    func effectiveKey(_ raw: String, explicitSortTag: String?) -> String {
        let explicit = explicitSortTag?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let explicit, !explicit.isEmpty { return explicit }
        return key(raw)
    }

    func scriptGroup(_ text: String) -> ScriptGroup {
        guard let scalar = text.unicodeScalars.first else { return .symbol }
        let value = scalar.value
        if (0x41...0x5A).contains(value) || (0x61...0x7A).contains(value) { return .latin }
        if value < 0x80 { return .symbol }

        if inRanges(value, [(0x0370, 0x03FF), (0x1F00, 0x1FFF)]) { return .greek }
        if inRanges(value, [(0x0400, 0x052F), (0x2DE0, 0x2DFF), (0xA640, 0xA69F)]) { return .cyrillic }
        if inRanges(value, [(0x0600, 0x06FF), (0x0750, 0x077F), (0x08A0, 0x08FF), (0xFB50, 0xFDFF), (0xFE70, 0xFEFF)]) { return .arabic }
        if inRanges(value, [(0x0590, 0x05FF), (0xFB1D, 0xFB4F)]) { return .hebrew }
        if inRanges(value, [(0x0900, 0x097F), (0xA8E0, 0xA8FF)]) { return .devanagari }
        if (0x0E00...0x0E7F).contains(value) { return .thai }
        if inRanges(value, [(0x1100, 0x11FF), (0x3130, 0x318F), (0xA960, 0xA97F), (0xAC00, 0xD7AF), (0xD7B0, 0xD7FF)]) { return .hangul }
        if (0x3040...0x309F).contains(value) { return .hiragana }
        if inRanges(value, [(0x30A0, 0x30FF), (0x31F0, 0x31FF), (0xFF65, 0xFF9F)]) { return .katakana }
        if inRanges(value, [(0x3400, 0x4DBF), (0x4E00, 0x9FFF), (0xF900, 0xFAFF), (0x20000, 0x2FA1F)]) { return .han }

        if inRanges(value, [(0x00C0, 0x024F), (0x1E00, 0x1EFF), (0x2C60, 0x2C7F), (0xA720, 0xA7FF), (0xAB30, 0xAB6F)]) {
            return .latin
        }
        return CharacterSet.letters.contains(scalar) ? .other : .symbol
    }

    private func inRanges(_ value: UInt32, _ ranges: [(UInt32, UInt32)]) -> Bool {
        ranges.contains { value >= $0.0 && value <= $0.1 }
    }

    func compare(_ left: String, _ right: String) -> Int {
        compareKeys(key(left), key(right))
    }

    func compareExplicit(_ leftRaw: String, _ leftSortTag: String?,
                         _ rightRaw: String, _ rightSortTag: String?) -> Int {
        compareKeys(effectiveKey(leftRaw, explicitSortTag: leftSortTag),
                    effectiveKey(rightRaw, explicitSortTag: rightSortTag))
    }

    private func compareKeys(_ left: String, _ right: String) -> Int {
        let leftGroup = scriptGroup(left)
        let rightGroup = scriptGroup(right)
        if leftGroup != rightGroup { return leftGroup.rawValue - rightGroup.rawValue }

        let lhs = Self.normalizeNaturalDigits(left)
        let rhs = Self.normalizeNaturalDigits(right)
        let compareLocale = leftGroup.locale ?? locale
        let primary = lhs.compare(rhs, options: [.numeric, .caseInsensitive, .diacriticInsensitive],
                                  range: nil, locale: compareLocale)
        if primary != .orderedSame { return primary.rawValue }
        let tertiary = lhs.compare(rhs, options: [.numeric], range: nil, locale: compareLocale)
        if tertiary != .orderedSame { return tertiary.rawValue }
        return left.compare(right).rawValue
    }

    func label(_ name: String) -> String {
        labelKey(key(name))
    }

    func labelExplicit(_ raw: String, explicitSortTag: String?) -> String {
        labelKey(effectiveKey(raw, explicitSortTag: explicitSortTag))
    }

    private func labelKey(_ value: String) -> String {
        guard let first = value.unicodeScalars.first else { return "#" }
        let scalarValue = first.value
        if (0x41...0x5A).contains(scalarValue) { return String(first) }
        if (0x61...0x7A).contains(scalarValue) { return String(first).uppercased(with: locale) }
        if scalarValue < 0x80 && !CharacterSet.letters.contains(first) { return "#" }

        let group = scriptGroup(value)
        if let label = group.railLabel { return label }

        let original = String(first).uppercased(with: locale)
        let base = original.folding(options: [.diacriticInsensitive], locale: locale)
        let equivalent = original.compare(base, options: [.diacriticInsensitive, .caseInsensitive],
                                           range: nil, locale: locale) == .orderedSame
        return equivalent ? base : original
    }

    private static func normalizeNaturalDigits(_ text: String) -> String {
        let scalars = Array(text.unicodeScalars)
        guard scalars.contains(where: { (0x30...0x39).contains($0.value) }) else { return text }
        var output = ""
        var index = 0
        while index < scalars.count {
            if (0x30...0x39).contains(scalars[index].value) {
                let start = index
                while index < scalars.count && (0x30...0x39).contains(scalars[index].value) { index += 1 }
                var significant = start
                while significant < index - 1 && scalars[significant].value == 0x30 { significant += 1 }
                let length = index - significant
                if length < 12 {
                    output += String(repeating: "0", count: 12 - length)
                }
                output += String(String.UnicodeScalarView(scalars[significant..<index]))
            } else {
                output.unicodeScalars.append(scalars[index])
                index += 1
            }
        }
        return output
    }

    static func compareNaturalPathIgnoreCase(_ lhs: String, _ rhs: String) -> Int {
        if lhs == rhs { return 0 }
        let left = lhs.split(separator: "/", omittingEmptySubsequences: false)
        let right = rhs.split(separator: "/", omittingEmptySubsequences: false)
        let count = min(left.count, right.count)
        for index in 0..<count {
            let result = compareNaturalIgnoreCase(String(left[index]), String(right[index]))
            if result != 0 { return result }
        }
        return left.count - right.count
    }

    static func compareNaturalIgnoreCase(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs.unicodeScalars)
        let b = Array(rhs.unicodeScalars)
        var i = 0
        var j = 0
        var paddingTie = 0

        while i < a.count && j < b.count {
            let av = a[i].value
            let bv = b[j].value
            if (0x30...0x39).contains(av) && (0x30...0x39).contains(bv) {
                var aEnd = i
                while aEnd < a.count && (0x30...0x39).contains(a[aEnd].value) { aEnd += 1 }
                var bEnd = j
                while bEnd < b.count && (0x30...0x39).contains(b[bEnd].value) { bEnd += 1 }
                let comparison = compareDigitRuns(a, i, aEnd, b, j, bEnd)
                if comparison != 0 { return comparison }
                if paddingTie == 0 {
                    let lengthDifference = (aEnd - i) - (bEnd - j)
                    if lengthDifference != 0 { paddingTie = lengthDifference }
                }
                i = aEnd
                j = bEnd
            } else {
                let lowerA = String(a[i]).lowercased().unicodeScalars.first?.value ?? av
                let lowerB = String(b[j]).lowercased().unicodeScalars.first?.value ?? bv
                if lowerA != lowerB { return lowerA < lowerB ? -1 : 1 }
                i += 1
                j += 1
            }
        }
        if i < a.count || j < b.count { return (a.count - i) - (b.count - j) }
        return paddingTie
    }

    private static func compareDigitRuns(_ a: [Unicode.Scalar], _ aStart: Int, _ aEnd: Int,
                                         _ b: [Unicode.Scalar], _ bStart: Int, _ bEnd: Int) -> Int {
        var ai = aStart
        var bi = bStart
        while ai < aEnd - 1 && a[ai].value == 0x30 { ai += 1 }
        while bi < bEnd - 1 && b[bi].value == 0x30 { bi += 1 }
        let aLength = aEnd - ai
        let bLength = bEnd - bi
        if aLength != bLength { return aLength - bLength }
        for offset in 0..<aLength {
            let av = a[ai + offset].value
            let bv = b[bi + offset].value
            if av != bv { return av < bv ? -1 : 1 }
        }
        return 0
    }
}
