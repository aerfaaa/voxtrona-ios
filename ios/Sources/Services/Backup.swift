import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct Backup: Codable {
    struct ListRecord: Codable { var name: String; var digests: [String] }
    struct HistoryRecord: Codable {
        var digest: String?
        var songID: UUID
        var title: String
        var artist: String
        var album: String
        var date: Date
        var seconds: Double
        var counted: Bool
    }
    var version = 1
    var playlists: [ListRecord]
    var history: [HistoryRecord]
    var favourites: [String]
    var preferences: [String: String]
    var sound: SoundSettings

    @MainActor static func create(_ context: ModelContext, sound: SoundSettings) throws -> Backup {
        let songs = try context.fetch(FetchDescriptor<Song>())
        let lists = try context.fetch(FetchDescriptor<Playlist>())
        let history = try context.fetch(FetchDescriptor<Listen>())
        let prefs = ["appearance", "accent", "playerStyle", "tabs"].reduce(into: [String: String]()) {
            $0[$1] = UserDefaults.standard.string(forKey: $1)
        }
        return Backup(playlists: lists.map { list in
            ListRecord(name: list.name, digests: list.songIDs.compactMap { id in songs.first { $0.id == id }?.digest })
        }, history: history.map { h in
            HistoryRecord(digest: songs.first { $0.id == h.songID }?.digest, songID: h.songID,
                          title: h.title, artist: h.artist, album: h.album, date: h.date, seconds: h.seconds, counted: h.counted)
        }, favourites: songs.filter(\.favourite).map(\.digest), preferences: prefs, sound: sound)
    }
    @MainActor func restore(_ context: ModelContext, player: Player) throws {
        guard version == 1 else { throw CocoaError(.fileReadUnsupportedScheme) }
        let songs = try context.fetch(FetchDescriptor<Song>())
        for record in playlists {
            let list = Playlist(name: record.name)
            list.songIDs = record.digests.compactMap { digest in songs.first { $0.digest == digest }?.id }
            context.insert(list)
        }
        let existing = try context.fetch(FetchDescriptor<Listen>())
        for h in history where !existing.contains(where: { $0.date == h.date && $0.title == h.title }) {
            let id = songs.first { $0.digest == h.digest }?.id ?? h.songID
            context.insert(Listen(songID: id, title: h.title, artist: h.artist, album: h.album,
                                  date: h.date, seconds: max(0, h.seconds), counted: h.counted))
        }
        for song in songs where favourites.contains(song.digest) { song.favourite = true }
        try context.save()
        for key in ["appearance", "accent", "playerStyle", "tabs"] {
            if let value = preferences[key] { UserDefaults.standard.set(value, forKey: key) }
        }
        player.sound = sound
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
