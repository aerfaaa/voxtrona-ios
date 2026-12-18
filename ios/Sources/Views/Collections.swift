import SwiftUI
import SwiftData
import Charts

struct PlaylistsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Playlist.name) private var lists: [Playlist]
    @Query private var songs: [Song]
    @State private var name = ""
    @State private var editing: Playlist?
    @State private var prompt = false
    var body: some View {
        List {
            if lists.isEmpty { Text("Create a playlist to organise your music.").foregroundStyle(.secondary) }
            ForEach(lists) { list in
                NavigationLink(list.name) { PlaylistDetail(list: list, songs: songs) }
                    .contextMenu {
                        Button("Rename") { editing = list; name = list.name; prompt = true }
                        Button("Delete", role: .destructive) { context.delete(list) }
                    }
            }
            .onDelete { offsets in
                let displayed = lists
                let ids = Set(offsets.compactMap { displayed.indices.contains($0) ? displayed[$0].id : nil })
                for list in displayed where ids.contains(list.id) { context.delete(list) }
            }
        }
        .navigationTitle("Playlists")
        .toolbar { Button { editing = nil; name = ""; prompt = true } label: { Image(systemName: "plus") } }
        .alert(editing == nil ? "New playlist" : "Rename playlist", isPresented: $prompt) {
            TextField("Name", text: $name)
            Button("Save") {
                let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { return }
                if let editing { editing.name = clean } else { context.insert(Playlist(name: clean)) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct PlaylistDetail: View {
    @Bindable var list: Playlist
    let songs: [Song]
    @State private var adding = false
    @State private var selected = Set<UUID>()
    private var items: [Song] { list.songIDs.compactMap { id in songs.first { $0.id == id } } }
    var body: some View {
        let displayed = items
        List {
            if displayed.isEmpty { Text("Add tracks to this playlist.").foregroundStyle(.secondary) }
            ForEach(displayed) { SongRow(song: $0, songs: displayed) }
                .onDelete { offsets in
                    let ids = Set(offsets.compactMap { displayed.indices.contains($0) ? displayed[$0].id : nil })
                    list.removeSongs(ids)
                }
        }
        .navigationTitle(list.name)
        .toolbar { Button("Add") { selected.removeAll(); adding = true } }
        .sheet(isPresented: $adding) {
            NavigationStack {
                List(songs.filter { !list.songIDs.contains($0.id) }) { song in
                    Button {
                        if selected.contains(song.id) { selected.remove(song.id) } else { selected.insert(song.id) }
                    } label: {
                        HStack { Text(song.title); Spacer(); if selected.contains(song.id) { Image(systemName: "checkmark") } }
                    }
                }
                .navigationTitle("Add tracks")
                .toolbar {
                    Button("Add") {
                        list.songIDs += songs.filter { selected.contains($0.id) }.map(\.id)
                        adding = false
                    }
                }
            }
        }
    }
}

struct HistoryView: View {
    @Query(sort: \Listen.date, order: .reverse) private var history: [Listen]
    @Query private var songs: [Song]
    var body: some View {
        List {
            if history.isEmpty { Text("Listening history is empty.").foregroundStyle(.secondary) }
            ForEach(history) { entry in
                VStack(alignment: .leading) {
                    Text(entry.title)
                    Text("\(entry.artist) · \(entry.date.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }.navigationTitle("Listening history")
    }
}

struct MostPlayedView: View {
    @Query private var history: [Listen]
    @Query private var songs: [Song]
    private var ranked: [Song] {
        let counts = Dictionary(grouping: history.filter(\.counted), by: \.songID).mapValues(\.count)
        return songs.filter { counts[$0.id, default: 0] > 0 }
            .sorted { counts[$0.id, default: 0] > counts[$1.id, default: 0] }
    }
    var body: some View {
        List {
            if ranked.isEmpty { Text("Listen to tracks for at least 30 seconds to build this collection.").foregroundStyle(.secondary) }
            ForEach(ranked) { SongRow(song: $0, songs: ranked) }
        }.navigationTitle("Most played")
    }
}

struct StatisticsView: View {
    @Query private var history: [Listen]
    @State private var period = "Week"
    @State private var card: UIImage?
    private var entries: [Listen] {
        let component: Calendar.Component = period == "Week" ? .weekOfYear : period == "Month" ? .month : .year
        guard period != "All time", let interval = Calendar.current.dateInterval(of: component, for: Date()) else { return history }
        return history.filter { interval.contains($0.date) }
    }
    struct Rank: Identifiable {
        var id: String { name }
        let name: String
        let count: Int
    }
    private func ranking(_ key: (Listen) -> String) -> [Rank] {
        Dictionary(grouping: entries.filter(\.counted), by: key).map { Rank(name: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }.prefix(10).map { $0 }
    }
    var body: some View {
        List {
            Picker("Period", selection: $period) {
                ForEach(["Week", "Month", "Year", "All time"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)
            Section("Listening time") {
                Text("\(Int(entries.reduce(0) { $0 + $1.seconds } / 60)) minutes").font(.title2.bold())
                if !entries.isEmpty {
                    Chart(0..<24, id: \.self) { hour in
                        BarMark(x: .value("Hour", hour), y: .value("Minutes", entries.filter {
                            Calendar.current.component(.hour, from: $0.date) == hour
                        }.reduce(0) { $0 + $1.seconds } / 60))
                    }.frame(height: 150)
                }
            }
            Section("Listening profile") {
                let days = Set(entries.map { Calendar.current.startOfDay(for: $0.date) }).count
                Text(days == 0 ? "No listening activity yet" : days >= 5 ? "Daily listener" : "Occasional listener")
                    .font(.headline)
                Text("Listened on \(days) days in this period.").foregroundStyle(.secondary)
            }
            ForEach(["Songs", "Artists", "Albums"], id: \.self) { kind in
                Section("Top \(kind.lowercased())") {
                    ForEach(ranking { kind == "Songs" ? $0.title : kind == "Artists" ? $0.artist : $0.album }) { item in
                        HStack { Text(item.name); Spacer(); Text("\(item.count)").foregroundStyle(.secondary) }
                    }
                }
            }
            Button("Create Replay card") {
                let minutes = Int(entries.reduce(0) { $0 + $1.seconds } / 60)
                let renderer = ImageRenderer(content: ReplayCard(period: period, minutes: minutes,
                                                                  plays: entries.filter(\.counted).count))
                renderer.scale = 3
                card = renderer.uiImage
            }
            if let card { ShareLink(item: Image(uiImage: card), preview: SharePreview("Replay", image: Image(uiImage: card))) }
        }.navigationTitle("Replay")
            .onChange(of: period) { _, _ in card = nil }
    }
}

struct ReplayCard: View {
    let period: String
    let minutes: Int
    let plays: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "waveform").font(.largeTitle)
            Text("\(period) Replay").font(.largeTitle.bold())
            Text("\(minutes) minutes").font(.title.bold())
            Text("\(plays) counted plays").font(.headline)
            Text("Auralis").font(.caption)
        }
        .padding(30).frame(width: 340, height: 400, alignment: .leading)
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [.indigo, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}
