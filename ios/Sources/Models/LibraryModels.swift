import Foundation
import SwiftData

@Model final class Song {
    @Attribute(.unique) var id: UUID
    var title: String
    var artist: String
    /// Raw ALBUMARTIST tag; empty means no explicit tag was present.
    var albumArtist: String = ""
    var album: String
    var genre: String
    var releaseYear: Int = 0
    var trackNumber: Int = 0
    var discNumber: Int = 0
    var filename: String
    var storedName: String
    var folder: String
    /// Original picked-file path; playback uses the app-owned stored copy.
    var sourcePath: String = ""
    var digest: String
    var duration: Double
    var bytes: Int64
    var artwork: Data?
    var favourite = false
    var lyrics: String = ""
    var lyricOffset: Double = 0

    init(title: String, artist: String, album: String, genre: String, filename: String, storedName: String,
         folder: String, digest: String, duration: Double, bytes: Int64, artwork: Data?,
         albumArtist: String = "", releaseYear: Int = 0, trackNumber: Int = 0, discNumber: Int = 0, sourcePath: String = "") {
        id = UUID()
        self.title = title
        self.artist = artist
        self.albumArtist = albumArtist
        self.album = album
        self.genre = genre
        self.releaseYear = releaseYear
        self.trackNumber = trackNumber
        self.discNumber = discNumber
        self.filename = filename
        self.storedName = storedName
        self.folder = folder
        self.sourcePath = sourcePath
        self.digest = digest
        self.duration = duration
        self.bytes = bytes
        self.artwork = artwork
    }
    var effectiveAlbumArtist: String { albumArtist.isEmpty ? artist : albumArtist }
    var url: URL { LibraryFiles.directory.appendingPathComponent(storedName) }
}

@Model final class Playlist {
    @Attribute(.unique) var id = UUID()
    var name: String
    var songIDs: [UUID] = []
    init(name: String) { self.name = name }
    func removeSongs(_ ids: Set<UUID>) {
        songIDs.removeAll { ids.contains($0) }
    }
}

@Model final class Listen {
    @Attribute(.unique) var id = UUID()
    var songID: UUID
    var title: String
    var artist: String
    var album: String
    var date: Date
    var seconds: Double = 0
    var counted = false
    init(song: Song) {
        songID = song.id
        title = song.title
        artist = song.artist
        album = song.album
        date = Date()
    }
    init(songID: UUID, title: String, artist: String, album: String, date: Date, seconds: Double, counted: Bool) {
        self.songID = songID
        self.title = title
        self.artist = artist
        self.album = album
        self.date = date
        self.seconds = seconds
        self.counted = counted
    }
}

struct QueueEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let songID: UUID
    init(songID: UUID) { id = UUID(); self.songID = songID }
}

struct QueueOrder: Codable, Equatable {
    private(set) var entries: [QueueEntry] = []
    private(set) var index = 0
    var ids: [UUID] { entries.map(\.songID) }
    var current: QueueEntry? { entries.indices.contains(index) ? entries[index] : nil }
    var upcoming: [QueueEntry] { Array(entries.dropFirst(min(index + 1, entries.count))) }
    mutating func replace(_ values: [UUID], startingAt id: UUID) {
        entries = values.map { QueueEntry(songID: $0) }
        index = values.firstIndex(of: id) ?? 0
    }
    mutating func enqueue(_ id: UUID, next: Bool) {
        let insertion = next && current != nil ? index + 1 : entries.count
        entries.insert(QueueEntry(songID: id), at: insertion)
    }
    mutating func moveUpcoming(snapshot: [UUID], from offsets: IndexSet, to destination: Int) {
        let tail = upcoming
        guard snapshot == tail.map(\.id), destination >= 0, destination <= tail.count,
              offsets.allSatisfy({ tail.indices.contains($0) }) else { return }
        let moving = offsets.map { tail[$0] }
        var result = tail.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        let insertion = destination - offsets.filter { $0 < destination }.count
        result.insert(contentsOf: moving, at: insertion)
        entries = Array(entries.prefix(index + 1)) + result
    }
    mutating func removeUpcoming(_ entryIDs: Set<UUID>) {
        let prefix = Array(entries.prefix(index + 1))
        entries = prefix + upcoming.filter { !entryIDs.contains($0.id) }
    }
    mutating func clearUpcoming() { removeUpcoming(Set(upcoming.map(\.id))) }
    mutating func removeSong(_ songID: UUID) {
        guard let current, current.songID != songID else { return }
        entries.removeAll { $0.songID == songID }
        index = entries.firstIndex { $0.id == current.id } ?? 0
    }
    mutating func reorderUpcoming(_ transform: ([QueueEntry]) -> [QueueEntry]) {
        let tail = upcoming
        let result = transform(tail)
        guard Set(result.map(\.id)) == Set(tail.map(\.id)), result.count == tail.count else { return }
        entries = Array(entries.prefix(index + 1)) + result
    }
    mutating func validate(available: Set<UUID>, currentEntry: UUID) -> Bool {
        let seen = Set(entries.map(\.id))
        guard seen.count == entries.count else { return false }
        entries.removeAll { !available.contains($0.songID) }
        guard let restored = entries.firstIndex(where: { $0.id == currentEntry }) else { return false }
        index = restored
        return true
    }
    mutating func next(repeatAll: Bool) -> UUID? {
        guard !ids.isEmpty else { return nil }
        if index + 1 < entries.count { index += 1; return entries[index].songID }
        if repeatAll { index = 0; return entries[0].songID }
        return nil
    }
    mutating func previous() -> UUID? {
        guard index > 0, index < ids.count else { return nil }
        index -= 1
        return entries[index].songID
    }
}

enum RepeatMode: String, CaseIterable, Codable { case off, all, one }

struct PlaybackSnapshot: Codable {
    var queue: QueueOrder
    var currentEntry: UUID
    var position: Double
    var shuffle: Bool
    var repeatMode: RepeatMode
    var originalOrder: [UUID]
    func restored(available: Set<UUID>, duration: (UUID) -> Double?) -> PlaybackSnapshot? {
        var result = self
        guard result.queue.validate(available: available, currentEntry: currentEntry),
              let song = result.queue.current?.songID, let length = duration(song),
              length.isFinite, length > 0 else { return nil }
        result.position = position.isFinite ? min(max(0, position), length) : 0
        result.originalOrder = originalOrder.filter { available.contains($0) }
        return result
    }
}

struct ListenPolicy {
    static func threshold(duration: Double) -> Double {
        duration > 0 && duration < 60 ? duration / 2 : 30
    }
    static func increment(elapsed: Double) -> Double {
        // Discard suspended or stalled timer intervals.
        elapsed > 0 && elapsed < 2 ? elapsed : 0
    }
}
