import XCTest
import SwiftData
@testable import VoxtronaIOS

final class PlayerTests: XCTestCase {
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
}
