import Foundation
import AVFoundation
import CryptoKit
import SwiftData
import ImageIO
import UniformTypeIdentifiers

enum LibraryFiles {
    static func compactArtwork(_ data: Data?, maxPixelSize: Int = 1200) -> Data? {
        guard let data, maxPixelSize > 0,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Music", isDirectory: true)
    }
    static func digest(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let data = try file.read(upToCount: 1_048_576), !data.isEmpty { hash.update(data: data) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
    @MainActor static func importFile(_ source: URL, into context: ModelContext) async throws -> Bool {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = UUID().uuidString + "." + source.pathExtension.lowercased()
        let dest = directory.appendingPathComponent(name)
        try FileManager.default.copyItem(at: source, to: dest)
        var keep = false
        defer { if !keep { try? FileManager.default.removeItem(at: dest) } }
        let hash = try digest(dest)
        let songs = try context.fetch(FetchDescriptor<Song>())
        if songs.contains(where: { $0.digest == hash }) { return false }
        let file = try AVAudioFile(forReading: dest)
        let rate = file.processingFormat.sampleRate
        guard rate > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let asset = AVURLAsset(url: dest)
        let common = (try? await asset.load(.commonMetadata)) ?? []
        let metadata = (try? await asset.load(.metadata)) ?? []
        let items = common + metadata
        func string(_ identifier: AVMetadataIdentifier) async -> String? {
            guard let item = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: identifier).first else { return nil }
            return try? await item.load(.stringValue)
        }
        let title = await string(.commonIdentifierTitle) ?? source.deletingPathExtension().lastPathComponent
        let artist = await string(.commonIdentifierArtist) ?? "Unknown artist"
        // Keep a missing ALBUMARTIST tag empty; ReChord infers credits across the release.
        let albumArtist = await string(.iTunesMetadataAlbumArtist) ?? ""
        let album = await string(.commonIdentifierAlbumName) ?? "Unknown album"
        let genre = await string(.id3MetadataContentType) ?? "Unknown genre"
        let commonReleaseDate = await string(.commonIdentifierCreationDate)
        let id3ReleaseYear = await string(.id3MetadataYear)
        let releaseDate = commonReleaseDate ?? id3ReleaseYear ?? ""
        let releaseYear = Int(releaseDate.prefix(4)) ?? 0
        func numericMetadata(_ identifier: AVMetadataIdentifier) async -> Int {
            guard let value = await string(identifier) else { return 0 }
            let first = value.split(separator: "/").first ?? Substring(value)
            return Int(first) ?? 0
        }
        let trackNumber = await numericMetadata(.iTunesMetadataTrackNumber)
        let discNumber = await numericMetadata(.iTunesMetadataDiscNumber)
        let artItem = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: .commonIdentifierArtwork).first
        let art = try? await artItem?.load(.dataValue)
        let attributes = try FileManager.default.attributesOfItem(atPath: dest.path)
        let song = Song(title: title, artist: artist, album: album, genre: genre, filename: source.lastPathComponent, storedName: name,
                        folder: source.deletingLastPathComponent().lastPathComponent, digest: hash,
                        duration: Double(file.length) / rate, bytes: (attributes[.size] as? NSNumber)?.int64Value ?? 0,
                        artwork: compactArtwork(art ?? nil), albumArtist: albumArtist, releaseYear: releaseYear, trackNumber: trackNumber, discNumber: discNumber, sourcePath: source.path)
        if let lyrics = await string(.id3MetadataUnsynchronizedLyric) {
            song.lyrics = lyrics
        } else if let lyrics = await string(.iTunesMetadataLyrics) {
            song.lyrics = lyrics
        }
        context.insert(song)
        do { try context.save(); keep = true } catch { context.delete(song); throw error }
        return true
    }
    @MainActor static func delete(_ song: Song, context: ModelContext) throws {
        let url = song.url
        let id = song.id
        for list in try context.fetch(FetchDescriptor<Playlist>()) { list.songIDs.removeAll { $0 == id } }
        context.delete(song)
        try context.save()
        try? FileManager.default.removeItem(at: url)
    }
}
