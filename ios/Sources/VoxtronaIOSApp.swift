import SwiftUI
import SwiftData

@main @MainActor struct VoxtronaIOSApp: App {
    private let container: ModelContainer
    @StateObject private var player: Player
    @AppStorage("appearance") private var appearance = "System"
    @AppStorage("accent") private var accent = "Indigo"

    init() {
        do {
            let container = try ModelContainer(for: Song.self, Playlist.self, Listen.self)
            self.container = container
            _player = StateObject(wrappedValue: Player(context: container.mainContext))
        } catch { fatalError("Cannot open library database: \(error)") }
    }
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .preferredColorScheme(appearance == "Dark" ? .dark : appearance == "Light" ? .light : nil)
                .tint(accent == "Teal" ? .teal : accent == "Orange" ? .orange : .indigo)
                .onOpenURL { url in
                    guard url.scheme == "auralis" else { return }
                    if url.host == "toggle" { player.toggle() }
                    if url.host == "next" { player.next() }
                }
        }
        .modelContainer(container)
    }
}
