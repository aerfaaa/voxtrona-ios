/*
 * Translated from ReChord's shared/playback/smart/LoopMix.kt.
 * ReChord's source identifies this implementation as an AGPL-3.0-or-later
 * adaptation of the web player's LoopMix, combined into ReChord under GPL-3.0-or-later.
 * This derivative file remains subject to AGPL-3.0-or-later under section 13.
 * Copyright (C) 2026 Kushagra Singh. Distributed WITHOUT ANY WARRANTY.
 */

import Foundation

/// ReChord's beat-locked loop-transition planner. This is a pure planning model;
/// the audio renderer and player handoff are separate platform implementations.
enum ReChordLoopMix {
    static let loopBars = 4
    private static let loopLengths = [4, 2, 1]
    static let enterBars = 4
    static let exitBars = 2
    static let settleBars = 2
    static let maxBPMPerBar = 2.5
    static let minRampBars = 2
    static let maxRampBars = 24
    static let maxSungShare = 0.03
    static let maxSungRunSeconds = 0.2
    static let minMaskCoverage = 0.8
    static let lyricGuardSeconds = 0.3
    static let lyricLeadSeconds = 0.15
    static let lyricTailSeconds = 0.35
    static let lyricOpenLineSeconds = 10.0
    static let openLineCertainSeconds = 2.0
    static let minLoudness = 0.6
    static let silentRMS = 0.01
    static let outSearchSeconds = 60.0
    static let inSearchSeconds = 45.0
    static let handoverSeconds = 0.025
    static let bassCutDB = -18.0
    static let highPassFromHz = 20.0
    static let highPassToHz = 1_500.0

    enum Check: String, Codable, Equatable { case lyrics = "LYRICS", mask = "MASK", lyricsAndMask = "LYRICS_AND_MASK" }

    struct Span: Equatable {
        let start: Double
        let end: Double
        let certainUntil: Double
        init(start: Double, end: Double, certainUntil: Double? = nil) {
            self.start = start
            self.end = end
            self.certainUntil = certainUntil ?? end
        }
    }

    struct Line: Equatable {
        let timeMs: Int64
        let endMs: Int64?
        let blank: Bool
    }

    struct Pick: Equatable {
        let loopStart: Double
        let loopEnd: Double
        let bars: Int
        let beatSeconds: Double
        let bpm: Double
        let vocal: Double
        let checkedBy: Check
        var beats: Int { bars * 4 }
    }

    struct Plan: Equatable {
        let out: Pick
        let incoming: Pick
        let fold: Double
        let enterBars: Int
        let rampBars: Int
        let exitBars: Int
        let totalBars: Int
        var targetBPM: Double { incoming.bpm / fold }
    }

    struct MaskStats: Equatable {
        let share: Double
        let longestRunSeconds: Double
    }

    private struct Grid {
        let beatSeconds: Double
        let anchor: Double
        var barSeconds: Double { beatSeconds * 4 }
    }

    private struct Loop {
        let start: Double
        let end: Double
    }

    private struct Clean {
        let start: Double
        let end: Double
        let bars: Int
        let vocal: Double
        let checkedBy: Check
    }

    private struct Rejections: CustomStringConvertible {
        var loops = 0
        var quiet = 0
        var lyrics = 0
        var unmasked = 0
        var sung = 0

        var description: String {
            loops == 0
                ? "no bar lines in the search"
                : "\(loops) loops: \(quiet) quiet, \(lyrics) sung (lyrics), \(sung) sung (mask), \(unmasked) unmeasured"
        }
    }

    static func plan(
        outgoing: ReChordTrackAnalysis,
        outgoingDuration: Double,
        incoming: ReChordTrackAnalysis,
        incomingDuration: Double,
        earliestOutgoingSeconds: Double,
        sungOutgoing: [Span]? = nil,
        sungIncoming: [Span]? = nil,
        outgoingIsVideo: Bool = false,
        incomingIsVideo: Bool = false,
        diagnostic: ((String) -> Void)? = nil
    ) -> Plan? {
        if outgoingIsVideo || incomingIsVideo {
            diagnostic?("a music video")
            return nil
        }
        guard let outGrid = constantGrid(outgoing) else {
            diagnostic?("no grid on the outgoing song")
            return nil
        }
        guard let inGrid = constantGrid(incoming) else {
            diagnostic?("no grid on the incoming song")
            return nil
        }

        var outCount = Rejections()
        var inCount = Rejections()
        let outEnd = outgoingDuration - 0.5
        let outFirst = max(earliestOutgoingSeconds, outgoingDuration - outSearchSeconds)
        guard let outPick = firstClean(
            candidates: { bars in
                Array(loopsBetween(side: outgoing.tailBeats, grid: outGrid, from: outFirst, to: outEnd, bars: bars).reversed())
            },
            analysis: outgoing, sung: sungOutgoing, beatSeconds: outGrid.beatSeconds, count: &outCount
        ) else {
            diagnostic?("outgoing: \(outCount)")
            return nil
        }

        let inEnd = min(inSearchSeconds + Double(loopBars) * inGrid.barSeconds, incomingDuration - 20)
        guard let inPick = firstClean(
            candidates: { bars in
                loopsBetween(side: incoming.headBeats, grid: inGrid, from: 0, to: inEnd, bars: bars)
            },
            analysis: incoming, sung: sungIncoming, beatSeconds: inGrid.beatSeconds, count: &inCount
        ) else {
            diagnostic?("incoming: \(inCount)")
            return nil
        }

        let outBeat = (outPick.end - outPick.start) / Double(outPick.bars * 4)
        let inBeat = (inPick.end - inPick.start) / Double(inPick.bars * 4)
        let outBPM = 60 / outBeat
        let inBPM = 60 / inBeat
        let folds = [1.0, 2.0, 0.5]
        let fold = folds.min { abs(log(inBPM / $0 / outBPM)) < abs(log(inBPM / $1 / outBPM)) } ?? 1
        let target = inBPM / fold
        let rampBars = min(max(Int(ceil(abs(target - outBPM) / maxBPMPerBar)), minRampBars), maxRampBars)
        let incomingLoopOutBars = Double(inPick.bars) / fold
        let totalBars = Int((ceil(Double(enterBars + rampBars + exitBars) / incomingLoopOutBars) * incomingLoopOutBars).rounded())

        func makePick(_ clean: Clean, beat: Double, bpm: Double) -> Pick {
            Pick(
                loopStart: clean.start, loopEnd: clean.end, bars: clean.bars,
                beatSeconds: beat, bpm: bpm, vocal: clean.vocal, checkedBy: clean.checkedBy
            )
        }
        return Plan(
            out: makePick(outPick, beat: outBeat, bpm: outBPM),
            incoming: makePick(inPick, beat: inBeat, bpm: inBPM),
            fold: fold,
            enterBars: enterBars,
            rampBars: rampBars,
            exitBars: totalBars - enterBars - rampBars,
            totalBars: totalBars
        )
    }

    private static func constantGrid(_ analysis: ReChordTrackAnalysis) -> Grid? {
        let beat = analysis.beatInterval.isFinite && analysis.beatInterval > 0
            ? analysis.beatInterval
            : (analysis.bpm.isFinite && analysis.bpm > 0 ? 60 / analysis.bpm : 0)
        guard beat > 0 else { return nil }
        let anchor = analysis.downbeats.first(where: { $0.isFinite }) ?? analysis.firstBeat
        guard anchor.isFinite else { return nil }
        return Grid(beatSeconds: beat, anchor: anchor)
    }

    private static func loopsBetween(
        side: ReChordBeatSide?,
        grid: Grid,
        from: Double,
        to: Double,
        bars: Int
    ) -> [Loop] {
        var loops: [Loop] = []
        if let side, side.bpm > 0, side.downbeats.count >= bars + 1 {
            let beat = 60 / side.bpm
            for start in side.downbeats {
                if start < from { continue }
                let target = start + Double(bars * 4) * beat
                let end = nearest(side.downbeats, target: target)
                if abs(end - target) > beat / 4 || end > to { continue }
                loops.append(Loop(start: start, end: end))
            }
            if !loops.isEmpty { return loops }
        }
        guard to >= from else { return loops }
        let bar = grid.barSeconds
        let length = Double(bars) * bar
        var time = grid.anchor + ceil((from - grid.anchor) / bar) * bar
        while time + length <= to {
            loops.append(Loop(start: time, end: time + length))
            time += bar
        }
        return loops
    }

    private static func nearest(_ sorted: [Double], target: Double) -> Double {
        var low = 0
        var high = sorted.count - 1
        while low < high {
            let mid = (low + high) >> 1
            if sorted[mid] < target { low = mid + 1 } else { high = mid }
        }
        let after = sorted[low]
        guard low > 0 else { return after }
        let before = sorted[low - 1]
        return abs(before - target) <= abs(after - target) ? before : after
    }

    private static func firstClean(
        candidates: (Int) -> [Loop],
        analysis: ReChordTrackAnalysis,
        sung: [Span]?,
        beatSeconds: Double,
        count: inout Rejections
    ) -> Clean? {
        for bars in loopLengths {
            let loops = candidates(bars)
            guard !loops.isEmpty else { continue }
            count.loops += loops.count
            let louds = loops.map { quietestBar(analysis.levelWindows, loop: $0, bars: bars) }
            let known = louds.filter { !$0.isNaN }.sorted()
            let typical = known.isEmpty ? Double.nan : known[min(known.count - 1, Int(floor(Double(known.count) * 0.6)))]
            for (index, loop) in loops.enumerated() {
                let loud = louds[index]
                if !loud.isNaN && (loud < typical * minLoudness || loud <= silentRMS) {
                    count.quiet += 1
                    continue
                }
                if let sung {
                    let from = loop.start - lyricGuardSeconds
                    let touching = sung.filter { $0.start < loop.end && $0.end > from }
                    if touching.contains(where: { $0.start < loop.end && $0.certainUntil > from }) {
                        count.lyrics += 1
                        continue
                    }
                    if touching.isEmpty {
                        return Clean(start: loop.start, end: loop.end, bars: bars, vocal: 0, checkedBy: .lyrics)
                    }
                    guard let mask = maskStats(analysis.vocalWindows, from: loop.start - beatSeconds, to: loop.end) else {
                        count.unmasked += 1
                        continue
                    }
                    if mask.share > maxSungShare || mask.longestRunSeconds > maxSungRunSeconds {
                        count.sung += 1
                        continue
                    }
                    return Clean(start: loop.start, end: loop.end, bars: bars, vocal: mask.share, checkedBy: .lyricsAndMask)
                }
                guard let mask = maskStats(analysis.vocalWindows, from: loop.start - beatSeconds, to: loop.end) else {
                    count.unmasked += 1
                    continue
                }
                if mask.share > maxSungShare || mask.longestRunSeconds > maxSungRunSeconds {
                    count.sung += 1
                    continue
                }
                return Clean(start: loop.start, end: loop.end, bars: bars, vocal: mask.share, checkedBy: .mask)
            }
        }
        return nil
    }

    private static func quietestBar(_ windows: [ReChordCurveWindow], loop: Loop, bars: Int) -> Double {
        guard !windows.isEmpty else { return .nan }
        var quietest = Double.infinity
        let bar = (loop.end - loop.start) / Double(bars)
        for index in 0..<bars {
            let rms = meanRMS(windows, from: loop.start + Double(index) * bar, to: loop.start + Double(index + 1) * bar)
            if rms.isNaN { return .nan }
            quietest = min(quietest, rms)
        }
        return quietest
    }

    private static func meanRMS(_ windows: [ReChordCurveWindow], from: Double, to: Double) -> Double {
        var sumSquares = 0.0
        var count = 0
        for window in windows {
            let a = max(0, Int(ceil((from - window.startTime) * window.frameRate)))
            let b = min(window.values.count, Int(floor((to - window.startTime) * window.frameRate)))
            if a >= b { continue }
            for index in a..<b {
                let rms = ReChordTrackAnalysis.rmsFromLevel(Double(window.values[index]))
                sumSquares += rms * rms
                count += 1
            }
        }
        return count == 0 ? .nan : sqrt(sumSquares / Double(count))
    }

    static func maskStats(_ windows: [ReChordCurveWindow], from: Double, to: Double) -> MaskStats? {
        var sung = 0
        var n = 0
        var covered = 0.0
        var run = 0
        var longest = 0
        var fps = 1.0
        for window in windows {
            let a = max(0, Int(ceil((from - window.startTime) * window.frameRate)))
            let b = min(window.values.count, Int(floor((to - window.startTime) * window.frameRate)))
            if a < b {
                for index in a..<b {
                    n += 1
                    if Double(window.values[index]) > ReChordTransitionPolicy.vocalActiveThreshold {
                        sung += 1
                        run += 1
                        longest = max(longest, run)
                    } else {
                        run = 0
                    }
                }
                covered += Double(b - a) / window.frameRate
                fps = window.frameRate
            }
        }
        return n > 0 && covered >= (to - from) * minMaskCoverage
            ? MaskStats(share: Double(sung) / Double(n), longestRunSeconds: Double(longest) / fps)
            : nil
    }

    static func sungSpans(_ lines: [Line]) -> [Span] {
        let sorted = lines.enumerated().sorted {
            if $0.element.timeMs != $1.element.timeMs {
                return $0.element.timeMs < $1.element.timeMs
            }
            return $0.offset < $1.offset
        }.map { $0.element }
        var spans: [Span] = []
        for (index, line) in sorted.enumerated() {
            if line.blank { continue }
            let start = Double(line.timeMs) / 1_000
            let next = sorted.dropFirst(index + 1).first(where: { $0.timeMs > line.timeMs })?.timeMs
            let stated = line.endMs.map { $0 > line.timeMs } ?? false
            let end: Double
            if stated, let endMs = line.endMs {
                end = Double(endMs) / 1_000
            } else {
                let nextTime = Double(next ?? (line.timeMs + 10_000)) / 1_000
                end = min(start + lyricOpenLineSeconds, nextTime)
            }
            let certain = stated ? end : min(end, start + openLineCertainSeconds)
            spans.append(Span(
                start: start - lyricLeadSeconds,
                end: end + lyricTailSeconds,
                certainUntil: certain + lyricTailSeconds
            ))
        }
        return spans
    }

    final class Clock {
        let plan: Plan
        let beats: Int
        let settleBeats: Int
        let rampFrom: Int
        let rampTo: Int
        let beatTimes: [Double]

        init(plan: Plan) {
            self.plan = plan
            beats = plan.totalBars * 4
            settleBeats = Int((Double(settleBars * 4) / plan.fold).rounded())
            rampFrom = plan.enterBars * 4
            rampTo = (plan.enterBars + plan.rampBars) * 4
            var times = Array(repeating: 0.0, count: beats + settleBeats + 1)
            for k in 0..<(beats + settleBeats) {
                let tempo: Double
                if k < rampFrom {
                    tempo = plan.out.bpm
                } else if k >= rampTo {
                    tempo = plan.targetBPM
                } else {
                    tempo = plan.out.bpm + (plan.targetBPM - plan.out.bpm) *
                        (Double(k - rampFrom) + 0.5) / Double(rampTo - rampFrom)
                }
                times[k + 1] = times[k] + 60 / tempo
            }
            beatTimes = times
        }

        func tempo(_ beat: Int) -> Double {
            if beat < rampFrom { return plan.out.bpm }
            if beat >= rampTo { return plan.targetBPM }
            return plan.out.bpm + (plan.targetBPM - plan.out.bpm) *
                (Double(beat - rampFrom) + 0.5) / Double(rampTo - rampFrom)
        }

        var enterEnd: Double { beatTimes[rampFrom] }
        var rampEnd: Double { beatTimes[rampTo] }
        var handoffAt: Double { beatTimes[(rampFrom + rampTo) / 2] }
        var swapBar: Double { 4 * 60 / tempo((rampFrom + rampTo) / 2) }
        var releaseAt: Double { beatTimes[beats] }
        var elementAt: Double { beatTimes[beats + settleBeats] }
        var elementTrackTime: Double { plan.incoming.loopEnd + (elementAt - releaseAt) }
        var inReleasePosition: Double { inPositionAt(beats) }

        func outPositionAt(_ beat: Int) -> Double {
            plan.out.loopStart + Double(beat) * plan.out.beatSeconds
        }

        func inPositionAt(_ beat: Int) -> Double {
            plan.incoming.loopStart + Double(beat) * plan.fold * plan.incoming.beatSeconds
        }

        func beatAt(_ time: Double) -> (beat: Int, fraction: Double) {
            if time < 0 { return (-1, 0) }
            var low = 0
            var high = beatTimes.count - 1
            while low < high {
                let mid = (low + high + 1) >> 1
                if beatTimes[mid] <= time { low = mid } else { high = mid - 1 }
            }
            let beat = low
            if beat + 1 >= beatTimes.count { return (beat, 0) }
            let fraction = min(1, (time - beatTimes[beat]) / (beatTimes[beat + 1] - beatTimes[beat]))
            return (beat, fraction)
        }
    }

    enum Side: Equatable { case outgoing, incoming }

    static func positionAt(clock: Clock, side: Side, time: Double) -> Double? {
        let plan = clock.plan
        if time < 0 { return nil }
        if side == .incoming && time >= clock.releaseAt {
            return plan.incoming.loopEnd + (time - clock.releaseAt)
        }
        if side == .outgoing && time >= clock.releaseAt { return nil }
        let (beat, fraction) = clock.beatAt(time)
        if beat >= clock.beats { return nil }
        if side == .outgoing {
            return plan.out.loopStart + (Double(beat % plan.out.beats) + fraction) * plan.out.beatSeconds
        }
        let foldedBeat = (Double(beat) * plan.fold).truncatingRemainder(dividingBy: Double(plan.incoming.beats))
        return plan.incoming.loopStart + (foldedBeat + fraction * plan.fold) * plan.incoming.beatSeconds
    }

    static func beatPhaseAt(clock: Clock, time: Double) -> Double? {
        guard time >= 0, time < (clock.beatTimes.last ?? 0) else { return nil }
        return clock.beatAt(time).fraction
    }
}
