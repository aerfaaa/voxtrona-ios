import Foundation

// Faithful Swift translation of ReChord's shared EqualizerCurve.kt,
// EqualizerPreset.kt and PeakLimiter.kt. The original Kotlin algorithms
// remain the behavioural source of truth.

enum ReChordFilterKind: Equatable {
    case bell
    case lowShelf
    case highShelf
}

struct ReChordFilterSlot: Equatable {
    let kind: ReChordFilterKind
    let frequencyHz: Float
}

enum ReChordEQLayout {
    static let legacy7BandsHz: [Float] = [60, 150, 400, 1_000, 2_500, 6_000, 14_000]
    static let manualBandsHz: [Float] = [31, 55, 100, 175, 315, 560, 1_000, 1_800, 3_200, 5_600, 10_000, 16_000]
    static let manualQ: Float = 2.95
    static let manualEdgeBellQ: Float = 1.75
    static let manualShelfQ: Float = 0.707
    static let manualFirst = 0
    static let manualCount = 12
    static let toneLow = 12
    static let toneMid = 13
    static let toneHigh = 14
    static let slotCount = 15
    static let manualRangeDB: Float = 12
    static let preampRangeDB: Float = 12
    static let toneSteps = 5
    static let toneDBPerStep: Float = 1.2
    static let toneTiltHz: [Float] = [250, 4_000]

    static let slots: [ReChordFilterSlot] = {
        var result = manualBandsHz.enumerated().map { index, hz in
            ReChordFilterSlot(
                kind: index == 0 ? .lowShelf : (index == manualBandsHz.count - 1 ? .highShelf : .bell),
                frequencyHz: hz
            )
        }
        result.append(ReChordFilterSlot(kind: .lowShelf, frequencyHz: 250))
        result.append(ReChordFilterSlot(kind: .bell, frequencyHz: 1_000))
        result.append(ReChordFilterSlot(kind: .highShelf, frequencyHz: 4_000))
        return result
    }()
}

struct ReChordEQCurve: Equatable {
    let gainsDB: [Float]
    let qs: [Float]
    let preampDB: Float

    static let flat = of(
        gainsDB: Array(repeating: 0, count: ReChordEQLayout.slotCount),
        qs: Array(repeating: 0.707, count: ReChordEQLayout.slotCount)
    )

    static func of(gainsDB: [Float], qs: [Float]) -> ReChordEQCurve {
        let gains = Array(gainsDB.prefix(ReChordEQLayout.slotCount)) +
            Array(repeating: 0, count: max(0, ReChordEQLayout.slotCount - gainsDB.count))
        let qValues = Array(qs.prefix(ReChordEQLayout.slotCount)) +
            Array(repeating: 0.707, count: max(0, ReChordEQLayout.slotCount - qs.count))
        return ReChordEQCurve(
            gainsDB: gains,
            qs: qValues,
            preampDB: ReChordEqualizer.preampFor(gainsDB: gains, qs: qValues)
        )
    }
}

enum ReChordEqualizer {
    private static func sanitizeDB(_ value: Float, range: Float) -> Float {
        value.isFinite ? min(max(value, -range), range) : 0
    }

    static func migrateBands(_ saved: [Float]) -> [Float] {
        if saved.isEmpty {
            return Array(repeating: 0, count: ReChordEQLayout.manualCount)
        }
        if saved.count == ReChordEQLayout.manualCount {
            return saved.map { sanitizeDB($0, range: ReChordEQLayout.manualRangeDB) }
        }
        if saved.count == ReChordEQLayout.legacy7BandsHz.count {
            let clean = saved.map { sanitizeDB($0, range: ReChordEQLayout.manualRangeDB) }
            let oldLog = ReChordEQLayout.legacy7BandsHz.map { log10(Double($0)) }
            return ReChordEQLayout.manualBandsHz.map { targetHz in
                let x = log10(Double(targetHz))
                let raw: Float
                if x <= oldLog[0] {
                    raw = clean[0]
                } else if x >= oldLog[oldLog.count - 1] {
                    raw = clean[clean.count - 1]
                } else {
                    var i = 0
                    while i < oldLog.count - 2 && x > oldLog[i + 1] { i += 1 }
                    let span = max(oldLog[i + 1] - oldLog[i], 1e-6)
                    let t = Float(min(max((x - oldLog[i]) / span, 0), 1))
                    raw = clean[i] + (clean[i + 1] - clean[i]) * t
                }
                let snapped = (raw * 2).rounded(.toNearestOrEven) / 2
                return sanitizeDB(snapped, range: ReChordEQLayout.manualRangeDB)
            }
        }
        return (0..<ReChordEQLayout.manualCount).map { index in
            sanitizeDB(index < saved.count ? saved[index] : 0, range: ReChordEQLayout.manualRangeDB)
        }
    }

    static func manualCurve(
        bandsDB: [Float],
        manualPreampDB: Float = 0,
        autoPreamp: Bool = true
    ) -> ReChordEQCurve {
        var gains = Array(repeating: Float(0), count: ReChordEQLayout.slotCount)
        var qs = Array(repeating: Float(0.707), count: ReChordEQLayout.slotCount)
        for band in 0..<ReChordEQLayout.manualCount {
            let slot = ReChordEQLayout.manualFirst + band
            let value = band < bandsDB.count ? bandsDB[band] : 0
            gains[slot] = sanitizeDB(value, range: ReChordEQLayout.manualRangeDB)
            let kind = ReChordEQLayout.slots[slot].kind
            qs[slot] = kind != .bell
                ? ReChordEQLayout.manualShelfQ
                : ((band == 1 || band == ReChordEQLayout.manualCount - 2)
                    ? ReChordEQLayout.manualEdgeBellQ : ReChordEQLayout.manualQ)
        }
        let userPreamp = sanitizeDB(manualPreampDB, range: ReChordEQLayout.preampRangeDB)
        let effective = autoPreamp
            ? min(max(preampFor(gainsDB: gains, qs: qs) + userPreamp,
                      -ReChordEQLayout.preampRangeDB * 2), ReChordEQLayout.preampRangeDB)
            : userPreamp
        return ReChordEQCurve(gainsDB: gains, qs: qs, preampDB: effective)
    }

    static func toneCurve(x: Int, y: Int, focused: Bool) -> ReChordEQCurve {
        var gains = Array(repeating: Float(0), count: ReChordEQLayout.slotCount)
        var qs = Array(repeating: Float(0.707), count: ReChordEQLayout.slotCount)
        let tilt = Float(min(max(x, -ReChordEQLayout.toneSteps), ReChordEQLayout.toneSteps)) * ReChordEQLayout.toneDBPerStep
        let contour = Float(min(max(y, -ReChordEQLayout.toneSteps), ReChordEQLayout.toneSteps)) * ReChordEQLayout.toneDBPerStep
        gains[ReChordEQLayout.toneLow] = -tilt
        gains[ReChordEQLayout.toneHigh] = tilt
        gains[ReChordEQLayout.toneMid] = contour
        let shelfQ: Float = focused ? 0.9 : 0.5
        let bellQ: Float = focused ? 2.2 : 0.7
        qs[ReChordEQLayout.toneLow] = shelfQ
        qs[ReChordEQLayout.toneHigh] = shelfQ
        qs[ReChordEQLayout.toneMid] = bellQ
        return ReChordEQCurve.of(gainsDB: gains, qs: qs)
    }

    fileprivate static func preampFor(gainsDB: [Float], qs: [Float]) -> Float {
        var peak: Float = 0
        for point in 0..<96 {
            let fraction = Double(point) / 95
            let hz = Float(20 * pow(1_000, fraction))
            var sum: Float = 0
            for slot in 0..<ReChordEQLayout.slotCount {
                sum += sectionGainDB(
                    slot: ReChordEQLayout.slots[slot],
                    gainDB: gainsDB[slot],
                    q: qs[slot],
                    hz: hz
                )
            }
            if sum > peak { peak = sum }
        }
        return -peak * 0.5
    }

    static func sectionGainDB(slot: ReChordFilterSlot, gainDB: Float, q: Float, hz: Float) -> Float {
        if abs(gainDB) < 0.01 { return 0 }
        let a = pow(10.0, Double(gainDB) / 40.0)
        let a2 = a * a
        let x = Double(hz / slot.frequencyHz)
        let x2 = x * x
        let qq = Double(q * q)
        let magnitude: Double
        switch slot.kind {
        case .bell:
            let flat = (1 - x2) * (1 - x2)
            magnitude = sqrt((flat + x2 * a2 / qq) / (flat + x2 / (a2 * qq)))
        case .lowShelf:
            let common = x2 * a / qq
            magnitude = a * sqrt(((a - x2) * (a - x2) + common) /
                                  ((1 - a * x2) * (1 - a * x2) + common))
        case .highShelf:
            let common = x2 * a / qq
            magnitude = a * sqrt(((1 - a * x2) * (1 - a * x2) + common) /
                                  ((a - x2) * (a - x2) + common))
        }
        return Float(20 * log10(magnitude))
    }
}

struct ReChordCustomEqualizerPreset: Equatable {
    let id: String
    let name: String
    let bandsDB: [Float]
    var preampDB: Float = 0

    func matches(bands: [Float], preamp: Float) -> Bool {
        bandsDB.count == bands.count &&
            abs(preampDB - preamp) < 0.05 &&
            bandsDB.indices.allSatisfy { abs(bandsDB[$0] - bands[$0]) < 0.05 }
    }
}

enum ReChordEqualizerPreset: CaseIterable {
    case flat, acoustic, bassBoost, bassCut, vocal, trebleBoost, trebleCut, loudness
    case spokenWord, electronic, rock, hipHop, jazz, classical, smallSpeakers, lateNight, custom

    var bandsDB: [Float] {
        switch self {
        case .flat: return [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        case .acoustic: return [3, 2.5, 1.5, 1, 0, 1.5, 2, 2.5, 2, 2, 1.5, 1]
        case .bassBoost: return [6, 5.5, 4, 2.5, 1, 0, 0, 0, 0, 0, 0, 0]
        case .bassCut: return [-6, -5.5, -4, -2.5, -1, 0, 0, 0, 0, 0, 0, 0]
        case .vocal: return [-3, -2.5, -1.5, 0, 1.5, 3.5, 3.5, 2.5, 1.5, 0.5, -0.5, -1]
        case .trebleBoost: return [0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 4.5, 5]
        case .trebleCut: return [0, 0, 0, 0, 0, 0, -1, -2, -3, -4, -4.5, -5]
        case .loudness: return [6, 5, 3.5, 1.5, 0, -1.5, -1.5, 0, 1.5, 3, 4, 5]
        case .spokenWord: return [-5, -4.5, -2.5, 0, 2, 4, 3.5, 2.5, 1.5, 0, -1.5, -2.5]
        case .electronic: return [5.5, 4.5, 3, 0.5, -1, 0, 0.5, 1.5, 2.5, 3.5, 4, 4]
        case .rock: return [4.5, 3.5, 2.5, 0.5, -1, -1.5, 0, 1.5, 2.5, 3, 3.5, 3.5]
        case .hipHop: return [6, 5.5, 4, 2, 0, -1, 0, 1, 2, 2.5, 2.5, 2.5]
        case .jazz: return [3, 2.5, 1.5, 0.5, 0, 1, 1.5, 1.5, 2, 2, 2.5, 2.5]
        case .classical: return [3, 2.5, 2, 1, 0, 0, 0.5, 1.5, 2, 2.5, 3, 3]
        case .smallSpeakers: return [5, 4.5, 4, 3, 1.5, 0.5, 0, -0.5, -1, -1.5, -2, -2]
        case .lateNight: return [3, 2.5, 1, 0.5, 0, 1.5, 1.5, 0.5, -0.5, -1.5, -2.5, -3]
        case .custom: return []
        }
    }

    func matches(_ bands: [Float]) -> Bool {
        self != .custom && bandsDB.count == bands.count &&
            bandsDB.indices.allSatisfy { abs(bandsDB[$0] - bands[$0]) < 0.05 }
    }

    static func matching(_ bands: [Float]) -> ReChordEqualizerPreset {
        allCases.first(where: { $0.matches(bands) }) ?? .custom
    }
}

/// Frame-linked peak catcher ported from ReChord's PeakLimiter.kt.
struct ReChordPeakLimiter {
    static let ceiling: Float = 0.985
    private var releaseCoefficient: Float = 1
    private var reduction: Float = 1

    mutating func configure(sampleRate: Int) {
        releaseCoefficient = sampleRate <= 0
            ? 1
            : Float(1 - exp(-1.0 / (0.1 * Double(sampleRate))))
        reduction = 1
    }

    mutating func reset() { reduction = 1 }

    mutating func gain(for peak: Float) -> Float {
        let wanted = peak > Self.ceiling ? Self.ceiling / peak : 1
        reduction = wanted < reduction
            ? wanted
            : reduction + (wanted - reduction) * releaseCoefficient
        return reduction
    }
}
