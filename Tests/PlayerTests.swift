import XCTest
import SwiftData
import AVFoundation
import UIKit
@testable import VoxtronaIOS

final class PlayerTests: XCTestCase {
    func testPlaylistRemovesMultipleDisplayedSongIDsWithoutIndexDrift() {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID(), missing = UUID()
        let list = Playlist(name: "List")
        list.songIDs = [a, missing, b, c, d, b]
        let displayed = [a, b, c, d, b]
        let offsets = IndexSet([1, 3])
        let ids = Set(offsets.map { displayed[$0] })
        list.removeSongs(ids)
        XCTAssertEqual(list.songIDs, [a, missing, c])
        list.removeSongs([UUID()])
        XCTAssertEqual(list.songIDs, [a, missing, c])
    }

    func testQueueMovesMultipleUpcomingEntriesIncludingDuplicateSongs() {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        var queue = QueueOrder()
        queue.replace([a, b, b, c, d], startingAt: b)
        let before = queue.entries
        queue.moveUpcoming(snapshot: queue.upcoming.map(\.id), from: IndexSet([0, 2]), to: 3)
        XCTAssertEqual(queue.entries.map(\.id), [before[0], before[1], before[3], before[2], before[4]].map(\.id))
        XCTAssertEqual(queue.current?.id, before[1].id)
    }

    func testQueueRejectsStaleAndInvalidMovesAndRemovesByEntryID() {
        let a = UUID(), b = UUID()
        var queue = QueueOrder()
        queue.replace([a, b, b, a], startingAt: a)
        let snapshot = queue.upcoming.map(\.id)
        let duplicate = queue.upcoming[1].id
        queue.removeUpcoming([duplicate, queue.current!.id])
        let expected = queue
        queue.moveUpcoming(snapshot: snapshot, from: IndexSet(integer: 0), to: 2)
        queue.moveUpcoming(snapshot: queue.upcoming.map(\.id), from: IndexSet(integer: 99), to: 0)
        queue.moveUpcoming(snapshot: queue.upcoming.map(\.id), from: IndexSet(integer: 0), to: -1)
        XCTAssertEqual(queue, expected)
        XCTAssertEqual(queue.ids, [a, b, a])
        queue.clearUpcoming()
        XCTAssertEqual(queue.ids, [a])
    }

    func testRemovingLibrarySongKeepsCurrentOccurrenceAfterEarlierEntriesDisappear() {
        let a = UUID(), b = UUID(), c = UUID()
        var queue = QueueOrder()
        queue.replace([a, b, c, b, a], startingAt: c)
        let current = queue.current
        queue.removeSong(b)
        XCTAssertEqual(queue.current, current)
        XCTAssertEqual(queue.index, 1)
        XCTAssertEqual(queue.ids, [a, c, a])
    }

    func testPlaybackSnapshotRoundTripPreservesOccurrenceAndModes() throws {
        let a = UUID(), b = UUID()
        var queue = QueueOrder()
        queue.replace([a, b, a], startingAt: a)
        _ = queue.next(repeatAll: false)
        _ = queue.next(repeatAll: false)
        let saved = PlaybackSnapshot(queue: queue, currentEntry: queue.current!.id, position: 42.5,
                                     shuffle: true, repeatMode: .one, originalOrder: [a, a, b])
        let decoded = try JSONDecoder().decode(PlaybackSnapshot.self, from: JSONEncoder().encode(saved))
        let restored = try XCTUnwrap(decoded.restored(available: [a, b]) { _ in 100 })
        XCTAssertEqual(restored.queue.current?.id, queue.current?.id)
        XCTAssertEqual(restored.queue.index, 2)
        XCTAssertEqual(restored.position, 42.5)
        XCTAssertTrue(restored.shuffle)
        XCTAssertEqual(restored.repeatMode, .one)
        XCTAssertEqual(restored.originalOrder, [a, a, b])
    }

    func testSnapshotDropsMissingTracksClampsPositionAndRejectsMissingCurrent() throws {
        let a = UUID(), b = UUID(), c = UUID()
        var queue = QueueOrder()
        queue.replace([a, b, c], startingAt: b)
        var saved = PlaybackSnapshot(queue: queue, currentEntry: queue.current!.id, position: 500,
                                     shuffle: false, repeatMode: .all, originalOrder: [a, b, c])
        let restored = try XCTUnwrap(saved.restored(available: [b, c]) { _ in 60 })
        XCTAssertEqual(restored.queue.ids, [b, c])
        XCTAssertEqual(restored.queue.index, 0)
        XCTAssertEqual(restored.position, 60)
        XCTAssertEqual(restored.originalOrder, [b, c])
        XCTAssertNil(saved.restored(available: [a, c]) { _ in 60 })
        saved.position = .nan
        XCTAssertEqual(saved.restored(available: [a, b, c]) { _ in 60 }?.position, 0)
    }

    func testFadePauseResumeAndRepeatedCalls() {
        var fade = FadeEnvelope(duration: 4, now: 10)
        XCTAssertEqual(fade.fraction(at: 11), 0.25, accuracy: 0.001)
        fade.pause(at: 12)
        fade.pause(at: 50)
        XCTAssertEqual(fade.fraction(at: 100), 0.5, accuracy: 0.001)
        fade.resume(at: 100)
        fade.resume(at: 101)
        XCTAssertEqual(fade.fraction(at: 101), 0.75, accuracy: 0.001)
        XCTAssertEqual(fade.fraction(at: 200), 1, accuracy: 0.001)
    }

    func testRapidChangesIgnoreStaleCompletionsAndKeepPreparedCompletion() {
        var ledger = ScheduleLedger()
        let old = ledger.register()
        ledger.invalidate()
        let current = ledger.register()
        let upcoming = ledger.register()
        ledger.complete(old)
        XCTAssertFalse(ledger.isComplete(old))
        XCTAssertFalse(ledger.isComplete(current))
        ledger.complete(current)
        ledger.complete(upcoming)
        ledger.retire(current)
        ledger.complete(current)
        XCTAssertFalse(ledger.isComplete(current))
        XCTAssertTrue(ledger.isComplete(upcoming))
    }

    func testFadeWindowRespectsBothTracksAndPlaybackSpeed() {
        XCTAssertNil(TransitionPolicy.fadeDuration(requested: 4, remaining: 3, currentDuration: 20, nextDuration: 4, speed: 1))
        XCTAssertEqual(TransitionPolicy.fadeDuration(requested: 4, remaining: 2, currentDuration: 20, nextDuration: 4, speed: 2), 1)
        XCTAssertNil(TransitionPolicy.fadeDuration(requested: 4, remaining: 0, currentDuration: 20, nextDuration: 4, speed: 1))
        XCTAssertNil(TransitionPolicy.fadeDuration(requested: 0, remaining: 1, currentDuration: 20, nextDuration: 4, speed: 1))
    }

    func testIncompatibleAudioFormatsDoNotCrossfade() throws {
        let mono = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let stereo = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        let otherRate = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        XCTAssertTrue(TransitionPolicy.compatible(stereo, stereo))
        XCTAssertFalse(TransitionPolicy.compatible(mono, stereo))
        XCTAssertFalse(TransitionPolicy.compatible(stereo, otherRate))
    }

    func testEndOfTrackPrioritizesPreparedAudioAndHandlesRepeatAndStop() {
        XCTAssertEqual(TransitionPolicy.endAction(ended: false, prepared: true, repeatOne: false, hasNext: true), .wait)
        XCTAssertEqual(TransitionPolicy.endAction(ended: true, prepared: true, repeatOne: true, hasNext: true), .commitPrepared)
        XCTAssertEqual(TransitionPolicy.endAction(ended: true, prepared: false, repeatOne: true, hasNext: false), .repeatCurrent)
        XCTAssertEqual(TransitionPolicy.endAction(ended: true, prepared: false, repeatOne: false, hasNext: true), .advance)
        XCTAssertEqual(TransitionPolicy.endAction(ended: true, prepared: false, repeatOne: false, hasNext: false), .stop)
    }

    func testSnapshotRejectsDuplicateQueueEntryIdentity() throws {
        let song = UUID()
        var queue = QueueOrder()
        queue.replace([song, song], startingAt: song)
        let saved = PlaybackSnapshot(queue: queue, currentEntry: queue.current!.id, position: -5,
                                     shuffle: false, repeatMode: .off, originalOrder: [song, song])
        let restored = try XCTUnwrap(saved.restored(available: [song]) { _ in 30 })
        XCTAssertNotEqual(restored.queue.entries[0].id, restored.queue.entries[1].id)
        XCTAssertEqual(restored.position, 0)
        let data = try JSONEncoder().encode(saved)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var encodedQueue = try XCTUnwrap(object["queue"] as? [String: Any])
        var entries = try XCTUnwrap(encodedQueue["entries"] as? [[String: Any]])
        entries[1]["id"] = entries[0]["id"]
        encodedQueue["entries"] = entries
        object["queue"] = encodedQueue
        let corrupt = try JSONDecoder().decode(PlaybackSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(corrupt.restored(available: [song]) { _ in 30 })
    }


    func testReChordLocalGroupPageIDsRoundTripNamesWithColons() {
        let album = ReChordLocalGroupIdentity.albumPageID(folderID: "local:all", name: "Live: 1998")
        XCTAssertEqual(album, "local:group:album:all:Live: 1998")
        XCTAssertEqual(ReChordLocalGroupIdentity.folderOf(album), "local:all")
        XCTAssertEqual(ReChordLocalGroupIdentity.typeOf(album), .album)
        XCTAssertTrue(ReChordLocalGroupIdentity.isAlbum(album))

        let directory = ReChordLocalGroupIdentity.directoryPageID(folderID: "local:downloads", path: "/Music/Live: Sets")
        XCTAssertEqual(ReChordLocalGroupIdentity.folderOf(directory), "local:downloads")
        XCTAssertTrue(ReChordLocalGroupIdentity.isDirectory(directory))
    }

    func testReChordLocalGroupPageKindsMatchSourceBrowseTypes() {
        let artist = ReChordLocalGroupIdentity.artistPageID(folderID: "local:all", name: "Artist")
        let albumArtist = ReChordLocalGroupIdentity.albumArtistPageID(folderID: "local:all", name: "Various Artists")
        let genre = ReChordLocalGroupIdentity.genrePageID(folderID: "local:all", name: "Rock")
        let year = ReChordLocalGroupIdentity.yearPageID(folderID: "local:all", year: "2024")

        XCTAssertEqual(ReChordLocalGroupIdentity.typeOf(artist), .other)
        XCTAssertTrue(ReChordLocalGroupIdentity.isArtist(artist))
        XCTAssertTrue(ReChordLocalGroupIdentity.isAlbumArtist(albumArtist))
        XCTAssertEqual(ReChordLocalGroupIdentity.typeOf(genre), .playlist)
        XCTAssertTrue(ReChordLocalGroupIdentity.isGenre(genre))
        XCTAssertTrue(ReChordLocalGroupIdentity.isYear(year))
        XCTAssertNil(ReChordLocalGroupIdentity.typeOf("local:group:unknown:all:name"))
        XCTAssertNil(ReChordLocalGroupIdentity.folderOf("local:group:album::name"))
    }

    func testReChordArtistSplitterPreservesAtomicArtistNames() {
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Tyler, The Creator"), ["Tyler, The Creator"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Earth, Wind & Fire"), ["Earth, Wind & Fire"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("AC/DC"), ["AC/DC"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("K/DA"), ["K/DA"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Yoko Shimomura, ACE"), ["Yoko Shimomura, ACE"])
    }

    func testReChordArtistSplitterHandlesCollaborationDelimitersAndOrder() {
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Artist A feat. Artist B"), ["Artist A", "Artist B"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Artist A; Artist B"), ["Artist A", "Artist B"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Artist A / Artist B"), ["Artist A", "Artist B"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Artist A // Artist B"), ["Artist A", "Artist B"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Artist A, Artist B, Artist A"), ["Artist A", "Artist B"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("Artist A, Jr."), ["Artist A, Jr."])
    }

    func testReChordArtistSplitterLearnsOnlyExplicitAlbumArtistTags() {
        let untagged = makeReChordTestSong("One", artist: "Tyler, The Creator")
        let tagged = makeReChordTestSong("Two", artist: "Example", albumArtist: "Earth, Wind & Fire")
        let protected = ReChordLocalArtistSplitter.protectedNamesFromLibrary([untagged, tagged])
        XCTAssertFalse(protected.contains("Tyler, The Creator"))
        XCTAssertTrue(protected.contains("Earth, Wind & Fire"))
    }

    func testReChordArtistSplitterUsesLibraryProtectedAlbumArtists() {
        XCTAssertEqual(
            ReChordLocalArtistSplitter.split("Example, Ensemble feat. Guest", libraryProtected: ["Example, Ensemble"]),
            ["Example, Ensemble", "Guest"]
        )
    }

    func testReChordArtistSplitterTrimsUnbalancedBracketsAndEmptyInput() {
        XCTAssertEqual(ReChordLocalArtistSplitter.split("(Artist A feat. Artist B"), ["Artist A", "Artist B"])
        XCTAssertEqual(ReChordLocalArtistSplitter.split(nil), [])
        XCTAssertEqual(ReChordLocalArtistSplitter.split("   "), [])
    }

    func testReChordDurationParserHandlesClockAndHumanFormats() {
        XCTAssertEqual(ReChordLocalSorting.parseDurationSeconds("03:45"), 225)
        XCTAssertEqual(ReChordLocalSorting.parseDurationSeconds("1:02:03"), 3723)
        XCTAssertEqual(ReChordLocalSorting.parseDurationSeconds("2 hr 43 min"), 9780)
        XCTAssertEqual(ReChordLocalSorting.parseDurationSeconds("45 min"), 2700)
        XCTAssertEqual(ReChordLocalSorting.parseDurationSeconds("1h 12m"), 4320)
        XCTAssertEqual(ReChordLocalSorting.parseDurationSeconds("90 seconds"), 90)
        XCTAssertNil(ReChordLocalSorting.parseDurationSeconds("unknown"))
        XCTAssertNil(ReChordLocalSorting.parseDurationSeconds(nil))
    }

    func testQueueRepeatAndPrevious() {
        let a = UUID(), b = UUID()
        var queue = QueueOrder()
        queue.replace([a, b], startingAt: a)
        XCTAssertEqual(queue.next(repeatAll: false), b)
        XCTAssertNil(queue.next(repeatAll: false))
        XCTAssertEqual(queue.next(repeatAll: true), a)
        XCTAssertNil(queue.previous())
    }
    func testListenThresholdAndStalls() {
        XCTAssertEqual(ListenPolicy.threshold(duration: 40), 20)
        XCTAssertEqual(ListenPolicy.threshold(duration: 60), 30)
        XCTAssertEqual(ListenPolicy.increment(elapsed: 0.25), 0.25)
        XCTAssertEqual(ListenPolicy.increment(elapsed: 20), 0)
    }
    func testLRCOrdering() {
        let lines = LRC.parse("[00:12.50]Later\n[00:01.20]First")
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].time, 1.2, accuracy: 0.001)
        XCTAssertEqual(lines[0].text, "First")
    }
    func testReChordInspiredEQPresetsHaveValidTenBandCurves() {
        XCTAssertEqual(SoundSettings.frequencies.count, 10)
        XCTAssertEqual(SoundSettings.presets["Flat"], Array(repeating: Float(0), count: 10))
        XCTAssertTrue(SoundSettings.presets.keys.contains("Acoustic"))
        XCTAssertTrue(SoundSettings.presets.keys.contains("Electronic"))
        XCTAssertTrue(SoundSettings.presets.keys.contains("Late Night"))

        for (name, curve) in SoundSettings.presets {
            XCTAssertEqual(curve.count, SoundSettings.frequencies.count, "\\(name) must define one gain per EQ band")
            XCTAssertTrue(curve.allSatisfy { $0.isFinite }, "\\(name) contains a non-finite gain")
            XCTAssertTrue(curve.allSatisfy { (-12...12).contains($0) }, "\\(name) exceeds the supported EQ range")
        }
    }

    func testImportedArtworkIsDownsampledAndCompressed() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1800, height: 1200))
        let original = renderer.image { context in
            UIColor.systemIndigo.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1800, height: 1200))
        }
        let sourceData = try XCTUnwrap(original.jpegData(compressionQuality: 1))
        let compactData = try XCTUnwrap(LibraryFiles.compactArtwork(sourceData))
        let compactImage = try XCTUnwrap(UIImage(data: compactData))

        XCTAssertLessThanOrEqual(compactImage.size.width, 1200)
        XCTAssertLessThanOrEqual(compactImage.size.height, 1200)
        XCTAssertLessThan(compactData.count, sourceData.count)
        XCTAssertNil(LibraryFiles.compactArtwork(Data([0x00, 0x01, 0x02])))
    }

    func testHeadroom() {
        XCTAssertLessThanOrEqual(SoundSettings.safeGain(preamp: 0, gains: [6], bass: 3, treble: 2), -11)
    }
    @MainActor func testPlaylistPersistence() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Song.self, Playlist.self, Listen.self, configurations: config)
        let context = container.mainContext
        let id = UUID()
        let list = Playlist(name: "Evening")
        list.songIDs = [id]
        context.insert(list)
        try context.save()
        let fetched = try context.fetch(FetchDescriptor<Playlist>())
        XCTAssertEqual(fetched.first?.name, "Evening")
        XCTAssertEqual(fetched.first?.songIDs, [id])
    }


    func testReChordEqualizerLayoutAndPresetParity() {
        XCTAssertEqual(ReChordEQLayout.manualBandsHz, [31, 55, 100, 175, 315, 560, 1_000, 1_800, 3_200, 5_600, 10_000, 16_000])
        XCTAssertEqual(ReChordEQLayout.slots.count, 15)
        XCTAssertEqual(ReChordEqualizerPreset.bassBoost.bandsDB,
                       [6, 5.5, 4, 2.5, 1, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(ReChordEqualizerPreset.matching(ReChordEqualizerPreset.rock.bandsDB), .rock)
        XCTAssertEqual(ReChordEqualizerPreset.matching(Array(repeating: 0.25, count: 12)), .custom)
    }

    func testReChordEqualizerMigrationSanitizesAndPreservesTwelveBandValues() {
        XCTAssertEqual(ReChordEqualizer.migrateBands([]), Array(repeating: 0, count: 12))
        let manual: [Float] = [20, -20, .nan, 1, 2, 3, 4, 5, 6, 7, 8, 9]
        let migrated = ReChordEqualizer.migrateBands(manual)
        XCTAssertEqual(migrated.count, 12)
        XCTAssertEqual(migrated[0], 12)
        XCTAssertEqual(migrated[1], -12)
        XCTAssertEqual(migrated[2], 0)
        XCTAssertEqual(migrated[11], 9)
        XCTAssertEqual(ReChordEqualizer.migrateBands([1, 2, 3]).count, 12)
    }

    func testReChordManualAndToneCurvesUseTheSameFifteenSlots() {
        let manual = ReChordEqualizer.manualCurve(bandsDB: [6, 5, 4])
        XCTAssertEqual(manual.gainsDB.count, 15)
        XCTAssertEqual(manual.gainsDB[0], 6)
        XCTAssertEqual(manual.gainsDB[1], 5)
        XCTAssertEqual(manual.gainsDB[12], 0)
        XCTAssertLessThanOrEqual(manual.preampDB, 0)

        let warm = ReChordEqualizer.toneCurve(x: -5, y: 5, focused: false)
        XCTAssertEqual(warm.gainsDB[12], 6, accuracy: 0.0001)
        XCTAssertEqual(warm.gainsDB[13], 6, accuracy: 0.0001)
        XCTAssertEqual(warm.gainsDB[14], -6, accuracy: 0.0001)
        XCTAssertEqual(warm.qs[12], 0.5, accuracy: 0.0001)

        let focused = ReChordEqualizer.toneCurve(x: 99, y: -99, focused: true)
        XCTAssertEqual(focused.gainsDB[12], -6, accuracy: 0.0001)
        XCTAssertEqual(focused.gainsDB[13], -6, accuracy: 0.0001)
        XCTAssertEqual(focused.gainsDB[14], 6, accuracy: 0.0001)
        XCTAssertEqual(focused.qs[13], 2.2, accuracy: 0.0001)
    }

    func testReChordPeakLimiterAttackReleaseAndReset() {
        var limiter = ReChordPeakLimiter()
        limiter.configure(sampleRate: 48_000)
        let attack = limiter.gain(for: 2)
        XCTAssertEqual(attack, ReChordPeakLimiter.ceiling / 2, accuracy: 0.0001)
        let release = limiter.gain(for: 0.5)
        XCTAssertGreaterThan(release, attack)
        XCTAssertLessThan(release, 1)
        limiter.reset()
        XCTAssertEqual(limiter.gain(for: 0.5), 1, accuracy: 0.0001)
        XCTAssertEqual(limiter.gain(for: 0), 1, accuracy: 0.0001)
    }


    func testReChordPlaylistMovesUseMinimalLongestIncreasingSubsequencePlan() {
        XCTAssertEqual(
            ReChordPlaylistOrder.moves(current: ["a", "b", "c", "d"], target: ["a", "c", "b", "d"]),
            [ReChordPlaylistMove(setVideoID: "c", before: "b")]
        )
        XCTAssertEqual(
            ReChordPlaylistOrder.moves(current: ["a", "b", "c"], target: ["c", "a", "b"]),
            [ReChordPlaylistMove(setVideoID: "c", before: "a")]
        )
        XCTAssertEqual(ReChordPlaylistOrder.moves(current: ["a", "b"], target: ["a", "b"]), [])
    }

    func testReChordPlaylistMovesRejectChangedOrDuplicateEntrySets() {
        XCTAssertEqual(ReChordPlaylistOrder.moves(current: ["a", "b"], target: ["a", "c"]), [])
        XCTAssertEqual(ReChordPlaylistOrder.moves(current: ["a", "b"], target: ["a"]), [])
        XCTAssertEqual(ReChordPlaylistOrder.moves(current: ["a", "a"], target: ["a", "a"]), [])
    }


    func testReChordQueueTierManualClassification() {
        XCTAssertTrue(ReChordQueueTier.userQueue.isManualQueue)
        XCTAssertTrue(ReChordQueueTier.appendQueue.isManualQueue)
        XCTAssertFalse(ReChordQueueTier.context.isManualQueue)
        XCTAssertFalse(ReChordQueueTier.autoplay.isManualQueue)
    }

    func testReChordVersionTimeMapSortsAndMapsSharedSegmentsAndGaps() throws {
        let map = try ReChordVersionTimeMap(segments: [
            ReChordVersionTimeSegment(fromStartMs: 10_000, toStartMs: 12_000, durationMs: 5_000),
            ReChordVersionTimeSegment(fromStartMs: 2_000, toStartMs: 3_000, durationMs: 4_000)
        ])
        XCTAssertEqual(map.map(positionMs: 1_000), 3_000)
        XCTAssertEqual(map.map(positionMs: 2_500), 3_500)
        XCTAssertEqual(map.map(positionMs: 7_000), 12_000)
        XCTAssertEqual(map.map(positionMs: 12_000), 14_000)
        XCTAssertEqual(map.map(positionMs: 20_000), 17_000)
    }

    func testReChordVersionTimeMapCanBeInverted() throws {
        let map = try ReChordVersionTimeMap(segments: [
            ReChordVersionTimeSegment(fromStartMs: 1_000, toStartMs: 4_000, durationMs: 2_000),
            ReChordVersionTimeSegment(fromStartMs: 8_000, toStartMs: 10_000, durationMs: 3_000)
        ])
        let inverse = try map.inverted()
        XCTAssertEqual(inverse.map(positionMs: 5_000), 2_000)
        XCTAssertEqual(inverse.map(positionMs: 11_000), 9_000)
        XCTAssertThrowsError(try ReChordVersionTimeMap(segments: []))
    }


    func testReChordAnalysisStateAndSmartAnalysisDefaults() {
        let state = ReChordSmartAnalysis()
        XCTAssertEqual(state.current, .waiting)
        XCTAssertEqual(state.next, .waiting)
        XCTAssertEqual(ReChordTrackAnalysisState.allCases.count, 5)
    }

    func testReChordMixDeckCopyHelpersPreserveUnchangedState() {
        let deck = ReChordMixDeck(
            title: "Track", artist: "Artist", artworkURL: nil, bpm: 120,
            key: "C major", durationMs: 180_000, waveStart: 10, waveEnd: 30,
            analysing: true, decoding: false
        )
        XCTAssertEqual(deck.withDecoding(false), deck)
        let decoding = deck.withDecoding(true)
        XCTAssertTrue(decoding.decoding)
        XCTAssertTrue(decoding.analysing)
        let wave = deck.withWave(low: [0.1, 0.2], mid: [0.3], high: [0.4], start: 12, end: 28)
        XCTAssertEqual(wave.low, [0.1, 0.2])
        XCTAssertEqual(wave.waveStart, 12)
        XCTAssertEqual(wave.waveEnd, 28)
    }

    func testReChordMixTransitionViewDeckReplacementPreservesTiming() {
        let first = ReChordMixDeck(title: "A", artist: "X", artworkURL: nil, bpm: 120, key: "", durationMs: 100_000, waveStart: 0, waveEnd: 20)
        let second = ReChordMixDeck(title: "B", artist: "Y", artworkURL: nil, bpm: 122, key: "", durationMs: 110_000, waveStart: 0, waveEnd: 20)
        let view = ReChordMixTransitionView(
            outgoing: first, incoming: second, outStart: 80, outEnd: 95,
            inStart: 5, inEnd: 20, beats: 8, beatMarks: [0, 0.5, 1],
            fadeOut: [1, 0], fadeIn: [0, 1], bassSwapAt: 0.7
        )
        let replacement = view.withDecks(outgoing: second, incoming: first)
        XCTAssertEqual(replacement.outStart, 80)
        XCTAssertEqual(replacement.outEnd, 95)
        XCTAssertEqual(replacement.beats, 8)
        XCTAssertEqual(replacement.bassSwapAt, 0.7)
        XCTAssertEqual(replacement.outgoing.title, "B")
    }


    func testReChordAutoMixArtworkWindowPreparationAndMinimumDuration() {
        let late = ReChordAutoMixArtworkTuning.windowAfter(swap: 10, end: 15, preparedForSeconds: 0)
        XCTAssertEqual(late?.startSeconds ?? 0, 11.5, accuracy: 0.0001)
        XCTAssertEqual(late?.endSeconds ?? 0, 14.1, accuracy: 0.0001)

        let prepared = ReChordAutoMixArtworkTuning.windowAfter(swap: 10, end: 15, preparedForSeconds: 2)
        XCTAssertEqual(prepared?.startSeconds ?? 0, 10.6, accuracy: 0.0001)
        XCTAssertEqual(prepared?.endSeconds ?? 0, 13.2, accuracy: 0.0001)

        let short = ReChordAutoMixArtworkTuning.windowAfter(swap: 10, end: 10.79, preparedForSeconds: 5)
        XCTAssertNil(short)
    }

    func testReChordAutoMixRevealCurveAndProgressExtrapolation() {
        XCTAssertEqual(ReChordAutoMixArtworkTuning.ease(0), 0, accuracy: 0.0001)
        XCTAssertEqual(ReChordAutoMixArtworkTuning.ease(1), 1, accuracy: 0.0001)
        XCTAssertEqual(ReChordAutoMixArtworkTuning.revealProgress(0.5), 0.5, accuracy: 0.0001)

        let identity = ReChordQueueEntryIdentity(mediaID: "song", queueEntryID: "entry", occurrence: 0)
        let state = ReChordAutoMixVisualState(
            generation: 1,
            outgoing: ReChordAutoMixVisualTrack(identity: identity, armedIndex: 0, artworkURL: nil),
            incoming: ReChordAutoMixVisualTrack(identity: identity, armedIndex: 1, artworkURL: nil),
            phase: .mixing,
            audioSeconds: 5,
            artworkWindow: ReChordAutoMixArtworkWindow(startSeconds: 4, endSeconds: 8),
            artworkProgress: 0.2,
            sampledAtNanos: 1_000_000_000
        )
        XCTAssertEqual(state.artworkProgressAt(frameNanos: 1_500_000_000), 0.28, accuracy: 0.0001)
        XCTAssertEqual(state.artworkProgressAt(frameNanos: 5_000_000_000), 0.28, accuracy: 0.0001)
    }


    func testReChordTempoOctaveAlignmentAndStretchWindow() {
        XCTAssertEqual(ReChordTempoPolicy.alignTempoOctave(outgoingBPM: 120, incomingBPM: 60), 120, accuracy: 0.0001)
        XCTAssertEqual(ReChordTempoPolicy.incomingRateBetween(outgoingBPM: 120, incomingBPM: 60), 1, accuracy: 0.0001)
        XCTAssertTrue(ReChordTempoPolicy.stretchReachable(outgoingBPM: 100, incomingBPM: 110))
        XCTAssertFalse(ReChordTempoPolicy.stretchReachable(outgoingBPM: 100, incomingBPM: 130))
        XCTAssertFalse(ReChordTempoPolicy.incomingRateBetween(outgoingBPM: 0, incomingBPM: 100).isFinite)
    }

    func testReChordVocalMaskScaleAndOverlapThresholds() {
        XCTAssertEqual(ReChordTempoPolicy.heuristicVocalOnModelScale(0.3), 0.125, accuracy: 0.0001)
        XCTAssertEqual(ReChordTempoPolicy.heuristicVocalOnModelScale(0.6), 0.25, accuracy: 0.0001)
        XCTAssertEqual(ReChordTempoPolicy.heuristicVocalOnModelScale(1), 1, accuracy: 0.0001)
        XCTAssertTrue(ReChordTempoPolicy.isVocalClash(outgoingActivity: 0.25, incomingActivity: 0.8))
        XCTAssertFalse(ReChordTempoPolicy.isVocalClash(outgoingActivity: nil, incomingActivity: 0.8))
        XCTAssertEqual(ReChordTempoPolicy.vocalOverlapAmount(outgoingActivity: 0.625, incomingActivity: 0.9), 0.5, accuracy: 0.0001)
        XCTAssertEqual(ReChordTempoPolicy.vocalOverlapAmount(outgoingActivity: nil, incomingActivity: 0.9), 0)
    }


    func testReChordTrackAnalysisUsabilityAndRMSConversions() {
        var analysis = ReChordTrackAnalysis(status: ReChordTrackAnalysis.statusReady, bpm: 120)
        XCTAssertTrue(analysis.isUsable)
        analysis.bpm = 0
        XCTAssertFalse(analysis.isUsable)
        analysis.status = "pending"
        analysis.bpm = 120
        XCTAssertFalse(analysis.isUsable)
        XCTAssertEqual(ReChordTrackAnalysis.levelFromRMS(0), 0)
        XCTAssertEqual(ReChordTrackAnalysis.levelFromRMS(1), 1, accuracy: 0.0001)
        XCTAssertEqual(ReChordTrackAnalysis.rmsFromLevel(1), 1, accuracy: 0.0001)
        XCTAssertEqual(ReChordTrackAnalysis.rmsFromLevel(0), 0)
    }

    func testReChordTransitionPolicyConfidenceAndTempoTiers() {
        let confident = ReChordTrackAnalysis(bpm: 120, beatConfidence: 0.8)
        let sameTempo = ReChordTrackAnalysis(bpm: 120, beatConfidence: 0.9)
        XCTAssertEqual(
            ReChordTransitionPolicy.assessTransitionTier(outgoing: confident, incoming: sameTempo).tier,
            .beatmatched
        )

        let distant = ReChordTrackAnalysis(bpm: 150, beatConfidence: 0.9)
        let assisted = ReChordTransitionPolicy.assessTransitionTier(outgoing: confident, incoming: distant)
        XCTAssertEqual(assisted.tier, .djAssisted)
        XCTAssertEqual(assisted.reasons, ["tempo-distance"])

        let uncertain = ReChordTrackAnalysis(bpm: 120, beatConfidence: 0.1)
        XCTAssertEqual(
            ReChordTransitionPolicy.assessTransitionTier(outgoing: uncertain, incoming: uncertain).tier,
            .plainCrossfade
        )
    }

    func testReChordTransitionPolicyRanksMixInAndMixOutCandidates() {
        let analysis = ReChordTrackAnalysis(
            duration: 40,
            bpm: 120,
            beatInterval: 0.5,
            downbeats: [4.1],
            audibleStartTime: 1,
            contentEndTime: 40,
            mixInCandidates: [
                ReChordMixCandidate(time: 4, score: 0.8, type: "main_drop"),
                ReChordMixCandidate(time: 2, score: 0.8, type: "pickup")
            ],
            mixOutCandidates: [
                ReChordMixCandidate(time: 10, score: 0.95, type: "energy_cliff"),
                ReChordMixCandidate(time: 20, score: 0.9, type: "outro_start")
            ],
            energyCurve: [
                ReChordEnergySample(time: 0, energy: 0),
                ReChordEnergySample(time: 10, energy: 1),
                ReChordEnergySample(time: 20, energy: 1),
                ReChordEnergySample(time: 30, energy: 0),
                ReChordEnergySample(time: 40, energy: 0)
            ]
        )
        let mixIns = ReChordTransitionPolicy.rankMixInCandidates(analysis)
        XCTAssertEqual(mixIns.first?.time, 4)
        let mixOuts = ReChordTransitionPolicy.rankMixOutCandidates(analysis)
        XCTAssertTrue(mixOuts.contains(where: { $0.time == 20 }))
        XCTAssertFalse(mixOuts.contains(where: { $0.time == 10 }))
        let anchor = ReChordTransitionPolicy.resolveMixOutAnchor(analysis)
        XCTAssertEqual(anchor.time, 20)
    }

    func testReChordTransitionPolicyMeasuresVocalAndAudibleRegions() {
        let outgoing = ReChordTrackAnalysis(
            energyCurve: [
                ReChordEnergySample(time: 0, energy: 1),
                ReChordEnergySample(time: 1, energy: 1),
                ReChordEnergySample(time: 2, energy: 1),
                ReChordEnergySample(time: 3, energy: 1)
            ],
            vocalActivityMask: [0.8, 0.8, 0.1, 0.8]
        )
        let incoming = ReChordTrackAnalysis(
            energyCurve: [
                ReChordEnergySample(time: 0, energy: 1),
                ReChordEnergySample(time: 1, energy: 1),
                ReChordEnergySample(time: 2, energy: 1),
                ReChordEnergySample(time: 3, energy: 1)
            ],
            vocalActivityMask: [0.8, 0.1, 0.8, 0.8]
        )
        XCTAssertEqual(
            ReChordTransitionPolicy.vocalActivityBetween(outgoing, start: 0, end: 1) ?? -1,
            0.8,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            ReChordTransitionPolicy.simultaneousVocalFraction(
                outgoing: outgoing, incoming: incoming,
                outStart: 0, outEnd: 3, inStart: 0, rate: 1
            ) ?? -1,
            0.5,
            accuracy: 0.0001
        )
        XCTAssertEqual(ReChordTransitionPolicy.audibleSecondsBetween(outgoing, start: 0, end: 3) ?? -1, 4, accuracy: 0.0001)
    }


    func testReChordAutomixAnalysisSourceRequiresCanonicalCacheKey() {
        XCTAssertTrue(ReChordAutomixAnalysisSource.isCanonicalYouTubeRendition(videoID: nil, cacheKey: "any-cache"))
        XCTAssertTrue(ReChordAutomixAnalysisSource.isCanonicalYouTubeRendition(videoID: "video", cacheKey: "video"))
        XCTAssertFalse(ReChordAutomixAnalysisSource.isCanonicalYouTubeRendition(videoID: "video", cacheKey: "video#alt"))
        XCTAssertEqual(
            ReChordAutomixAnalysisSource.opusURI(videoID: "abc123"),
            "bitchord://watch?v=abc123&automix_opus=1"
        )
        XCTAssertTrue(ReChordAutomixAnalysisSource.requestsYouTubeOpus(marker: "1"))
        XCTAssertFalse(ReChordAutomixAnalysisSource.requestsYouTubeOpus(marker: "true"))
        XCTAssertFalse(ReChordAutomixAnalysisSource.requestsYouTubeOpus(marker: nil))
    }


    func testReChordLoopMixFindsInstrumentalLoopsAndBuildsBeatClock() throws {
        let outgoingDownbeats = stride(from: 60.0, through: 118.0, by: 2.0).map { $0 }
        let incomingDownbeats = stride(from: 0.0, through: 50.0, by: 2.0).map { $0 }
        let outgoing = ReChordTrackAnalysis(
            duration: 120, bpm: 120, beatInterval: 0.5,
            tailBeats: ReChordBeatSide(beats: [], downbeats: outgoingDownbeats, bpm: 120, confidence: 1)
        )
        let incoming = ReChordTrackAnalysis(
            duration: 120, bpm: 120, beatInterval: 0.5,
            headBeats: ReChordBeatSide(beats: [], downbeats: incomingDownbeats, bpm: 120, confidence: 1)
        )
        let plan = try XCTUnwrap(ReChordLoopMix.plan(
            outgoing: outgoing, outgoingDuration: 120,
            incoming: incoming, incomingDuration: 120,
            earliestOutgoingSeconds: 50,
            sungOutgoing: [], sungIncoming: []
        ))
        XCTAssertEqual(plan.out.loopStart, 110, accuracy: 0.0001)
        XCTAssertEqual(plan.out.loopEnd, 118, accuracy: 0.0001)
        XCTAssertEqual(plan.incoming.loopStart, 0, accuracy: 0.0001)
        XCTAssertEqual(plan.fold, 1, accuracy: 0.0001)
        XCTAssertEqual(plan.totalBars, 8)

        let clock = ReChordLoopMix.Clock(plan: plan)
        XCTAssertEqual(clock.beats, 32)
        XCTAssertEqual(clock.enterEnd, 8, accuracy: 0.0001)
        XCTAssertEqual(clock.releaseAt, 16, accuracy: 0.0001)
        XCTAssertEqual(clock.elementAt, 20, accuracy: 0.0001)
        XCTAssertEqual(ReChordLoopMix.positionAt(clock: clock, side: .outgoing, time: 1.25) ?? -1, 111.25, accuracy: 0.0001)
        XCTAssertEqual(ReChordLoopMix.positionAt(clock: clock, side: .incoming, time: 1.25) ?? -1, 1.25, accuracy: 0.0001)
        XCTAssertNil(ReChordLoopMix.positionAt(clock: clock, side: .outgoing, time: clock.releaseAt))
        XCTAssertEqual(ReChordLoopMix.positionAt(clock: clock, side: .incoming, time: clock.releaseAt) ?? -1, 8, accuracy: 0.0001)
        XCTAssertEqual(ReChordLoopMix.beatPhaseAt(clock: clock, time: 0.25) ?? -1, 0.5, accuracy: 0.0001)
    }

    func testReChordLoopMixRejectsVideoAndMissingBeatGrid() {
        let valid = ReChordTrackAnalysis(bpm: 120, beatInterval: 0.5, firstBeat: 0)
        XCTAssertNil(ReChordLoopMix.plan(
            outgoing: valid, outgoingDuration: 120,
            incoming: valid, incomingDuration: 120,
            earliestOutgoingSeconds: 0,
            outgoingIsVideo: true
        ))
        XCTAssertNil(ReChordLoopMix.plan(
            outgoing: ReChordTrackAnalysis(), outgoingDuration: 120,
            incoming: valid, incomingDuration: 120,
            earliestOutgoingSeconds: 0
        ))
    }

    func testReChordLoopMixMaskCoverageAndLyricsSpans() {
        let values: [Float] = [0.5, 0.5, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1]
        let stats = ReChordLoopMix.maskStats(
            [ReChordCurveWindow(startTime: 0, frameRate: 10, values: values)],
            from: 0, to: 1
        )
        XCTAssertEqual(stats?.share ?? -1, 0.2, accuracy: 0.0001)
        XCTAssertEqual(stats?.longestRunSeconds ?? -1, 0.2, accuracy: 0.0001)
        XCTAssertNil(ReChordLoopMix.maskStats(
            [ReChordCurveWindow(startTime: 0, frameRate: 10, values: Array(repeating: 0, count: 5))],
            from: 0, to: 1
        ))

        let spans = ReChordLoopMix.sungSpans([
            ReChordLoopMix.Line(timeMs: 1_000, endMs: nil, blank: false),
            ReChordLoopMix.Line(timeMs: 3_000, endMs: nil, blank: true),
            ReChordLoopMix.Line(timeMs: 6_000, endMs: 8_000, blank: false)
        ])
        XCTAssertEqual(spans.count, 2)
        XCTAssertEqual(spans[0].start, 0.85, accuracy: 0.0001)
        XCTAssertEqual(spans[0].end, 3.35, accuracy: 0.0001)
        XCTAssertEqual(spans[0].certainUntil, 3.35, accuracy: 0.0001)
        XCTAssertEqual(spans[1].start, 5.85, accuracy: 0.0001)
        XCTAssertEqual(spans[1].end, 8.35, accuracy: 0.0001)
    }


    func testReChordTrackActionPolicyAndSpotifyPlaceholders() {
        XCTAssertTrue(ReChordTrackActionPolicy.isYouTubeVideoID("abc123"))
        XCTAssertFalse(ReChordTrackActionPolicy.isYouTubeVideoID("sp:abc"))
        XCTAssertFalse(ReChordTrackActionPolicy.isYouTubeVideoID("local:track"))
        XCTAssertFalse(ReChordTrackActionPolicy.isYouTubeVideoID("content://media/1"))
        XCTAssertFalse(ReChordTrackActionPolicy.isYouTubeVideoID("smb://server/music.mp3"))
        XCTAssertTrue(ReChordSpotifyMatch.isPending("sp:abc"))
        XCTAssertTrue(ReChordSpotifyMatch.isMissing("sp-miss:abc"))
        XCTAssertTrue(ReChordSpotifyMatch.isUnresolved("sp:abc"))

        XCTAssertEqual(
            ReChordTrackActionPolicy.resolveMutationTarget(
                videoID: "abc", localURI: nil, signedIn: true, localOnlyMode: false
            ), .youtube
        )
        XCTAssertEqual(
            ReChordTrackActionPolicy.resolveMutationTarget(
                videoID: "abc", localURI: "file://track", signedIn: false, localOnlyMode: false
            ), .offline
        )
        XCTAssertEqual(
            ReChordTrackActionPolicy.resolveMutationTarget(
                videoID: "local:track", localURI: "file://track", signedIn: true, localOnlyMode: false
            ), .offline
        )
        XCTAssertEqual(
            ReChordTrackActionPolicy.resolveMutationTarget(
                videoID: "sp:track", localURI: "file://track", signedIn: true, localOnlyMode: false
            ), .none
        )
        XCTAssertEqual(
            ReChordTrackActionPolicy.resolveMutationTarget(
                videoID: "abc", localURI: "file://track", clipStartMs: 100, signedIn: true, localOnlyMode: false
            ), .offline
        )
    }

    func testReChordJamInviteParsingMatchesSharedContract() {
        XCTAssertEqual(
            ReChordJamInvite.parse(" https://bitchord.kushagrasingh.in/invite/ab12cd?source=share "),
            "AB12CD"
        )
        XCTAssertEqual(
            ReChordJamInvite.parse("HTTPS://BITCHORD.KUSHAGRASINGH.IN/invite/ab12cd#join"),
            "AB12CD"
        )
        XCTAssertNil(ReChordJamInvite.parse("https://example.com/invite/AB12CD"))
        XCTAssertNil(ReChordJamInvite.parse("https://bitchord.kushagrasingh.in/invite/ABCDE"))
        XCTAssertNil(ReChordJamInvite.parse("https://bitchord.kushagrasingh.in/invite/ABC12/"))
        XCTAssertEqual(ReChordJamInvite.url(code: "ab12cd"), "https://bitchord.kushagrasingh.in/invite/AB12CD")
    }

    func testReChordServerClockChoosesLowestRecentRoundTrip() {
        var now: Int64 = 10_000
        let clock = ReChordServerClock(localNowMs: { now })
        XCTAssertFalse(clock.synced)
        XCTAssertNil(clock.serverNowMs())

        clock.record(sentAtLocalMs: 1_000, serverMs: 5_100, receivedAtLocalMs: 1_200)
        XCTAssertEqual(clock.offsetMs, 4_000)
        XCTAssertEqual(clock.roundTripMs, 200)
        XCTAssertEqual(clock.serverNowMs(), 14_000)

        clock.record(sentAtLocalMs: 1_300, serverMs: 5_550, receivedAtLocalMs: 1_400)
        XCTAssertEqual(clock.offsetMs, 4_200)
        XCTAssertEqual(clock.roundTripMs, 100)

        // An expired low-latency sample must not win over a current sample.
        clock.record(sentAtLocalMs: 200_000, serverMs: 205_050, receivedAtLocalMs: 200_100)
        XCTAssertEqual(clock.offsetMs, 5_000)
        XCTAssertEqual(clock.roundTripMs, 100)
        now = 20_000
        XCTAssertEqual(clock.serverNowMs(), 25_000)

        clock.reset()
        XCTAssertFalse(clock.synced)
        XCTAssertEqual(clock.roundTripMs, 0)
    }

    func testReChordPartyQueueReadingPrefersCurrentDuplicate() {
        let repeated = ReChordPartyTrack(videoId: "same")
        let queue = ReChordPartyQueue(seq: 7, index: 2, items: [
            .init(videoId: "old"), repeated, .init(videoId: "same"), .init(videoId: "next")
        ])
        let playback = ReChordPartyPlayback(queueSeq: 7, queueIndex: 2)
        XCTAssertEqual(ReChordPartyQueueReading.indexOf(queue: queue, playback: playback, videoID: "same"), 2)
        XCTAssertEqual(
            ReChordPartyQueueReading.upcomingAfter(queue: queue, playback: playback, videoID: "same").map(\.videoId),
            ["next"]
        )
        XCTAssertEqual(ReChordPartyQueueReading.indexOf(queue: queue, playback: playback, videoID: "missing"), -1)
        XCTAssertEqual(ReChordPartyQueueReading.upcomingAfter(queue: queue, playback: playback, videoID: nil), [])
    }

    func testReChordPartyWireModelsUseServerFieldNames() throws {
        let original = ReChordPartyPlayback(
            seq: 3, track: .init(videoId: "v1", title: "Song"),
            queueSeq: 2, queueLength: 4, queueIndex: 1,
            isPlaying: true, positionMs: 500, anchorMs: 1_000,
            effectivePositionMs: 750, updatedBy: "member", startedBy: "member",
            startedByName: "Listener", autoplayEnabled: true, updatedAtMs: 2_000
        )
        let data = try JSONEncoder().encode(original)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["queueIndex"] as? Int, 1)
        XCTAssertEqual(json["isPlaying"] as? Bool, true)
        XCTAssertNil(json["queue_index"])
        let decoded = try JSONDecoder().decode(ReChordPartyPlayback.self, from: data)
        XCTAssertEqual(decoded, original)

        let apiError = try JSONDecoder().decode(
            ReChordAPIError.self,
            from: Data("{\"error\":\"not_found\",\"message\":\"missing\"}".utf8)
        )
        XCTAssertEqual(apiError.code, "not_found")
    }

    func testReChordPartyWireModelsApplyKotlinDefaultsForMissingKeys() throws {
        let snapshot = try JSONDecoder().decode(
            ReChordPartySnapshot.self,
            from: Data("{}".utf8)
        )
        XCTAssertEqual(snapshot.code, "")
        XCTAssertEqual(snapshot.maxMembers, 5)
        XCTAssertFalse(snapshot.hostOnlyControl)
        XCTAssertTrue(snapshot.members.isEmpty)
        XCTAssertEqual(snapshot.playback.queueIndex, -1)
        XCTAssertEqual(snapshot.queue.index, -1)

        let track = try JSONDecoder().decode(
            ReChordPartyTrack.self,
            from: Data(#"{"videoId":"track"}"#.utf8)
        )
        XCTAssertEqual(track.title, "")
        XCTAssertEqual(track.artist, "")
        XCTAssertFalse(track.fromAutoplay)

        let error = try JSONDecoder().decode(ReChordAPIError.self, from: Data("{}".utf8))
        XCTAssertEqual(error.code, "")
        XCTAssertEqual(error.message, "")

        // Kotlin defaults apply only when a key is absent; explicit null for a
        // non-nullable field remains malformed wire data.
        XCTAssertThrowsError(try JSONDecoder().decode(
            ReChordPartySnapshot.self,
            from: Data(#"{"maxMembers":null}"#.utf8)
        ))
    }

    func testReChordAutomixPerformanceModeBudgets() {
        XCTAssertEqual(ReChordAutomixPerformanceMode.efficient.inferenceThreads, 1)
        XCTAssertTrue(ReChordAutomixPerformanceMode.efficient.yieldsToPlayback)
        XCTAssertEqual(ReChordAutomixPerformanceMode.balanced.inferenceThreads, 2)
        XCTAssertFalse(ReChordAutomixPerformanceMode.balanced.yieldsToPlayback)
        XCTAssertEqual(ReChordAutomixPerformanceMode.performance.inferenceThreads, 4)
    }


    func testReChordHomeSectionsFilterAndOrderLikeAndroid() {
        let recents = ReChordHomeShelf(title: "Recently Played", items: [
            .init(title: "A", subtitle: "", thumbnailUrl: nil, videoId: "a", browseId: nil)
        ])
        let quick = ReChordHomeShelf(title: "Quick Picks", items: [
            .init(title: "B", subtitle: "", thumbnailUrl: nil, videoId: "b", browseId: nil)
        ])
        let artist = ReChordHomeShelf(title: "Taylor Swift", items: [
            .init(title: "Song 1", subtitle: "Taylor Swift • Album", thumbnailUrl: nil, videoId: "1", browseId: nil),
            .init(title: "Song 2", subtitle: "Taylor Swift • Album", thumbnailUrl: nil, videoId: "2", browseId: nil)
        ])
        let videos = ReChordHomeShelf(title: "Music Videos", items: [
            .init(title: "Video", subtitle: "", thumbnailUrl: nil, videoId: "v", browseId: nil)
        ])
        let generic = ReChordHomeShelf(title: "For You", items: [
            .init(title: "One", subtitle: "", thumbnailUrl: nil, videoId: "1", browseId: nil),
            .init(title: "Two", subtitle: "", thumbnailUrl: nil, videoId: "2", browseId: nil)
        ])
        XCTAssertEqual(ReChordHomeSections.key(recents), ReChordHomeSections.recents)
        XCTAssertFalse(ReChordHomeSections.isRecurring(artist))
        XCTAssertFalse(ReChordHomeSections.isRecurring(videos))
        XCTAssertTrue(ReChordHomeSections.isRecurring(generic))
        XCTAssertEqual(
            ReChordHomeSections.arrange([quick, generic, artist, videos, recents], overrides: [:]).map(\.title),
            ["Recently Played", "Quick Picks", "For You"]
        )
        XCTAssertFalse(ReChordHomeSections.visible(key: ReChordHomeSections.topSongs, overrides: [:]))
        XCTAssertTrue(ReChordHomeSections.visible(key: ReChordHomeSections.topSongs, overrides: [ReChordHomeSections.topSongs: true]))
    }

    func testReChordHomeSectionsRemovedTitlesAndBrowseIdentity() {
        XCTAssertTrue(ReChordHomeSections.removed(title: " New Albums & Singles "))
        XCTAssertTrue(ReChordHomeSections.removed(title: "Artist — Album"))
        XCTAssertFalse(ReChordHomeSections.removed(title: "Listen Again"))
        let artist = ReChordHomeShelf(
            title: "Artist Name", items: [],
            moreBrowseId: "UC123", moreParams: nil
        )
        XCTAssertFalse(ReChordHomeSections.isRecurring(artist))
        XCTAssertEqual(ReChordHomeSections.key(artist), "feed:UC123:")
    }


    func testReChordPlaybackPolicyDecisions() {
        XCTAssertTrue(ReChordPlaybackResumePolicy.shouldResume(wasPlaying: true, currentlyRequested: true))
        XCTAssertFalse(ReChordPlaybackResumePolicy.shouldResume(wasPlaying: true, currentlyRequested: false))
        XCTAssertFalse(ReChordPlaybackResumePolicy.shouldResume(wasPlaying: false, currentlyRequested: true))

        XCTAssertTrue(ReChordCachedFlacReusePolicy.mayReuse(
            sourceEnabled: true, sourceComplete: true,
            sourcePermitted: true, renditionMatchesPreference: true
        ))
        XCTAssertFalse(ReChordCachedFlacReusePolicy.mayReuse(
            sourceEnabled: true, sourceComplete: false,
            sourcePermitted: true, renditionMatchesPreference: true
        ))

        XCTAssertFalse(ReChordAudioOutputPolicy.shouldUseFloatOutput(
            requestedMode: .float32, routeKind: .phone, advertisesPCMFloat: true
        ))
        XCTAssertTrue(ReChordAudioOutputPolicy.shouldUseFloatOutput(
            requestedMode: .automatic, routeKind: .bluetooth,
            advertisesPCMFloat: false, bluetoothCodecBitDepth: 24
        ))
        XCTAssertFalse(ReChordAudioOutputPolicy.shouldUseFloatOutput(
            requestedMode: .pcm16, routeKind: .usb, advertisesPCMFloat: true
        ))
        XCTAssertTrue(ReChordAudioOutputPolicy.isUnsafeFloatFLACDecoder(name: "OMX.SEC.FLAC.Decoder"))
        XCTAssertFalse(ReChordAudioOutputPolicy.isUnsafeFloatFLACDecoder(name: "apple.aac.decoder"))

        XCTAssertEqual(
            ReChordVersionDisplayAction.forPlayback(isVideo: true, hasCompanionPicture: true),
            .hidePicture
        )
        XCTAssertEqual(
            ReChordVersionDisplayAction.forPlayback(isVideo: true, hasCompanionPicture: false, preferMusicOnlyActive: true),
            .hideNativePicture
        )
        XCTAssertEqual(
            ReChordVersionDisplayAction.forPlayback(isVideo: false, hasCompanionPicture: false),
            .showPicture
        )
    }

    func testReChordPlaybackMemoryBudgetMatchesAndroidThresholds() {
        let constrained = ReChordPlaybackMemoryBudget(heapLimitBytes: 180 * 1_048_576, lowRamDevice: false)
        XCTAssertTrue(constrained.constrained)
        XCTAssertTrue(constrained.tightHeap)
        XCTAssertEqual(constrained.backBufferMs, 5_000)
        XCTAssertEqual(constrained.browseCacheEntries, 512)
        XCTAssertEqual(constrained.artworkCacheBytes, 16 * 1_048_576)
        XCTAssertEqual(constrained.playlistSnapshotCacheEntries, 6)
        XCTAssertEqual(constrained.analysisResultCacheEntries, 128)
        XCTAssertEqual(constrained.maxWholeTrackAnalysisSeconds, 720)
        XCTAssertEqual(constrained.innertubeParsePermits, 2)
        XCTAssertEqual(constrained.targetBytes(role: .active, underPressure: false), 5 * 1_048_576)
        XCTAssertEqual(constrained.targetBytes(role: .qualityCheck, underPressure: true), 12 * 1_048_576)
        XCTAssertEqual(constrained.minimumReadAheadUs(role: .standby), 4_000_000)
        XCTAssertTrue(constrained.isUnderPressure(usedHeapBytes: 135 * 1_048_576))

        let normal = ReChordPlaybackMemoryBudget(heapLimitBytes: 512 * 1_048_576, lowRamDevice: false)
        XCTAssertFalse(normal.constrained)
        XCTAssertFalse(normal.tightHeap)
        XCTAssertEqual(normal.backBufferMs, 10_000)
        XCTAssertEqual(normal.artworkCacheBytes, 48 * 1_048_576)
        XCTAssertEqual(normal.playlistSnapshotCacheEntries, 16)
        XCTAssertEqual(normal.maxWholeTrackAnalysisSeconds, 1_200)
        XCTAssertEqual(normal.innertubeParsePermits, 4)
    }

    func testReChordSleepTimerUsesMonotonicDeadlineAndFade() {
        var now: Int64 = 10_000
        let timer = ReChordSleepTimer(monotonicNowMs: { now })
        XCTAssertFalse(timer.isRunning)
        timer.start(minutes: 15)
        XCTAssertEqual(timer.deadlineMs, 910_000)
        XCTAssertEqual(timer.remainingMs(), 900_000)
        XCTAssertTrue(timer.isRunning)

        now = 895_000
        XCTAssertEqual(timer.remainingMs(), 15_000)
        XCTAssertEqual(ReChordSleepTimer.calculateFadeVolume(remainingMs: 15_000), 0.5, accuracy: 0.0001)
        XCTAssertEqual(ReChordSleepTimer.calculateFadeVolume(remainingMs: 60_000), 1)
        XCTAssertEqual(ReChordSleepTimer.calculateFadeVolume(remainingMs: 0), 0)
        XCTAssertEqual(ReChordSleepTimer.calculateFadeVolume(remainingMs: 1, fadeOutEnabled: false), 1)

        XCTAssertEqual(ReChordSleepTimer.minutesAt(fraction: 0), 5)
        XCTAssertEqual(ReChordSleepTimer.minutesAt(fraction: 1), 720)
        XCTAssertEqual(ReChordSleepTimer.fractionOf(minutes: 362), 357.0 / 715.0, accuracy: 0.0001)
        timer.startAfterTrack()
        XCTAssertTrue(timer.afterTrack)
        XCTAssertNil(timer.deadlineMs)
        XCTAssertNil(timer.minutes)
        timer.cancel()
        XCTAssertFalse(timer.isRunning)
    }


    func testReChordTopPickMoodMappingsAndCoreMoodBoundary() {
        XCTAssertTrue(ReChordTopPickMood.energy.isCoreMood)
        XCTAssertTrue(ReChordTopPickMood.love.isCoreMood)
        XCTAssertFalse(ReChordTopPickMood.afterHours.isCoreMood)
        XCTAssertEqual(ReChordTopPickMood.relax.params, "ggMPOg1uX1JOQWZFeDByc2Jm")
        XCTAssertEqual(ReChordTopPickMood.heartbreak.params, ReChordTopPickMood.feelingBlue.params)
        XCTAssertEqual(ReChordTopPickMood.fitness.params, "ggMPOg1uX09LWkhnTjRGRUJh")
        XCTAssertEqual(ReChordTopPickMood.wellbeing.shelfWords, ["mindfulness", "meditation", "yoga"])
        XCTAssertEqual(ReChordTopPickMood.categoryBrowseID, "FEmusic_moods_and_genres_category")
    }

    func testReChordTopPickCarouselIdentityAndWireEnums() throws {
        let related = ReChordTopPick(
            kind: .relatedSong, title: "Related",
            recommendations: [.init(videoId: "track-1", title: "Song", artist: "Artist", thumbnailUrl: nil)]
        )
        XCTAssertEqual(related.carouselKey, "RELATED_SONG:track-1")

        let artist = ReChordTopPick(kind: .artistAndSimilar, title: "Artist", artistBrowseId: "UC123")
        XCTAssertEqual(artist.carouselKey, "ARTIST_AND_SIMILAR:UC123")

        let continuing = ReChordTopPick(kind: .continueListening, title: "Song", browseId: "ignored")
        XCTAssertEqual(continuing.carouselKey, "CONTINUE_LISTENING:CONTINUE_LISTENING")

        let encoded = try JSONEncoder().encode(ReChordTopPick(kind: .mood, mood: .relax))
        let decoded = try JSONDecoder().decode(ReChordTopPick.self, from: encoded)
        XCTAssertEqual(decoded, ReChordTopPick(kind: .mood, mood: .relax))
        XCTAssertEqual(ReChordAutoplayMode.discovery.rawValue, "DISCOVERY")
    }
    func testReChordLocalAlphabetArticleAndExplicitSortTagRules() {
        let alphabet = ReChordLocalAlphabet(locale: Locale(identifier: "en_US"),
                                            ignoreThe: true, ignoreAAndAn: true)
        XCTAssertEqual(alphabet.key("  The Beatles"), "Beatles")
        XCTAssertEqual(alphabet.key("An Artist"), "Artist")
        XCTAssertEqual(alphabet.key("A Band"), "Band")
        XCTAssertEqual(alphabet.key("The"), "The")
        XCTAssertEqual(alphabet.effectiveKey("The Beatles", explicitSortTag: "Beatles, The"), "Beatles, The")
        XCTAssertEqual(alphabet.effectiveKey("The Beatles", explicitSortTag: "   "), "Beatles")
    }

    func testReChordLocalAlphabetNaturalNumberAndFolderOrdering() {
        XCTAssertLessThan(ReChordLocalAlphabet.compareNaturalIgnoreCase("Track 2", "Track 10"), 0)
        XCTAssertGreaterThan(ReChordLocalAlphabet.compareNaturalIgnoreCase("CD 02", "CD 2"), 0)
        XCTAssertLessThan(ReChordLocalAlphabet.compareNaturalPathIgnoreCase(
            "/Music/CD 1/Sub", "/Music/CD 1 Bonus"
        ), 0)
        XCTAssertLessThan(ReChordLocalAlphabet.compareNaturalPathIgnoreCase(
            "/Music/CD 2", "/Music/CD 10"
        ), 0)
    }

    func testReChordLocalAlphabetScriptGroupsAndJumpLabels() {
        let alphabet = ReChordLocalAlphabet(locale: Locale(identifier: "en_US"))
        XCTAssertEqual(alphabet.scriptGroup("A song"), .latin)
        XCTAssertEqual(alphabet.scriptGroup("Журнал"), .cyrillic)
        XCTAssertEqual(alphabet.scriptGroup("東京"), .han)
        XCTAssertEqual(alphabet.scriptGroup("あい"), .hiragana)
        XCTAssertEqual(alphabet.scriptGroup("한글"), .hangul)
        XCTAssertEqual(alphabet.label("Beatles"), "B")
        XCTAssertEqual(alphabet.label("Журнал"), "А")
        XCTAssertEqual(alphabet.label("東京"), "漢")
        XCTAssertEqual(alphabet.label("#Playlist"), "#")
    }


    func testReChordAudioFileFormatExtensionAndPlayableClassification() {
        XCTAssertEqual(ReChordAudioFileFormats.extensionOf("/Music/Album/Track.FLAC"), "flac")
        XCTAssertEqual(ReChordAudioFileFormats.extensionOf("C:\\Music\\Track.M4A"), "m4a")
        XCTAssertEqual(ReChordAudioFileFormats.extensionOf("Track"), "")
        XCTAssertTrue(ReChordAudioFileFormats.isAudioFileName("song.opus"))
        XCTAssertFalse(ReChordAudioFileFormats.isAudioFileName("movie.mp4.backup"))
        XCTAssertTrue(ReChordAudioFileFormats.possibleVideoExtensions.contains("mp4"))
        XCTAssertFalse(ReChordAudioFileFormats.remoteAudioExtensions.contains("mp4"))
    }

    func testReChordAudioFileFormatLosslessDetectionAndDisplayLabels() {
        XCTAssertTrue(ReChordAudioFileFormats.isLossless(extension: "m4a", codec: " alac "))
        XCTAssertTrue(ReChordAudioFileFormats.isLossless(extension: ".FLAC"))
        XCTAssertTrue(ReChordAudioFileFormats.isLossless(extension: "mp3", isLosslessHint: true))
        XCTAssertFalse(ReChordAudioFileFormats.isLossless(extension: "mp3", codec: "AAC"))
        XCTAssertEqual(ReChordAudioFileFormats.displayFormat(extension: "m4a", codec: "alac"), "ALAC")
        XCTAssertEqual(ReChordAudioFileFormats.displayFormat(extension: "mka", codec: "flac"), "FLAC")
        XCTAssertEqual(ReChordAudioFileFormats.displayFormat(extension: "mka", codec: "opus"), "MKA")
        XCTAssertEqual(ReChordAudioFileFormats.displayFormat(extension: "aif"), "AIFF")
        XCTAssertEqual(ReChordAudioFileFormats.displayFormat(extension: nil, codec: "flac"), "FLAC")
    }

    func testReChordAudioFileFormatWatchedAndDirectURIExtensions() {
        XCTAssertTrue(ReChordAudioFileFormats.watchedMediaExtensions.contains("m3u8"))
        XCTAssertTrue(ReChordAudioFileFormats.watchedMediaExtensions.contains("flac"))
        XCTAssertTrue(ReChordAudioFileFormats.directFileURIExtensions.contains("dsf"))
        XCTAssertFalse(ReChordAudioFileFormats.directFileURIExtensions.contains("mp3"))
    }


    func testReChordTagNormalizationYearsAndTrackNumbers() {
        XCTAssertEqual(ReChordTagNormalization.parseYear("Recorded 2024-06-12"), 2024)
        XCTAssertEqual(ReChordTagNormalization.parseYear("1999 remaster"), 1999)
        XCTAssertNil(ReChordTagNormalization.parseYear("29999"))
        XCTAssertNil(ReChordTagNormalization.parseYear("year unknown"))
        XCTAssertEqual(ReChordTagNormalization.parseTrackOrDisc("03/12"), 3)
        XCTAssertEqual(ReChordTagNormalization.parseTrackOrDisc("1000/1000"), nil)
        XCTAssertEqual(ReChordTagNormalization.parseTrackOrDisc(" 7 "), 7)
    }

    func testReChordTagNormalizationID3Genres() {
        XCTAssertEqual(ReChordTagNormalization.cleanID3Genre("17"), "Rock")
        XCTAssertEqual(ReChordTagNormalization.cleanID3Genre("RX"), "Remix")
        XCTAssertEqual(ReChordTagNormalization.cleanID3Genre("CR"), "Cover")
        XCTAssertEqual(ReChordTagNormalization.cleanID3Genre("(17)"), "Rock")
        XCTAssertEqual(ReChordTagNormalization.cleanID3Genre("(17)Alt Rock"), "Alt Rock")
        XCTAssertEqual(ReChordTagNormalization.cleanID3Genre("(RX)"), "Remix")
        XCTAssertEqual(ReChordTagNormalization.cleanID3Genre("((17)"), "(17)")
        XCTAssertNil(ReChordTagNormalization.cleanID3Genre("<unknown>"))
        XCTAssertEqual(ReChordTagNormalization.cleanID3Genre("17", allowBareNumeric: false), "17")
    }

    func testReChordTagNormalizationReplayGainAndHiRes() {
        XCTAssertEqual(ReChordTagNormalization.parseReplayGainDB("-7,25 dB"), -7.25)
        XCTAssertNil(ReChordTagNormalization.parseReplayGainDB("90 dB"))
        XCTAssertNil(ReChordTagNormalization.parseReplayGainDB("nan"))
        XCTAssertEqual(ReChordTagNormalization.parseReplayGainPeak("0.98"), 0.98)
        XCTAssertNil(ReChordTagNormalization.parseReplayGainPeak("0"))
        XCTAssertTrue(ReChordTagNormalization.isHiResAudio(extension: "dsf", sampleRateHz: nil, bitsPerSample: nil))
        XCTAssertTrue(ReChordTagNormalization.isHiResAudio(extension: "flac", sampleRateHz: 44100, bitsPerSample: 24))
        XCTAssertFalse(ReChordTagNormalization.isHiResAudio(extension: "mp3", sampleRateHz: 96000, bitsPerSample: 24))
    }

    func testReChordTransitionPlannerIncomingCueLimit() {
        XCTAssertEqual(ReChordTransitionPlannerSupport.latestIncomingCue(length: 120), 30)
        XCTAssertEqual(ReChordTransitionPlannerSupport.latestIncomingCue(length: 0), .infinity)
        XCTAssertEqual(ReChordTransitionPlannerSupport.latestIncomingCue(length: -1), .infinity)
        XCTAssertEqual(ReChordTransitionPlannerSupport.latestIncomingCue(length: .infinity), .infinity)
    }

    func testReChordTransitionPlannerMixInPointSnapsToNearbyDownbeat() {
        let analysis = ReChordTrackAnalysis(
            bpm: 120,
            beatInterval: 0.5,
            downbeats: [4.0, 8.0, 12.0],
            mixInTime: 9.0,
            mixInCandidates: [
                ReChordMixCandidate(time: 8.8, score: 0.9, type: "main_drop")
            ]
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.incomingMixInPoint(analysis: analysis),
            8.0
        )
        XCTAssertNil(
            ReChordTransitionPlannerSupport.incomingMixInPoint(analysis: analysis, latest: 8.5)
        )
    }

    func testReChordTransitionPlannerMixInPointUsesStoredTimeAndTempoFallback() {
        let analysis = ReChordTrackAnalysis(
            bpm: 100,
            beatInterval: 0,
            downbeats: [10.0],
            mixInTime: 10.2
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.incomingMixInPoint(analysis: analysis),
            10.0
        )

        let withoutNearbyDownbeat = ReChordTrackAnalysis(mixInTime: 12.0)
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.incomingMixInPoint(analysis: withoutNearbyDownbeat),
            12.0
        )
        XCTAssertNil(
            ReChordTransitionPlannerSupport.incomingMixInPoint(analysis: ReChordTrackAnalysis())
        )
    }

    func testReChordTransitionPlannerIncomingStartPointFallbackOrder() {
        let audible = ReChordTrackAnalysis(
            firstBeat: 4.0,
            audibleStartTime: 2.0,
            pickupTime: 3.0
        )
        XCTAssertEqual(ReChordTransitionPlannerSupport.incomingStartPoint(audible), 2.0)

        let pickup = ReChordTrackAnalysis(
            firstBeat: 4.0,
            audibleStartTime: -1,
            pickupTime: 3.0
        )
        XCTAssertEqual(ReChordTransitionPlannerSupport.incomingStartPoint(pickup), 3.0)

        let firstBeat = ReChordTrackAnalysis(firstBeat: 4.0)
        XCTAssertEqual(ReChordTransitionPlannerSupport.incomingStartPoint(firstBeat), 4.0)
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.incomingStartPoint(ReChordTrackAnalysis()),
            0
        )
    }

    func testReChordTransitionPlannerSpokenWordDetection() {
        XCTAssertTrue(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Episode 12"))
        XCTAssertTrue(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "My PODCAST"))
        XCTAssertTrue(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Song", artist: "Audiobook narrator"))
        XCTAssertTrue(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Song", album: "Concert recording"))
        XCTAssertFalse(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Concertina"))
    }

    func testReChordTransitionPlannerExplicitLiveLabels() {
        XCTAssertTrue(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Song (Live)"))
        XCTAssertTrue(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Song - Live at Wembley"))
        XCTAssertTrue(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Song", album: "Live: At The Hall"))
        XCTAssertTrue(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Song [Acoustic Live]"))
        XCTAssertFalse(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Live It Up"))
        XCTAssertFalse(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Song", artist: "Live"))
        XCTAssertFalse(ReChordTransitionPlannerSupport.isSpokenOrLive(title: "Song", album: "Alive"))
    }


    func testReChordTransitionPlannerAlignsOutgoingStartToPhraseThenDownbeat() {
        let analysis = ReChordTrackAnalysis(
            beatInterval: 0.5,
            downbeats: [8.0, 12.0],
            phraseBoundaries: [7.0, 11.0]
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.alignedTransitionStart(
                analysis: analysis, target: 8.2, end: 20, preferEarlier: false, minimum: 0
            ),
            7.0
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.alignedTransitionStart(
                analysis: analysis, target: 8.2, end: 20, preferEarlier: true, minimum: 0
            ),
            7.0
        )
    }

    func testReChordTransitionPlannerAlbumIdentityAndTempoOctaves() {
        XCTAssertTrue(ReChordTransitionPlannerSupport.sameAlbum(
            leftAlbumID: "release-1", leftAlbum: "Album", leftArtist: "Artist",
            rightAlbumID: "release-1", rightAlbum: "Different", rightArtist: "Other"
        ))
        XCTAssertTrue(ReChordTransitionPlannerSupport.sameAlbum(
            leftAlbumID: "", leftAlbum: "Album", leftArtist: "Artist",
            rightAlbumID: "", rightAlbum: "Album", rightArtist: "Artist"
        ))
        XCTAssertFalse(ReChordTransitionPlannerSupport.sameAlbum(
            leftAlbumID: "", leftAlbum: "Album", leftArtist: "Artist A",
            rightAlbumID: "", rightAlbum: "Album", rightArtist: "Artist B"
        ))
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.normalizedTempoRatio(currentBPM: 120, nextBPM: 240),
            1, accuracy: 0.0001
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.normalizedTempoRatio(currentBPM: 100, nextBPM: 75),
            0.75, accuracy: 0.0001
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.normalizedTempoRatio(currentBPM: 0, nextBPM: 75),
            1, accuracy: 0.0001
        )
    }

    func testReChordTransitionPlannerUnmixablePairRequiresTempoAndConflict() {
        let slow = ReChordTrackAnalysis(bpm: 60, key: "C major", keyConfidence: 0.9)
        let fastClashing = ReChordTrackAnalysis(bpm: 180, key: "F♯ major", keyConfidence: 0.9)
        XCTAssertTrue(ReChordTransitionPlannerSupport.isUnmixablePair(
            outgoing: slow, incoming: fastClashing
        ))

        let sameKey = ReChordTrackAnalysis(bpm: 180, key: "C major", keyConfidence: 0.9)
        XCTAssertFalse(ReChordTransitionPlannerSupport.isUnmixablePair(
            outgoing: slow, incoming: sameKey
        ))
        let noTempo = ReChordTrackAnalysis(key: "C major", keyConfidence: 0.9)
        XCTAssertFalse(ReChordTransitionPlannerSupport.isUnmixablePair(
            outgoing: noTempo, incoming: fastClashing
        ))
        let uncertainKey = ReChordTrackAnalysis(bpm: 180, key: "F♯ major", keyConfidence: 0.1)
        XCTAssertFalse(ReChordTransitionPlannerSupport.isUnmixablePair(
            outgoing: slow, incoming: uncertainKey
        ))
    }



    func testReChordTransitionPlannerGeneralIncomingCueUsesRankedCandidatesFirst() {
        let analysis = ReChordTrackAnalysis(
            bpm: 120,
            downbeats: [4, 8, 12],
            mixInTime: 4,
            mixInCandidates: [
                ReChordMixCandidate(time: 8, score: 0.9, type: "main_drop"),
                ReChordMixCandidate(time: 12, score: 0.1, type: "pickup")
            ]
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.incomingCuePoint(analysis: analysis),
            8
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.incomingCuePoint(analysis: analysis, latest: 7),
            4
        )
    }

    func testReChordTransitionPlannerGeneralIncomingCueUsesIntroAndDownbeatFallbacks() {
        let intro = ReChordTrackAnalysis(
            duration: 180,
            downbeats: [4, 8, 12],
            introEndTime: 5
        )
        XCTAssertEqual(ReChordTransitionPlannerSupport.incomingCuePoint(analysis: intro), 8)

        let phrase = ReChordTrackAnalysis(phraseBoundaries: [0, 12])
        XCTAssertEqual(ReChordTransitionPlannerSupport.incomingCuePoint(analysis: phrase), 12)

        let downbeats = ReChordTrackAnalysis(downbeats: [0, 1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(ReChordTransitionPlannerSupport.incomingCuePoint(analysis: downbeats), 8)

        let empty = ReChordTrackAnalysis()
        XCTAssertEqual(ReChordTransitionPlannerSupport.incomingCuePoint(analysis: empty), 0)
    }

    func testReChordTransitionPlannerGeneralIncomingCueClampsToLatestDownbeat() {
        let analysis = ReChordTrackAnalysis(
            duration: 180,
            downbeats: [4, 8, 12, 16, 20, 24],
            introEndTime: 20
        )
        XCTAssertEqual(
            ReChordTransitionPlannerSupport.incomingCuePoint(analysis: analysis, latest: 15),
            12
        )
    }



    func testReChordTransitionPlanModelDefaultsAndMillisecondConversion() {
        var plan = ReChordTransitionPlan()
        XCTAssertFalse(plan.shouldStart)
        XCTAssertFalse(plan.markerVisible)
        XCTAssertFalse(plan.blocked)
        XCTAssertEqual(plan.transitionStyle, .equalPower)
        XCTAssertEqual(plan.incomingPlaybackRate, 1)
        XCTAssertEqual(plan.outgoingPlaybackRate, 1)
        XCTAssertEqual(plan.handoffFraction, 0.5)
        XCTAssertEqual(plan.bedPosition, 0.5)
        XCTAssertEqual(plan.fadeMilliseconds, 0)

        plan.fadeSeconds = 2.3456
        XCTAssertEqual(plan.fadeMilliseconds, 2346)
        plan.fadeSeconds = 2.3454
        XCTAssertEqual(plan.fadeMilliseconds, 2345)
    }

    func testReChordTransitionPlanBlockedFactoryPreservesTiming() {
        let plan = ReChordTransitionPlan.blocked(
            reason: "spoken-or-live", transitionStart: 42, transitionEnd: 50
        )
        XCTAssertTrue(plan.blocked)
        XCTAssertEqual(plan.reason, "spoken-or-live")
        XCTAssertEqual(plan.transitionStart, 42)
        XCTAssertEqual(plan.transitionEnd, 50)
        XCTAssertFalse(plan.shouldStart)
    }

    func testReChordTransitionTrackInfoAndWsolaResultModels() {
        let track = ReChordTransitionTrackInfo(
            id: "track-1", durationMilliseconds: 180_000,
            title: "Song", artist: "Artist", album: "Album", albumID: "release-1"
        )
        XCTAssertEqual(track.durationMilliseconds, 180_000)
        XCTAssertEqual(track.albumID, "release-1")

        let refused = ReChordWsolaPlanResult.refused(reason: "tempo")
        XCTAssertEqual(refused, .refused(reason: "tempo"))
        XCTAssertEqual(ReChordCrossfadeMode.smart, .smart)
        XCTAssertEqual(ReChordTransitionStyle.djBlend, .djBlend)
        XCTAssertEqual(ReChordFilterTransitionVariant.echoRide, .echoRide)
    }



    private func makeReChordTestSong(
        _ title: String,
        artist: String = "Artist",
        album: String = "Album",
        filename: String? = nil,
        track: Int = 0,
        disc: Int = 0,
        albumArtist: String = ""
    ) -> Song {
        Song(
            title: title, artist: artist, album: album, genre: "",
            filename: filename ?? title + ".mp3", storedName: UUID().uuidString,
            folder: "", digest: UUID().uuidString, duration: 180,
            bytes: 1, artwork: nil, albumArtist: albumArtist,
            trackNumber: track, discNumber: disc
        )
    }

    func testLocalSongKeepsMissingAlbumArtistTagDistinctFromArtistCredit() {
        let song = makeReChordTestSong("Track", artist: "Artist Without Album Tag")
        XCTAssertEqual(song.albumArtist, "")
        XCTAssertEqual(song.effectiveAlbumArtist, "Artist Without Album Tag")

        let tagged = makeReChordTestSong("Track", artist: "Track Artist", albumArtist: "Album Artist")
        XCTAssertEqual(tagged.albumArtist, "Album Artist")
        XCTAssertEqual(tagged.effectiveAlbumArtist, "Album Artist")
    }

    func testLocalSongRetainsOriginalPickedFilePathSeparatelyFromStoredCopy() {
        let source = "/Volumes/Music/Albums/Record/01 Track.flac"
        let song = Song(title: "Track", artist: "Artist", album: "Record", genre: "",
                        filename: "01 Track.flac", storedName: "stored.flac",
                        folder: "Record", digest: "hash", duration: 10, bytes: 1,
                        artwork: nil, sourcePath: source)
        XCTAssertEqual(song.sourcePath, source)
        XCTAssertEqual(song.url.lastPathComponent, "stored.flac")
    }

    func testReChordAlbumCreditPrefersConsistentExplicitAlbumArtistTags() {
        let tracks = [
            ReChordLocalTrackCredit(artist: "Track One Artist", albumArtist: "Album Artist"),
            ReChordLocalTrackCredit(artist: "Track Two Artist", albumArtist: " album artist ")
        ]
        XCTAssertEqual(ReChordLocalAlbumCredit.resolve(tracks), "Album Artist")
    }

    func testReChordAlbumCreditResolvesCollaborationIntersectionAndCompilation() {
        let soloCollaboration = [
            ReChordLocalTrackCredit(artist: "Bruno Mars", albumArtist: nil),
            ReChordLocalTrackCredit(artist: "Bruno Mars feat. Cardi B", albumArtist: nil)
        ]
        XCTAssertEqual(ReChordLocalAlbumCredit.resolve(soloCollaboration), "Bruno Mars")

        let compilation = [
            ReChordLocalTrackCredit(artist: "Artist One", albumArtist: nil),
            ReChordLocalTrackCredit(artist: "Artist Two", albumArtist: nil)
        ]
        XCTAssertEqual(ReChordLocalAlbumCredit.resolve(compilation), ReChordLocalAlbumCredit.variousArtists)
    }

    func testReChordAlbumCreditNormalizesVariousArtistAliases() {
        XCTAssertEqual(
            ReChordLocalAlbumCredit.resolve([
                ReChordLocalTrackCredit(artist: "Artist One", albumArtist: "V.A.")
            ]),
            ReChordLocalAlbumCredit.variousArtists
        )
    }

    func testReChordSearchMatchesAccentsInEitherDirection() {
        let song = makeReChordTestSong("Beyoncé")
        XCTAssertTrue(song.rechordMatchesSearch("beyonce"))
        XCTAssertTrue(song.rechordMatchesSearch("Beyoncé"))
        XCTAssertTrue(song.rechordMatchesSearch("BEYONCÉ"))
        XCTAssertFalse(song.rechordMatchesSearch("adele"))
        XCTAssertFalse(song.rechordMatchesSearch("   "))
    }

    func testReChordSearchChecksAlbumCreditAndFilename() {
        let song = makeReChordTestSong(
            "Untitled", artist: "Unknown", album: "Night Drive",
            filename: "01 - Midnight.mp3", albumArtist: "The Weeknd"
        )
        XCTAssertTrue(song.rechordMatchesSearch("night drive"))
        XCTAssertTrue(song.rechordMatchesSearch("weeknd"))
        XCTAssertTrue(song.rechordMatchesSearch("midnight"))
        XCTAssertTrue(song.rechordMatchesSearch("week"))
    }

    func testReChordAlbumOrderingUsesDiscTrackFilenameAndTitle() {
        let discTwo = makeReChordTestSong("Second disc first", filename: "02.mp3", track: 1, disc: 2)
        let trackTwo = makeReChordTestSong("Track ten", filename: "10.mp3", track: 10, disc: 1)
        let trackOne = makeReChordTestSong("Track two", filename: "2.mp3", track: 2, disc: 1)
        let untagged = makeReChordTestSong("No tags", filename: "01.mp3")
        let sorted = ReChordLocalGroupSongOrdering.sortedForAlbum([untagged, discTwo, trackTwo, trackOne])
        XCTAssertEqual(sorted.map(\.title), ["Track two", "Track ten", "Second disc first", "No tags"])
    }

    func testReChordAlbumOrderingFallsBackToNaturalFilenameAndIsStableForTies() {
        let ten = makeReChordTestSong("Ten", filename: "10.mp3")
        let two = makeReChordTestSong("Two", filename: "2.mp3")
        let sameA = makeReChordTestSong("Same", filename: "03.mp3")
        let sameB = makeReChordTestSong("Same", filename: "03.mp3")
        let sorted = ReChordLocalGroupSongOrdering.sortedForAlbum([ten, sameA, two, sameB])
        XCTAssertEqual(sorted.map(\.title), ["Two", "Same", "Same", "Ten"])
        XCTAssertEqual(sorted[1].id, sameA.id)
        XCTAssertEqual(sorted[2].id, sameB.id)
    }

    func testReChordUseTrackTagsRequiresOneAlbumAndAtLeastOneTrackNumber() {
        let first = makeReChordTestSong("One", album: "  Album ", track: 1)
        let second = makeReChordTestSong("Two", album: "album")
        XCTAssertTrue(ReChordLocalGroupSongOrdering.useTrackTags([first, second]))
        XCTAssertTrue(ReChordLocalGroupSongOrdering.useTrackTags([first]))
        let otherAlbum = makeReChordTestSong("Other", album: "Different", track: 2)
        XCTAssertFalse(ReChordLocalGroupSongOrdering.useTrackTags([first, otherAlbum]))
        XCTAssertFalse(ReChordLocalGroupSongOrdering.useTrackTags([]))
    }



    func testReChordReleaseIdentityKeepsSingleAlbumArtistAndVariousTogether() {
        let a = UUID(), b = UUID(), c = UUID()
        let keys = ReChordLocalReleaseIdentity.releaseKeys(for: [
            ReChordReleaseIdentityInput(songID: a, albumTitle: "Greatest Hits", albumRoot: "/Music/Compilations", albumArtist: "Queen"),
            ReChordReleaseIdentityInput(songID: b, albumTitle: " greatest hits ", albumRoot: "/Music/Compilations", albumArtist: nil),
            ReChordReleaseIdentityInput(songID: c, albumTitle: "Greatest Hits", albumRoot: "/Music/Compilations", albumArtist: "Various Artists")
        ])
        XCTAssertEqual(keys[a], keys[b])
        XCTAssertEqual(keys[b], keys[c])
    }

    func testReChordReleaseIdentitySplitsOnlyWhenMultipleExplicitArtistsExist() {
        let queen = UUID(), bonJovi = UUID(), unknown = UUID()
        let keys = ReChordLocalReleaseIdentity.releaseKeys(for: [
            ReChordReleaseIdentityInput(songID: queen, albumTitle: "Greatest Hits", albumRoot: "/Music/Mix", albumArtist: "Queen"),
            ReChordReleaseIdentityInput(songID: bonJovi, albumTitle: "Greatest Hits", albumRoot: "/Music/Mix", albumArtist: "Bon Jovi"),
            ReChordReleaseIdentityInput(songID: unknown, albumTitle: "Greatest Hits", albumRoot: "/Music/Mix", albumArtist: nil)
        ])
        XCTAssertNotEqual(keys[queen], keys[bonJovi])
        XCTAssertNotEqual(keys[unknown], keys[bonJovi])
        XCTAssertNotEqual(keys[unknown], keys[queen])
    }

    func testReChordReleaseIdentitySeparatesDifferentRootsAndUntaggedAlbums() {
        let first = UUID(), second = UUID(), untagged = UUID()
        let keys = ReChordLocalReleaseIdentity.releaseKeys(for: [
            ReChordReleaseIdentityInput(songID: first, albumTitle: "Album", albumRoot: "/Music/A", albumArtist: "Artist"),
            ReChordReleaseIdentityInput(songID: second, albumTitle: "Album", albumRoot: "/Music/B", albumArtist: "Artist"),
            ReChordReleaseIdentityInput(songID: untagged, albumTitle: " ", albumRoot: "/Music/A", albumArtist: nil)
        ])
        XCTAssertNotEqual(keys[first], keys[second])
        XCTAssertEqual(keys[untagged], "untagged")
    }



    func testReChordLocalHubCountsDeduplicateAlbumsAndAlbumArtists() {
        let songs = [
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "Album", albumRoot: "/Music/A", artist: "Artist", albumArtist: nil),
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: " album ", albumRoot: "/Music/A", artist: "Artist", albumArtist: nil),
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "Other", albumRoot: "/Music/B", artist: "Other Artist", albumArtist: nil),
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: nil, albumRoot: "/Music/A", artist: "Solo", albumArtist: nil)
        ]
        let counts = ReChordLocalHubCounts.counts(for: songs)
        XCTAssertEqual(counts.albums, 2)
        XCTAssertEqual(counts.albumArtists, 3)
    }

    func testReChordLocalHubCountsSplitSameNamedReleasesByMultipleExplicitArtists() {
        let songs = [
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "Greatest Hits", albumRoot: "/Music", artist: "Queen", albumArtist: "Queen"),
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "Greatest Hits", albumRoot: "/Music", artist: "Bon Jovi", albumArtist: "Bon Jovi")
        ]
        let counts = ReChordLocalHubCounts.counts(for: songs)
        XCTAssertEqual(counts.albums, 2)
        XCTAssertEqual(counts.albumArtists, 2)
    }

    func testReChordLocalHubCountsVariousArtistsCompilation() {
        let songs = [
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "Compilation", albumRoot: "/Music", artist: "Artist One", albumArtist: "Various Artists"),
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "Compilation", albumRoot: "/Music", artist: "Artist Two", albumArtist: "Various Artists")
        ]
        let counts = ReChordLocalHubCounts.counts(for: songs)
        XCTAssertEqual(counts.albums, 1)
        XCTAssertEqual(counts.albumArtists, 1)
    }

    func testReChordLocalHubCountsPreserveExplicitAtomicAlbumArtistNames() {
        let songs = [
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "First Album", albumRoot: "/Music/A", artist: "Tyler, The Creator", albumArtist: "Tyler, The Creator"),
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "First Album", albumRoot: "/Music/A", artist: "Tyler, The Creator, Kali Uchis", albumArtist: nil),
            ReChordLocalHubCountInput(songID: UUID(), albumTitle: "Second Album", albumRoot: "/Music/B", artist: "Tyler", albumArtist: nil)
        ]
        let counts = ReChordLocalHubCounts.counts(for: songs)
        XCTAssertEqual(counts.albums, 2)
        XCTAssertEqual(counts.albumArtists, 2)
    }

    func testReChordLocalHubCountsEmptyLibrary() {
        let counts = ReChordLocalHubCounts.counts(for: [])
        XCTAssertEqual(counts.albums, 0)
        XCTAssertEqual(counts.albumArtists, 0)
    }


}
