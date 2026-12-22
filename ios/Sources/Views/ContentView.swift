import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var player: Player
    @Environment(\.modelContext) private var context
    @State private var importing = false
    @State private var expanded = false
    @State private var message: String?
    @AppStorage("tabs") private var tabs = "Listen,Library,Search,Sound,Settings"
    private var visibleTabs: [String] {
        let names = tabs.split(separator: ",").map(String.init).filter { TabNames.icons[$0] != nil }
        return names.contains("Settings") ? names : names + ["Settings"]
    }
    var body: some View {
        TabView {
            ForEach(visibleTabs, id: \.self) { name in
                NavigationStack {
                    switch name {
                    case "Listen": ListenView(importing: $importing)
                    case "Library": LibraryView(importing: $importing)
                    case "Search": SearchView()
                    case "Sound": SoundView()
                    default: SettingsView()
                    }
                }.tabItem { Label(name, systemImage: TabNames.icons[name] ?? "circle") }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let song = player.current {
                HStack {
                    Button { expanded = true } label: {
                        HStack {
                            Artwork(data: song.artwork).frame(width: 42, height: 42)
                            VStack(alignment: .leading) {
                                Text(song.title).font(.subheadline.bold()).lineLimit(1)
                                Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button { player.toggle() } label: { Image(systemName: player.playing ? "pause.fill" : "play.fill") }
                        .accessibilityLabel(player.playing ? "Pause" : "Play")
                    Button { player.next() } label: { Image(systemName: "forward.end.fill") }.accessibilityLabel("Next")
                }
                .padding(12).background(.regularMaterial)
            }
        }
        .sheet(isPresented: $expanded) { NowPlayingView() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            Task { @MainActor in
                do {
                    let urls = try result.get()
                    var imported = 0
                    var failures: [String] = []
                    for url in urls {
                        do { if try await LibraryFiles.importFile(url, into: context) { imported += 1 } }
                        catch { failures.append(url.lastPathComponent) }
                    }
                    message = "Imported \(imported) of \(urls.count). Duplicate files were skipped." +
                        (failures.isEmpty ? "" : " Failed: " + failures.joined(separator: ", "))
                } catch { message = error.localizedDescription }
            }
        }
        .alert("Library", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
        .alert("Playback", isPresented: Binding(get: { player.error != nil }, set: { if !$0 { player.error = nil } })) {
            Button("OK", role: .cancel) { player.error = nil }
        } message: { Text(player.error ?? "") }
    }
}

enum TabNames {
    static let icons = ["Listen": "waveform", "Library": "square.stack", "Search": "magnifyingglass",
                        "Sound": "slider.horizontal.3", "Settings": "gearshape"]
    static let all = ["Listen", "Library", "Search", "Sound", "Settings"]
}

struct Artwork: View {
    let data: Data?
    var body: some View {
        GeometryReader { geo in
            Group {
                if let data, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(colors: [.indigo, .teal], startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: "music.note").font(.system(size: min(geo.size.width, geo.size.height) * 0.32))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height).clipped()
        }.clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct SongRow: View {
    @EnvironmentObject var player: Player
    let song: Song
    let songs: [Song]
    var body: some View {
        Button { player.start(song, from: songs) } label: {
            HStack {
                Artwork(data: song.artwork).frame(width: 48, height: 48)
                VStack(alignment: .leading) {
                    Text(song.title).font(.body.weight(.medium)).foregroundStyle(player.current?.id == song.id ? Color.accentColor : .primary)
                    Text(song.artist).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if song.favourite { Image(systemName: "heart.fill").foregroundStyle(.secondary) }
            }
        }.buttonStyle(.plain)
        .contextMenu {
            Button("Play next") { player.enqueue(song, next: true) }
            Button("Add to queue") { player.enqueue(song, next: false) }
            Button(song.favourite ? "Remove favourite" : "Favourite") { song.favourite.toggle() }
        }
    }
}

struct ListenView: View {
    @Query(sort: \Listen.date, order: .reverse) private var history: [Listen]
    @Query private var songs: [Song]
    @Binding var importing: Bool
    private var recent: [Song] {
        var seen = Set<UUID>()
        return history.compactMap { entry in
            guard seen.insert(entry.songID).inserted else { return nil }
            return songs.first { $0.id == entry.songID }
        }
    }
    var body: some View {
        List {
            if songs.isEmpty {
                ContentUnavailableView("Your music starts here", systemImage: "music.note.house",
                                       description: Text("Import audio from Files to build your library."))
                Button("Import music") { importing = true }
            } else {
                Section("Recently played") {
                    if recent.isEmpty { Text("Play a track to see it here.").foregroundStyle(.secondary) }
                    ForEach(recent) { SongRow(song: $0, songs: recent) }
                }
                Section("Your music") {
                    ForEach(songs.prefix(10)) { SongRow(song: $0, songs: songs) }
                }
            }
        }
        .navigationTitle("Listen now")
        .toolbar { Button { importing = true } label: { Image(systemName: "square.and.arrow.down") }.accessibilityLabel("Import music") }
    }
}

struct LibraryView: View {
    @EnvironmentObject var player: Player
    @Environment(\.modelContext) private var context
    @Query private var songs: [Song]
    @Query(sort: \Playlist.name) private var playlists: [Playlist]
    @Binding var importing: Bool
    @State private var sort = "Title"
    @State private var ascending = true
    @State private var collection = "Songs"
    @State private var selected = Set<UUID>()
    @State private var selecting = false
    @State private var playlistName = ""
    @State private var creating = false
    @State private var choosingList = false
    private var ordered: [Song] {
        let filtered = songs.filter { collection != "Favourites" || $0.favourite }
        let order: ReChordLocalSort
        switch (sort, ascending) {
        case ("Artist", true): order = .artistAscending
        case ("Artist", false): order = .artistDescending
        case ("Album", true): order = .albumAscending
        case ("Album", false): order = .albumDescending
        case ("Year", true): order = .yearAscending
        case ("Year", false): order = .yearDescending
        case ("Track", true): order = .trackNumberAscending
        case ("Track", false): order = .trackNumberDescending
        case ("Duration", true): order = .durationAscending
        case ("Duration", false): order = .durationDescending
        case ("File Size", true): order = .fileSizeAscending
        case ("File Size", false): order = .fileSizeDescending
        default: order = ascending ? .titleAscending : .titleDescending
        }
        return ReChordLocalSorting.sorted(filtered, by: order)
    }
    var body: some View {
        List {
            Section {
                Picker("Collection", selection: $collection) {
                    Text("Songs").tag("Songs"); Text("Favourites").tag("Favourites")
                }.pickerStyle(.segmented)
            }
            if collection == "Songs" {
                Section("Browse") {
                    ForEach(["Albums", "Artists", "Album Artists", "Genres", "Folders"], id: \.self) { kind in
                        NavigationLink(kind) { GroupBrowser(kind: kind, songs: songs) }
                    }
                    NavigationLink("Playlists") { PlaylistsView() }
                    NavigationLink("Recently played") { HistoryView() }
                    NavigationLink("Most played") { MostPlayedView() }
                    NavigationLink("Imported files") { List(songs) { SongRow(song: $0, songs: songs) }.navigationTitle("Imported files") }
                }
            }
            Section(collection) {
                if ordered.isEmpty { Text("No tracks in this collection.").foregroundStyle(.secondary) }
                ForEach(ordered) { song in
                    HStack {
                        if selecting {
                            Button { if selected.contains(song.id) { selected.remove(song.id) } else { selected.insert(song.id) } } label: {
                                Image(systemName: selected.contains(song.id) ? "checkmark.circle.fill" : "circle")
                            }.buttonStyle(.borderless)
                        }
                        SongRow(song: song, songs: ordered)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { remove(song) }
                    }
                }
            }
            Section {
                Menu("Sort by \(sort)") {
                    ForEach(["Title", "Artist", "Album", "Year", "Track", "Duration", "File Size"], id: \.self) { value in Button(value) { sort = value } }
                    Button(ascending ? "Descending" : "Ascending") { ascending.toggle() }
                }
                if selecting {
                    Button("Favourite selected") {
                        for song in ordered where selected.contains(song.id) { song.favourite = true }
                        selected.removeAll()
                    }
                    Button("Add selected to playlist") { choosingList = true }.disabled(selected.isEmpty)
                }
            }
        }
        .navigationTitle("Library")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(selecting ? "Done" : "Select") { selecting.toggle(); selected.removeAll() }
                Button { importing = true } label: { Image(systemName: "plus") }.accessibilityLabel("Import")
            }
        }
        .confirmationDialog("Add to playlist", isPresented: $choosingList) {
            ForEach(playlists) { list in
                Button(list.name) {
                    for song in ordered where selected.contains(song.id) && !list.songIDs.contains(song.id) { list.songIDs.append(song.id) }
                    selected.removeAll()
                }
            }
        }
    }
    private func remove(_ song: Song) {
        player.willDelete(song)
        do { try LibraryFiles.delete(song, context: context) } catch { player.error = error.localizedDescription }
    }
}

struct AlbumGroup: Identifiable {
    let name: String
    let artist: String
    let songs: [Song]
    var id: String { artist + "::" + name }
    var artwork: Data? { songs.first(where: { $0.artwork != nil })?.artwork }
    var year: Int { songs.map(\.releaseYear).filter { $0 > 0 }.min() ?? 0 }
}

struct GroupBrowser: View {
    let kind: String
    let songs: [Song]

    private var albumGroups: [AlbumGroup] {
        let identities = songs.map { song in
            ReChordReleaseIdentityInput(
                songID: song.id,
                albumTitle: song.album,
                albumRoot: song.sourcePath.isEmpty
                    ? song.folder
                    : URL(fileURLWithPath: song.sourcePath).deletingLastPathComponent().standardizedFileURL.path,
                albumArtist: song.albumArtist.isEmpty ? nil : song.albumArtist
            )
        }
        let releaseKeys = ReChordLocalReleaseIdentity.releaseKeys(for: identities)
        let libraryProtected = Set(songs.compactMap { song -> String? in
            let value = song.albumArtist.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty,
                  value != ReChordLocalAlbumCredit.variousArtists,
                  value.contains(",") || value.contains("/"),
                  !value.contains(";"),
                  !value.localizedCaseInsensitiveContains("feat."),
                  !value.localizedCaseInsensitiveContains("ft."),
                  !value.localizedCaseInsensitiveContains("featuring") else { return nil }
            return value
        })
        let grouped = Dictionary(grouping: songs.filter {
            !$0.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) { releaseKeys[$0.id] ?? "untagged" }

        return grouped.compactMap { key, group in
            guard key != "untagged", let first = group.first else { return nil }
            let credit = ReChordLocalAlbumCredit.resolve(
                group.map {
                    ReChordLocalTrackCredit(
                        artist: $0.artist,
                        albumArtist: $0.albumArtist.isEmpty ? nil : $0.albumArtist
                    )
                },
                libraryProtected: libraryProtected
            )
            return AlbumGroup(
                name: first.album.trimmingCharacters(in: .whitespacesAndNewlines),
                artist: credit,
                songs: ReChordLocalGroupSongOrdering.sortedForAlbum(group)
            )
        }.sorted {
            let albumOrder = $0.name.localizedStandardCompare($1.name)
            return albumOrder == .orderedSame
                ? $0.artist.localizedStandardCompare($1.artist) == .orderedAscending
                : albumOrder == .orderedAscending
        }
    }

    private var artistGroups: [AlbumGroup] {
        let protectedNames = Set(songs.compactMap { song -> String? in
            let value = song.albumArtist.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty,
                  value != ReChordLocalAlbumCredit.variousArtists,
                  value.contains(",") || value.contains("/"),
                  !value.contains(";"),
                  !value.localizedCaseInsensitiveContains("feat."),
                  !value.localizedCaseInsensitiveContains("ft."),
                  !value.localizedCaseInsensitiveContains("featuring") else { return nil }
            return value
        })
        var displayByKey: [String: String] = [:]
        var buckets: [String: [Song]] = [:]
        for song in songs {
            for name in ReChordLocalArtistSplitter.split(song.artist, libraryProtected: protectedNames) {
                let key = name.lowercased()
                if displayByKey[key] == nil { displayByKey[key] = name }
                buckets[key, default: []].append(song)
            }
        }
        return buckets.map { key, tracks in
            AlbumGroup(name: displayByKey[key] ?? key, artist: "",
                       songs: tracks.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending })
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// ReChord's Album Artists tab: explicit album-artist tags win; tracks without
    /// that tag inherit the resolved credit of their release, with standalone tracks
    /// falling back to their track artist.
    private var albumArtistGroups: [AlbumGroup] {
        let identities = songs.map { song in
            ReChordReleaseIdentityInput(
                songID: song.id,
                albumTitle: song.album,
                albumRoot: song.sourcePath.isEmpty
                    ? song.folder
                    : URL(fileURLWithPath: song.sourcePath).deletingLastPathComponent().standardizedFileURL.path,
                albumArtist: song.albumArtist.isEmpty ? nil : song.albumArtist
            )
        }
        let releaseKeys = ReChordLocalReleaseIdentity.releaseKeys(for: identities)
        let protectedNames = Set(songs.compactMap { song -> String? in
            let value = song.albumArtist.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty,
                  value != ReChordLocalAlbumCredit.variousArtists,
                  value.contains(",") || value.contains("/"),
                  !value.contains(";"),
                  !value.localizedCaseInsensitiveContains("feat."),
                  !value.localizedCaseInsensitiveContains("ft."),
                  !value.localizedCaseInsensitiveContains("featuring") else { return nil }
            return value
        })

        var effectiveCreditBySong: [UUID: String] = [:]
        let releases = Dictionary(grouping: songs.filter { !(releaseKeys[$0.id] ?? "untagged").isEmpty }) {
            releaseKeys[$0.id] ?? "untagged"
        }
        for (key, tracks) in releases where key != "untagged" {
            let resolved = ReChordLocalAlbumCredit.resolve(
                tracks.map {
                    ReChordLocalTrackCredit(
                        artist: $0.artist,
                        albumArtist: $0.albumArtist.isEmpty ? nil : $0.albumArtist
                    )
                },
                libraryProtected: protectedNames
            )
            for track in tracks {
                effectiveCreditBySong[track.id] = ReChordLocalAlbumCredit.normalize(track.albumArtist) ?? resolved
            }
        }

        var displayByKey: [String: String] = [:]
        var buckets: [String: [Song]] = [:]
        for song in songs {
            let credit = ReChordLocalAlbumCredit.normalize(song.albumArtist)
                ?? effectiveCreditBySong[song.id]
                ?? song.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !credit.isEmpty else { continue }
            let display = credit == ReChordLocalAlbumCredit.variousArtists
                ? ReChordLocalAlbumCredit.variousArtists
                : credit
            let key = display.lowercased()
            if displayByKey[key] == nil { displayByKey[key] = display }
            buckets[key, default: []].append(song)
        }

        return buckets.map { key, tracks in
            AlbumGroup(
                name: displayByKey[key] ?? key,
                artist: "",
                songs: tracks.sorted {
                    $0.title.localizedStandardCompare($1.title) == .orderedAscending
                }
            )
        }.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private var folderGroups: [AlbumGroup] {
        var buckets: [String: [Song]] = [:]
        for song in songs where !song.sourcePath.isEmpty {
            let directory = URL(fileURLWithPath: song.sourcePath)
                .deletingLastPathComponent().standardizedFileURL.path
            buckets[directory, default: []].append(song)
        }
        return buckets.map { path, tracks in
            let directory = URL(fileURLWithPath: path)
            let title = directory.lastPathComponent.isEmpty ? path : directory.lastPathComponent
            let parent = directory.deletingLastPathComponent().path
            return AlbumGroup(name: title, artist: parent,
                              songs: tracks.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending })
        }.sorted {
            let titleOrder = $0.name.localizedStandardCompare($1.name)
            return titleOrder == .orderedSame
                ? $0.artist.localizedStandardCompare($1.artist) == .orderedAscending
                : titleOrder == .orderedAscending
        }
    }

    private func orderedTracks(_ tracks: [Song]) -> [Song] {
        tracks.sorted {
            let leftDisc = $0.discNumber > 0 ? $0.discNumber : 1
            let rightDisc = $1.discNumber > 0 ? $1.discNumber : 1
            if leftDisc != rightDisc { return leftDisc < rightDisc }
            let leftTrack = $0.trackNumber > 0 ? $0.trackNumber : Int.max
            let rightTrack = $1.trackNumber > 0 ? $1.trackNumber : Int.max
            if leftTrack != rightTrack { return leftTrack < rightTrack }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }

    private func key(_ song: Song) -> String {
        switch kind {
        case "Artists": return song.effectiveAlbumArtist
        case "Genres": return song.genre
        default: return song.folder
        }
    }

    var body: some View {
        Group {
            if kind == "Albums" {
                List(albumGroups) { album in
                    NavigationLink {
                        AlbumDetailView(album: album)
                    } label: {
                        HStack(spacing: 12) {
                            Artwork(data: album.artwork).frame(width: 58, height: 58)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(album.name).font(.body.weight(.medium)).lineLimit(1)
                                Text(album.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                Text(album.year > 0 ? "\(album.year) · \(album.songs.count) songs" : "\(album.songs.count) songs")
                                    .font(.caption2).foregroundStyle(.tertiary)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            } else if kind == "Artists" {
                List(artistGroups) { artist in
                    NavigationLink {
                        List(artist.songs) { SongRow(song: $0, songs: artist.songs) }
                            .navigationTitle(artist.name)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(artist.name)
                            HStack(spacing: 4) {
                                Text(artist.songs.count, format: .number)
                                Text("tracks")
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } else if kind == "Album Artists" {
                List(albumArtistGroups) { artist in
                    NavigationLink {
                        List(artist.songs) { SongRow(song: $0, songs: artist.songs) }
                            .navigationTitle(artist.name)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(artist.name)
                            HStack(spacing: 4) {
                                Text(artist.songs.count, format: .number)
                                Text("tracks")
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } else if kind == "Folders" {
                List(folderGroups) { folder in
                    NavigationLink {
                        List(folder.songs) { SongRow(song: $0, songs: folder.songs) }
                            .navigationTitle(folder.name)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(folder.name)
                            Text(folder.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            } else {
                List(Array(Set(songs.map(key))).sorted(), id: \.self) { name in
                    NavigationLink(name) {
                        let group = songs.filter { key($0) == name }
                        List(group.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) {
                            SongRow(song: $0, songs: group)
                        }.navigationTitle(name)
                    }
                }
            }
        }
        .navigationTitle(kind)
    }
}

struct AlbumDetailView: View {
    @EnvironmentObject var player: Player
    let album: AlbumGroup

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Artwork(data: album.artwork)
                        .frame(width: 210, height: 210)
                    Text(album.name).font(.title2.bold()).multilineTextAlignment(.center)
                    Text(album.artist).foregroundStyle(.secondary)
                    if album.year > 0 { Text(String(album.year)).font(.caption).foregroundStyle(.tertiary) }
                    Button {
                        if let first = album.songs.first { player.start(first, from: album.songs) }
                    } label: {
                        Label("Play album", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }
            Section("Tracks") {
                ForEach(Array(album.songs.enumerated()), id: \.element.id) { index, song in
                    HStack(spacing: 12) {
                        Text(song.trackNumber > 0 ? String(song.trackNumber) : String(index + 1))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.tertiary)
                            .frame(width: 24, alignment: .trailing)
                        SongRow(song: song, songs: album.songs)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(album.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SearchView: View {
    @Query private var songs: [Song]
    @State private var query = ""
    private var results: [Song] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return songs.filter { $0.rechordMatchesSearch(query) }
    }
    var body: some View {
        List {
            if results.isEmpty { Text(query.isEmpty ? "Search songs, artists, albums or filenames." : "No matching tracks.").foregroundStyle(.secondary) }
            ForEach(results) { SongRow(song: $0, songs: results) }
        }.navigationTitle("Search").searchable(text: $query)
    }
}
