import Foundation
import SwiftData

@Model final class Song {
    @Attribute(.unique) var id: UUID
    var title: String
    var artist: String
    var album: String
    var genre: String
    var filename: String
    var storedName: String
    var folder: String
    var digest: String
    var duration: Double
    var bytes: Int64
    var artwork: Data?
    var favourite = false
    var lyrics: String = ""
    var lyricOffset: Double = 0

    init(title: String, artist: String, album: String, genre: String, filename: String, storedName: String,
         folder: String, digest: String, duration: Double, bytes: Int64, artwork: Data?) {
        id = UUID()
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.filename = filename
        self.storedName = storedName
        self.folder = folder
        self.digest = digest
        self.duration = duration
        self.bytes = bytes
        self.artwork = artwork
    }
    var url: URL { LibraryFiles.directory.appendingPathComponent(storedName) }
}

@Model final class Playlist {
    @Attribute(.unique) var id = UUID()
    var name: String
    var songIDs: [UUID] = []
    init(name: String) { self.name = name }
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

struct QueueOrder {
    var ids: [UUID] = []
    var index = 0
    mutating func replace(_ values: [UUID], startingAt id: UUID) {
        ids = values
        index = values.firstIndex(of: id) ?? 0
    }
    mutating func next(repeatAll: Bool) -> UUID? {
        guard !ids.isEmpty else { return nil }
        if index + 1 < ids.count { index += 1; return ids[index] }
        if repeatAll { index = 0; return ids[0] }
        return nil
    }
    mutating func previous() -> UUID? {
        guard index > 0, index < ids.count else { return nil }
        index -= 1
        return ids[index]
    }
}

enum RepeatMode: String, CaseIterable { case off, all, one }

struct ListenPolicy {
    static func threshold(duration: Double) -> Double {
        duration > 0 && duration < 60 ? duration / 2 : 30
    }
    static func increment(elapsed: Double) -> Double {
        // Discard suspended or stalled timer intervals.
        elapsed > 0 && elapsed < 2 ? elapsed : 0
    }
}
