import XCTest
@testable import MusichartCore

final class NamesTests: XCTestCase {
    private func file(_ title: String, _ artist: String) -> String {
        Names.file(for: Track(id: "x", title: title, artist: artist))
    }

    func testTitles() {
        XCTAssertEqual(Names.title("Canción (Official Music Video)"), "Canción")
        XCTAssertEqual(Names.title("Canción (Video Oficial) - Artista"), "Canción - Artista")
        XCTAssertEqual(Names.title("Canción [Vídeo Oficial] [4K]"), "Canción")
        XCTAssertEqual(Names.title("Canción (feat. Otra) (Live)"), "Canción (feat. Otra) (Live)")
        XCTAssertEqual(Names.title("(Audio)"), "(Audio)")
        XCTAssertEqual(Names.artist("Artista - Topic"), "Artista")
    }

    func testFiles() {
        XCTAssertEqual(file("Canción", "Artista"), "Artista - Canción")
        XCTAssertEqual(file("Artista - Canción", "Sello"), "Artista - Canción")
        XCTAssertEqual(Names.safe("AC/DC: ¿Qué? <Live>*"), "AC - DC - ¿Qué Live")
        XCTAssertEqual(Names.safe("CON"), "_CON")
        XCTAssertEqual(Names.safe("Fin..."), "Fin")
        XCTAssertEqual(Names.safe("???"), "Sin título")
        XCTAssertLessThanOrEqual(Names.safe(String(repeating: "🎵", count: 400)).utf8.count, 200)
    }

    func testCovers() {
        var track = Track(id: "aqz-KE-bpKQ", title: "T", artist: "A", cover: URL(string: "https://yt3.googleusercontent.com/abc=w120-h120-l90-rj"))
        XCTAssertEqual(CoverSource.full(for: track).first?.absoluteString, "https://yt3.googleusercontent.com/abc=w3000-h3000-l95-rj")
        track.cover = URL(string: "https://i.ytimg.com/vi/aqz-KE-bpKQ/hqdefault.jpg?sqp=1")
        XCTAssertEqual(CoverSource.full(for: track).first?.absoluteString, "https://i.ytimg.com/vi/aqz-KE-bpKQ/maxresdefault.jpg")
    }
}
