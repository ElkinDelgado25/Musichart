import XCTest
@testable import MusichartCore

final class SongFileTests: XCTestCase {
    private func be(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).bigEndian) { Data($0) } }
    private func box(_ name: String, _ body: Data...) -> Data {
        let content = body.reduce(into: Data()) { $0.append($1) }
        return be(8 + content.count) + Data(name.utf8) + content
    }

    /// Dos fragmentos: uno con tamaños propios por muestra y otro con los valores por defecto.
    private func fragmented() -> Data {
        let stbl = box("stbl", box("stsd", be(0), be(1), Data("codec".utf8)))
        let mdia = box("mdia", box("mdhd", be(0), be(0), be(0), be(44100), be(0), be(0)), box("minf", stbl))
        let moov = box("moov", box("trak", mdia), box("mvex", box("trex", be(0), be(1), be(1), be(1024), be(2), be(0))))
        func fragment(_ trun: (Int) -> Data, _ audio: String) -> Data {
            let size = box("moof", box("traf", box("tfhd", be(0x20000), be(1)), trun(0))).count
            return box("moof", box("traf", box("tfhd", be(0x20000), be(1)), trun(size + 8))) + box("mdat", Data(audio.utf8))
        }
        return box("ftyp", Data("dash".utf8)) + moov
            + fragment({ self.box("trun", self.be(0x201), self.be(3), self.be($0), self.be(1), self.be(2), self.be(3)) }, "aBBccc")
            + fragment({ self.box("trun", self.be(0x1), self.be(2), self.be($0)) }, "DDee")
    }

    func testRewritesFragmentsAsPlainFile() throws {
        let cover = Data([0xFF, 0xD8, 0xFF, 1, 2, 3])
        let file = try SongFile.make(from: fragmented(), tags: .init(title: "Canción", artist: "Voz", album: "Disco", trackNumber: 3, trackCount: 9, cover: cover))
        XCTAssertNil(file.range(of: Data("moof".utf8)))
        XCTAssertTrue(file.suffix(18).elementsEqual(be(18) + Data("mdat".utf8) + Data("aBBcccDDee".utf8)))
        for piece in [Data("Canción".utf8), Data("Voz".utf8), Data("Disco".utf8), cover, Data([0, 0, 0, 3, 0, 9, 0, 0]), Data("codec".utf8)] {
            XCTAssertNotNil(file.range(of: piece))
        }
        // stco debe apuntar exactamente al audio de cada fragmento.
        let stco = try XCTUnwrap(file.range(of: Data("stco".utf8))).upperBound
        let offsets = [8, 12].map { at in file[(stco + at)..<(stco + at + 4)].reduce(0) { $0 << 8 | Int($1) } }
        XCTAssertEqual(file[offsets[0]], UInt8(ascii: "a"))
        XCTAssertEqual(file[offsets[1]], UInt8(ascii: "D"))
    }

    func testRejectsDamagedAudio() {
        for data in [Data(), Data("no es audio".utf8), fragmented().prefix(150), fragmented().dropLast(3)] {
            XCTAssertThrowsError(try SongFile.make(from: Data(data), tags: .init(title: "", artist: "")))
        }
    }

    func testClock() {
        XCTAssertEqual(Catalog.seconds("3:55"), 235)
        XCTAssertEqual(Catalog.seconds("1:01:03"), 3663)
        XCTAssertNil(Catalog.seconds("65 M"))
    }
}
