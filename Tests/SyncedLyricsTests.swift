import XCTest
@testable import MusichartCore

final class SyncedLyricsTests: XCTestCase {
    func testEnhancedLRCHighlightsWordsAtTheirOwnTimestamps() throws {
        let lyrics = try XCTUnwrap(SyncedLyrics(lrc: """
        [00:01.00]<00:01.15>Una <00:01.70>luz <00:02.30>gira
        [00:04.00]<00:04.20>Ahora
        """))

        XCTAssertFalse(lyrics.estimatesWordTiming)
        XCTAssertEqual(lyrics.frame(at: 1.10, duration: 7), .init(line: 0, word: nil))
        XCTAssertEqual(lyrics.frame(at: 1.40, duration: 7), .init(line: 0, word: 0))
        XCTAssertEqual(lyrics.frame(at: 1.85, duration: 7), .init(line: 0, word: 1))
        XCTAssertEqual(lyrics.frame(at: 2.40, duration: 7), .init(line: 0, word: 2))
        XCTAssertEqual(lyrics.frame(at: 4.30, duration: 7), .init(line: 1, word: 0))
    }

    func testLineTimingInterpolatesBetweenCuesAndSupportsSeeking() throws {
        let lyrics = try XCTUnwrap(SyncedLyrics(lrc: """
        [ar:Demo]
        [00:10.00][00:02.00]Queda una luz
        [00:06.00]En el mar
        """))

        XCTAssertTrue(lyrics.estimatesWordTiming)
        XCTAssertEqual(lyrics.lines.map(\.start), [2, 6, 10])
        XCTAssertEqual(lyrics.frame(at: 7.50, duration: 14), .init(line: 1, word: 1))
        XCTAssertEqual(lyrics.frame(at: 1.0, duration: 14), .init(line: 0, word: nil))
        XCTAssertEqual(lyrics.frame(at: 13.50, duration: 14), .init(line: 2, word: 2))
    }

    func testOffsetAndEmptyCues() throws {
        let lyrics = try XCTUnwrap(SyncedLyrics(lrc: """
        [offset:+250]
        [00:01.20]
        [00:02.00]<00:02.10>Sol
        """))
        XCTAssertEqual(lyrics.lines.count, 1)
        XCTAssertEqual(lyrics.lines[0].start, 2.25, accuracy: 0.001)
        XCTAssertEqual(lyrics.frame(at: 2.34, duration: 5), .init(line: 0, word: nil))
        XCTAssertEqual(lyrics.frame(at: 2.36, duration: 5), .init(line: 0, word: 0))
        XCTAssertNil(SyncedLyrics(lrc: "Una línea sin marcas de tiempo."))
    }
}
