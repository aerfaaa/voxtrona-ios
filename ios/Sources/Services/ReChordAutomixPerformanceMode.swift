import Foundation

/// CPU budget for Automix analysis, not the audible mix algorithm.
enum ReChordAutomixPerformanceMode: Int, Codable, CaseIterable {
    case efficient = 1
    case balanced = 2
    case performance = 4

    var inferenceThreads: Int { rawValue }
    var yieldsToPlayback: Bool { self == .efficient }
}
