import Foundation

/// One playlist reorder operation: move an entry immediately before another,
/// or to the end when `before` is nil. Direct translation of ReChord's
/// shared data/model/PlaylistOrder.kt.
struct ReChordPlaylistMove: Equatable {
    let setVideoID: String
    let before: String?
}

enum ReChordPlaylistOrder {
    static func moves(current: [String], target: [String]) -> [ReChordPlaylistMove] {
        if current == target { return [] }
        let currentSet = Set(current)
        let targetSet = Set(target)
        guard current.count == target.count,
              currentSet == targetSet,
              currentSet.count == current.count else {
            return []
        }

        let positions = Dictionary(uniqueKeysWithValues: current.enumerated().map { ($0.element, $0.offset) })
        let targetPositions = target.map { positions[$0]! }
        let stayIndices = Set(longestIncreasingRun(targetPositions))
        let stay = Set(stayIndices.map { target[$0] })

        var result: [ReChordPlaylistMove] = []
        for index in target.indices.reversed() {
            let id = target[index]
            if stay.contains(id) { continue }
            let before = target.index(after: index) < target.endIndex ? target[target.index(after: index)] : nil
            result.append(ReChordPlaylistMove(setVideoID: id, before: before))
        }
        return result
    }

    /// Returns indices of one longest strictly increasing subsequence.
    private static func longestIncreasingRun(_ values: [Int]) -> [Int] {
        guard !values.isEmpty else { return [] }
        var tails = Array(repeating: 0, count: values.count)
        var previous = Array(repeating: -1, count: values.count)
        var length = 0

        for i in values.indices {
            var low = 0
            var high = length
            while low < high {
                let mid = (low + high) >> 1
                if values[tails[mid]] < values[i] {
                    low = mid + 1
                } else {
                    high = mid
                }
            }
            if low > 0 { previous[i] = tails[low - 1] }
            tails[low] = i
            if low == length { length += 1 }
        }

        var run: [Int] = []
        var at = tails[length - 1]
        while at >= 0 {
            run.append(at)
            at = previous[at]
        }
        return Array(run.reversed())
    }
}
