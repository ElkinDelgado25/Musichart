import XCTest
@testable import MusichartCore

final class SourceTests: XCTestCase {
    private let list = "PLabcdefghijklmnop"
    private let video = "aqz-KE-bpKQ"

    func testPlaylists() throws {
        for link in [
            "https://music.youtube.com/playlist?list=\(list)&si=xyz",
            "https://www.youtube.com/watch?v=\(video)&list=\(list)&index=3",
            "youtube.com/playlist?list=\(list)", list,
            "Mira esto https://www.youtube.com/playlist?list=\(list) está buena",
            "https://music.youtube.com/browse/VL\(list)",
            "Te comparto esta playlist (https://music.youtube.com/playlist?list=\(list)).",
        ] {
            XCTAssertEqual(try Source.read(link), .open(.playlist(list)), link)
        }
    }

    func testOtherLinks() throws {
        for link in ["https://youtu.be/\(video)?si=1", "https://www.youtube.com/shorts/\(video)", "https://music.youtube.com/watch?v=\(video)"] {
            XCTAssertEqual(try Source.read(link), .open(.song(video)), link)
        }
        XCTAssertEqual(try Source.read("https://music.youtube.com/browse/MPREb_abc123"), .open(.album("MPREb_abc123")))
        XCTAssertEqual(try Source.read("https://www.youtube.com/watch?v=\(video)&list=RD\(video)"), .open(.mix(id: "RD\(video)", seed: video)))
        XCTAssertEqual(try Source.read("https://music.youtube.com/playlist?list=RDCLAK5uy_abcdefghij"), .open(.playlist("RDCLAK5uy_abcdefghij")))
    }

    func testSearchAndErrors() throws {
        XCTAssertNil(try Source.read("  "))
        XCTAssertEqual(try Source.read("bach cello suite"), .search("bach cello suite"))
        XCTAssertEqual(try Source.read("https://music.youtube.com/search?q=hola+mundo"), .search("hola mundo"))
        let failures: [(String, MusichartError)] = [
            ("https://open.spotify.com/playlist/123", .notYouTube),
            ("https://youtube.com.malo.com/playlist?list=\(list)", .notYouTube),
            ("https://www.youtube.com/playlist?list=LL", .personalList),
            ("https://www.youtube.com/@artista", .unsupportedLink),
        ]
        for (link, expected) in failures {
            XCTAssertThrowsError(try Source.read(link), link) { XCTAssertEqual($0 as? MusichartError, expected) }
        }
    }
}
