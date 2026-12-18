import AppIntents

struct TogglePlaybackIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle playback"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        Player.active?.toggle()
        return .result()
    }
}

struct NextTrackIntent: AppIntent {
    static var title: LocalizedStringResource = "Next track"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        Player.active?.next()
        return .result()
    }
}

struct AuralisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TogglePlaybackIntent(), phrases: ["Toggle playback in \(.applicationName)"],
                    shortTitle: "Toggle playback", systemImageName: "playpause")
        AppShortcut(intent: NextTrackIntent(), phrases: ["Next track in \(.applicationName)"],
                    shortTitle: "Next track", systemImageName: "forward.end")
    }
}
