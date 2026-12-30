import XCTest
@testable import MusichartCore

final class PlaybackQueueTests: XCTestCase {
    private func item(_ id: String) -> PlaybackItem {
        PlaybackItem(
            track: Track(id: id, title: id, artist: "Prueba"),
            url: URL(fileURLWithPath: "/tmp/\(id).mp3")
        )
    }

    func testAdvancingAndRepeatingKeepPlaylistOrder() {
        var queue = PlaybackQueue()
        queue.load([item("a"), item("b"), item("b"), item("c")], startingAt: "b")
        XCTAssertEqual(queue.items.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(queue.current?.id, "b")
        queue.repeatMode = .one
        XCTAssertEqual(queue.advance(automatic: true)?.id, "b")
        XCTAssertEqual(queue.advance(automatic: false)?.id, "c")
        XCTAssertNil(queue.advance(automatic: false))
        queue.repeatMode = .all
        XCTAssertEqual(queue.advance(automatic: true)?.id, "a")
        XCTAssertEqual(queue.previous()?.id, "c")
    }

    func testShuffleRetainsCurrentAndRestoresOriginalOrder() {
        var queue = PlaybackQueue()
        queue.load([item("a"), item("b"), item("c"), item("d")], startingAt: "b")
        queue.toggleShuffle()
        XCTAssertEqual(queue.current?.id, "b")
        XCTAssertEqual(Array(queue.items.prefix(2)).map(\.id), ["a", "b"])
        XCTAssertEqual(Set(queue.items.suffix(2).map(\.id)), ["c", "d"])
        queue.toggleShuffle()
        XCTAssertEqual(queue.items.map(\.id), ["a", "b", "c", "d"])
        XCTAssertEqual(queue.current?.id, "b")
    }
}
