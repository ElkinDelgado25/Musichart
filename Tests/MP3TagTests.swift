import XCTest
@testable import MusichartCore

final class MP3TagTests: XCTestCase {
    func testID3StoresUnicodeTrackNumberAndCover() throws {
        let cover = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data(repeating: 0, count: 180)
        let tag = MP3Tag.make(.init(
            title: "Canción de prueba",
            artist: "Música",
            album: "Álbum",
            trackNumber: 2,
            trackCount: 7,
            cover: cover
        ))
        XCTAssertEqual(Data(tag.prefix(6)), Data([0x49, 0x44, 0x33, 3, 0, 0]))
        XCTAssertEqual(tag[6..<10].reduce(0) { ($0 << 7) | Int($1) }, tag.count - 10)

        var frames: [String: Data] = [:]
        var offset = 10
        while offset + 10 <= tag.count {
            let name = String(decoding: tag[offset..<(offset + 4)], as: UTF8.self)
            let size = tag[(offset + 4)..<(offset + 8)].reduce(0) { ($0 << 8) | Int($1) }
            let start = offset + 10
            let end = start + size
            guard end <= tag.count else {
                XCTFail("Invalid ID3 frame size")
                return
            }
            frames[name] = tag.subdata(in: start..<end)
            offset = end
        }
        XCTAssertEqual(offset, tag.count)

        for (key, expected) in [
            "TIT2": "Canción de prueba", "TPE1": "Música", "TALB": "Álbum", "TPE2": "Música", "TRCK": "2/7",
        ] {
            let frame = try XCTUnwrap(frames[key])
            XCTAssertEqual(Data(frame.prefix(3)), Data([1, 0xFF, 0xFE]))
            XCTAssertEqual(String(data: frame.dropFirst(3), encoding: .utf16LittleEndian), expected)
        }
        let artwork = try XCTUnwrap(frames["APIC"])
        XCTAssertEqual(artwork, Data([0]) + Data("image/png".utf8) + Data([0, 3, 0]) + cover)
    }
}
