import Foundation

/// Whether an alternate version may resume after preparation completes.
enum ReChordPlaybackResumePolicy {
    static func shouldResume(wasPlaying: Bool, currentlyRequested: Bool) -> Bool {
        wasPlaying && currentlyRequested
    }
}

enum ReChordCachedFlacReusePolicy {
    static func mayReuse(
        sourceEnabled: Bool,
        sourceComplete: Bool,
        sourcePermitted: Bool,
        renditionMatchesPreference: Bool
    ) -> Bool {
        sourceEnabled && sourceComplete && sourcePermitted && renditionMatchesPreference
    }
}

enum ReChordAudioOutputPCMMode: Equatable {
    case automatic
    case pcm16
    case float32
}

enum ReChordAudioRouteKind: Equatable {
    case phone
    case wired
    case usb
    case bluetooth
    case hdmi
    case other
}

/// Route-aware PCM float decision translated from ReChord's AudioOutputPolicy.
enum ReChordAudioOutputPolicy {
    static func shouldUseFloatOutput(
        requestedMode: ReChordAudioOutputPCMMode,
        isPreferredUSBRoute: Bool,
        advertisesPCMFloat: Bool
    ) -> Bool {
        requestedMode == .float32 && isPreferredUSBRoute && advertisesPCMFloat
    }

    static func shouldUseFloatOutput(
        requestedMode: ReChordAudioOutputPCMMode,
        routeKind: ReChordAudioRouteKind,
        advertisesPCMFloat: Bool,
        bluetoothCodecBitDepth: Int? = nil
    ) -> Bool {
        if routeKind == .phone { return false }
        if routeKind == .bluetooth && (bluetoothCodecBitDepth ?? 0) > 16 { return true }
        if requestedMode == .pcm16 { return false }
        return advertisesPCMFloat
    }

    static func isUnsafeFloatFLACDecoder(name: String) -> Bool {
        let normalized = name.lowercased()
        return normalized == "c2.sec.flac.decoder" ||
            (normalized.hasPrefix("omx.sec.") && normalized.contains("flac"))
    }
}

/// Memory/cache limits for the playback pipeline. Buffer-control integration is platform-specific.
struct ReChordPlaybackMemoryBudget {
    enum BufferRole {
        case active
        case standby
        case qualityCheck
    }

    private static let mib: Int64 = 1_048_576
    let constrained: Bool
    let tightHeap: Bool
    let backBufferMs: Int
    let browseCacheEntries: Int
    let artworkCacheBytes: Int64
    let playlistSnapshotCacheEntries: Int
    let analysisResultCacheEntries: Int
    let maxWholeTrackAnalysisSeconds: Double
    let innertubeParsePermits: Int
    private let pressureThresholdBytes: Int64

    init(heapLimitBytes: Int64, lowRamDevice: Bool) {
        constrained = lowRamDevice || heapLimitBytes <= 192 * Self.mib
        tightHeap = constrained || heapLimitBytes <= 268 * Self.mib
        backBufferMs = constrained ? 5_000 : 10_000
        browseCacheEntries = constrained ? 512 : 1_024
        artworkCacheBytes = min(heapLimitBytes / 10, constrained ? 16 * Self.mib : 48 * Self.mib)
        playlistSnapshotCacheEntries = constrained ? 6 : (tightHeap ? 10 : 16)
        analysisResultCacheEntries = constrained ? 128 : 256
        maxWholeTrackAnalysisSeconds = tightHeap ? 12 * 60 : 20 * 60
        innertubeParsePermits = tightHeap ? 2 : 4
        pressureThresholdBytes = heapLimitBytes - heapLimitBytes / 4
    }

    func isUnderPressure(usedHeapBytes: Int64) -> Bool {
        usedHeapBytes >= pressureThresholdBytes
    }

    func targetBytes(role: BufferRole, underPressure: Bool) -> Int {
        let targetMiB: Int
        switch role {
        case .active:
            targetMiB = underPressure ? 4 : (constrained ? 5 : 8)
        case .standby:
            targetMiB = underPressure ? 2 : (constrained ? 3 : 4)
        case .qualityCheck:
            targetMiB = underPressure ? 12 : (constrained ? 16 : 20)
        }
        return targetMiB * Int(Self.mib)
    }

    func minimumReadAheadUs(role: BufferRole) -> Int64 {
        switch role {
        case .active: return 3_000_000
        case .standby: return 4_000_000
        case .qualityCheck: return 16_000_000
        }
    }
}

enum ReChordVersionDisplayAction: Equatable {
    case showPicture
    case hidePicture
    case hideNativePicture
    case audioUnavailable

    static func forPlayback(
        isVideo: Bool,
        hasCompanionPicture: Bool,
        preferMusicOnlyActive: Bool = false,
        showsNativePicture: Bool? = nil
    ) -> ReChordVersionDisplayAction {
        let showsNativePicture = showsNativePicture ?? isVideo
        if hasCompanionPicture { return .hidePicture }
        if isVideo && !showsNativePicture { return .showPicture }
        if isVideo && preferMusicOnlyActive { return .hideNativePicture }
        if isVideo { return .audioUnavailable }
        return .showPicture
    }
}
