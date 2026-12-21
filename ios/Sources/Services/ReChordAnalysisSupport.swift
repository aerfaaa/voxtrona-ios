import Foundation

/// Keeps Automix analysis reads pinned to ReChord's canonical YouTube Opus rendition.
enum ReChordAutomixAnalysisSource {
    static let opusQueryParameter = "automix_opus"

    static func isCanonicalYouTubeRendition(videoID: String?, cacheKey: String) -> Bool {
        videoID == nil || cacheKey == videoID
    }

    static func opusURI(videoID: String) -> String {
        "bitchord://watch?v=\(videoID)&\(opusQueryParameter)=1"
    }

    static func requestsYouTubeOpus(marker: String?) -> Bool {
        marker == "1"
    }
}

/// Platform-neutral analysis diagnostics sink, matching ReChord's AnalysisLog.
final class ReChordAnalysisLog {
    static let shared = ReChordAnalysisLog()

    private let lock = NSLock()
    private var sink: ((String, Error?) -> Void)?

    private init() {}

    func install(sink: ((String, Error?) -> Void)?) {
        lock.lock()
        self.sink = sink
        lock.unlock()
    }

    func warn(_ message: String, error: Error? = nil) {
        lock.lock()
        let current = sink
        lock.unlock()
        current?(message, error)
    }
}
