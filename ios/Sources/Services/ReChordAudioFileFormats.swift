import Foundation

/// Shared extension and codec rules translated from ReChord's AudioFileFormats.kt.
enum ReChordAudioFileFormats {
    static let scanExtensions: Set<String> = [
        "mp3", "mp2", "m4a", "m4b", "mp4", "alac", "flac", "wav",
        "aiff", "aif", "aifc", "ogg", "oga", "opus", "aac", "mka",
        "webm", "dsf", "dff", "wv", "ape", "ac3", "eac3", "dts",
        "amr", "3gp"
    ]
    static let possibleVideoExtensions: Set<String> = ["mp4", "webm", "3gp"]
    static let remoteAudioExtensions = scanExtensions.subtracting(["mp4", "3gp"])
    static let losslessExtensions: Set<String> = [
        "flac", "wav", "aiff", "aif", "aifc", "wv", "ape", "alac", "dsf", "dff"
    ]
    static let losslessCodecs: Set<String> = [
        "ALAC", "FLAC", "PCM", "LPCM", "WAV", "AIFF", "DSD", "WV", "APE", "TRUEHD", "MLP"
    ]
    private static let genericContainerExtensions: Set<String> = [
        "m4a", "m4b", "mp4", "mka", "webm", "ogg", "oga"
    ]
    static let fastHeaderExtensions: Set<String> = [
        "flac", "wav", "aiff", "aif", "aifc", "dsf", "dff", "alac",
        "m4a", "m4b", "mp4", "aac", "mp3", "mp2", "ogg", "oga",
        "opus", "wv", "ape", "webm", "mka"
    ]
    static let playlistExtensions: Set<String> = ["m3u", "m3u8", "pls", "cue", "xspf", "wpl"]
    static let watchedMediaExtensions = scanExtensions.union(playlistExtensions)
    static let directFileURIExtensions: Set<String> = [
        "m4a", "m4b", "m4p", "mp4", "aac", "3ga", "3gp", "3gpp",
        "alac", "amr", "awb", "wma", "aif", "aiff", "aifc", "mka",
        "webm", "ac3", "eac3", "dts", "dsf", "dff", "wv", "ape"
    ]

    static func extensionOf(_ nameOrPath: String?) -> String {
        guard let nameOrPath else { return "" }
        let normalizedPath = nameOrPath.replacingOccurrences(of: "\\", with: "/")
        let name = normalizedPath.components(separatedBy: "/").last ?? ""
        guard let dot = name.lastIndex(of: ".") else { return "" }
        return String(name[name.index(after: dot)...]).lowercased()
    }

    static func isAudioFileName(_ name: String) -> Bool {
        scanExtensions.contains(extensionOf(name))
    }

    static func isLossless(
        extension fileExtension: String?,
        codec: String? = nil,
        isLosslessHint: Bool? = nil
    ) -> Bool {
        if isLosslessHint == true { return true }
        if let codec {
            let normalizedCodec = codec.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if losslessCodecs.contains(normalizedCodec) { return true }
        }
        guard let fileExtension else { return false }
        let normalizedExtension = fileExtension.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased().drop(while: { $0 == "." })
        return losslessExtensions.contains(String(normalizedExtension))
    }

    static func displayFormat(extension fileExtension: String?, codec: String? = nil) -> String? {
        let ext = (fileExtension ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased().drop(while: { $0 == "." })
        let normalizedCodec = codec?.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let codecLabel = normalizedCodec.flatMap { $0.isEmpty ? nil : $0 }
        if let codecLabel, losslessCodecs.contains(codecLabel),
           ext.isEmpty || genericContainerExtensions.contains(String(ext)) {
            return codecLabel
        }
        switch String(ext) {
        case "aif", "aiff": return "AIFF"
        case "aifc": return "AIFC"
        case "": return codecLabel
        default: return String(ext).uppercased()
        }
    }
}
