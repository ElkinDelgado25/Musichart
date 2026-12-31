import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import MusichartCore

private final class LyricsResponse: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "lrclib.net" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              url.path == "/api/search",
              let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              query.contains(URLQueryItem(name: "track_name", value: "Farol de prueba")),
              query.contains(URLQueryItem(name: "artist_name", value: "Artista de prueba")),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let body = #"""
        [
          {"trackName":"Farol de prueba","artistName":"Artista distinto","albumName":"","duration":185,"syncedLyrics":"[00:01]Otro tema"},
          {"trackName":"Farol de prueba","artistName":"Artista de prueba","albumName":"","duration":221,"syncedLyrics":"[00:01]Otra versión"},
          {"trackName":"Farol de prueba","artistName":"Artista de prueba","albumName":"Demo","duration":185,"syncedLyrics":"[00:01]<00:01.10>Farol <00:01.80>encendido"}
        ]
        """#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class LyricsLibraryTests: XCTestCase {
    func testMatchesRecordingAndUsesTheDownloadedCopyOffline() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LyricsResponse.self]
        let session = URLSession(configuration: config)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            session.invalidateAndCancel()
            try? FileManager.default.removeItem(at: folder)
        }

        let track = Track(id: "demo/1", title: "Farol de prueba", artist: "Artista de prueba", album: "Demo",
                          duration: 185, cover: nil, trackNumber: nil, trackCount: nil)
        let remote = LyricsLibrary(directory: folder, session: session)
        let downloaded = try await remote.lyrics(for: track, duration: 184.6)
        XCTAssertEqual(downloaded.lines.first?.text, "Farol encendido")
        XCTAssertEqual(downloaded.frame(at: 1.85, duration: 184.6).word, 1)

        session.invalidateAndCancel()
        let offline = LyricsLibrary(directory: folder, session: session)
        let cached = try await offline.lyrics(for: track, duration: 184.6)
        XCTAssertEqual(cached, downloaded)
    }
}
