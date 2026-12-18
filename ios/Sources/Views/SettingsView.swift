import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var player: Player
    @Environment(\.modelContext) private var context
    @Query private var songs: [Song]
    @Query private var history: [Listen]
    @AppStorage("appearance") private var appearance = "System"
    @AppStorage("accent") private var accent = "Indigo"
    @AppStorage("playerStyle") private var style = "Artwork"
    @AppStorage("tabs") private var tabs = "Listen,Library,Search,Sound,Settings"
    @State private var query = ""
    @State private var exporting = false
    @State private var importing = false
    @State private var document = BackupDocument()
    @State private var pending: Backup?
    @State private var clear = false
    @State private var notice: String?
    @State private var sleepMinutes = 30.0
    @State private var iconChoice = "Default"
    private func matches(_ name: String) -> Bool { query.isEmpty || name.localizedCaseInsensitiveContains(query) }
    var body: some View {
        Form {
            if matches("Playback sleep timer") {
                Section("Playback") {
                    Stepper("Sleep timer: \(Int(sleepMinutes)) min", value: $sleepMinutes, in: 1...180)
                    Button("Start sleep timer") { player.sleepDeadline = Date().addingTimeInterval(sleepMinutes * 60) }
                    if let deadline = player.sleepDeadline {
                        Text("Pauses at \(deadline.formatted(date: .omitted, time: .shortened))")
                        Button("Cancel timer") { player.sleepDeadline = nil }
                    }
                    Text("The timer pauses playback when the selected time has elapsed.").font(.caption)
                }
            }
            if matches("Appearance themes accent player") {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        ForEach(["System", "Light", "Dark"], id: \.self) { Text($0) }
                    }
                    Picker("Accent", selection: $accent) {
                        ForEach(["Indigo", "Teal", "Orange"], id: \.self) { Text($0) }
                    }
                    Picker("Player style", selection: $style) {
                        ForEach(["Artwork", "Minimal", "Gradient"], id: \.self) { Text($0) }
                    }
                    if UIApplication.shared.supportsAlternateIcons {
                        Picker("App icon", selection: $iconChoice) {
                            ForEach(["Default", "Ember", "Ocean"], id: \.self) { Text($0) }
                        }
                        .onChange(of: iconChoice) { _, value in
                            UIApplication.shared.setAlternateIconName(value == "Default" ? nil : value) { error in
                                if let error { Task { @MainActor in notice = error.localizedDescription } }
                            }
                        }
                    }
                    Text("System accessibility settings control motion and text size.").font(.caption)
                    NavigationLink("Navigation tabs") { TabSettings() }
                }
            }
            if matches("Storage library files") {
                Section("Storage") {
                    LabeledContent("Imported audio", value: ByteCountFormatter.string(fromByteCount: songs.reduce(0) { $0 + $1.bytes }, countStyle: .file))
                    LabeledContent("Tracks", value: "\(songs.count)")
                }
            }
            if matches("Analytics privacy history replay") {
                Section("Listening data") {
                    NavigationLink("Replay and statistics") { StatisticsView() }
                    NavigationLink("Listening history") { HistoryView() }
                    Button("Clear listening history", role: .destructive) { clear = true }
                    Text("Listening activity stays on this device.").font(.caption)
                }
            }
            if matches("Backup restore") {
                Section("Backup and restore") {
                    Button("Export backup") {
                        do {
                            document = BackupDocument(data: try JSONEncoder().encode(Backup.create(context, sound: player.sound)))
                            exporting = true
                        } catch { notice = error.localizedDescription }
                    }
                    Button("Restore backup") { importing = true }
                    Text("Backups contain playlists, favourites, settings and history. Import audio separately before restoring. Restoring adds playlists.").font(.caption)
                }
            }
            if matches("About privacy audio sound equalizer spatial lyrics widgets") {
                Section("About") {
                    Text("Auralis · Local music player")
                    Text("Audio and listening data are stored on this device. Sound settings apply to the local audio engine.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Settings").searchable(text: $query)
        .onAppear { iconChoice = UIApplication.shared.alternateIconName ?? "Default" }
        .confirmationDialog("Clear all listening history?", isPresented: $clear, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) {
                player.clearHistory()
                for entry in history { context.delete(entry) }
                try? context.save()
            }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Auralis-backup") { result in
            if case .failure(let error) = result { notice = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                pending = try JSONDecoder().decode(Backup.self, from: Data(contentsOf: url))
            } catch { notice = error.localizedDescription }
        }
        .confirmationDialog("Restore backup?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("Restore") {
                if let pending {
                    do { try pending.restore(context, player: player); notice = "Backup restored." }
                    catch { notice = error.localizedDescription }
                }
                pending = nil
            }
            Button("Cancel", role: .cancel) { pending = nil }
        }
        .alert("Settings", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK") { notice = nil }
        } message: { Text(notice ?? "") }
    }
}

struct TabSettings: View {
    @AppStorage("tabs") private var stored = "Listen,Library,Search,Sound,Settings"
    @State private var order: [String] = []
    var body: some View {
        List {
            ForEach(order, id: \.self) { name in Text(name) }
                .onMove { from, to in
                    order.move(fromOffsets: from, toOffset: to)
                    stored = order.joined(separator: ",")
                }
                .onDelete { offsets in
                    for i in offsets.sorted(by: >) where order[i] != "Settings" { order.remove(at: i) }
                    stored = order.joined(separator: ",")
                }
            ForEach(TabNames.all.filter { !order.contains($0) }, id: \.self) { name in
                Button("Show \(name)") { order.append(name); stored = order.joined(separator: ",") }
            }
            Button("Reset") { order = TabNames.all; stored = order.joined(separator: ",") }
        }
        .environment(\.editMode, .constant(.active))
        .onAppear { order = stored.split(separator: ",").map(String.init) }
        .navigationTitle("Navigation")
    }
}
