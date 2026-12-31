import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

actor LyricsLibrary {
    enum Problem: LocalizedError {
        case missing
        case invalidFile
        case busy
        case server

        var errorDescription: String? {
            switch self {
            case .missing: "Letra sincronizada no disponible para esta canción."
            case .invalidFile: "Elige un archivo LRC con marcas de tiempo."
            case .busy: "El servicio de letras está ocupado. Intenta de nuevo más tarde."
            case .server: "No se pudo descargar la letra. Revisa tu conexión."
            }
        }
    }

    private struct Result: Decodable {
        let trackName: String
        let artistName: String
        let albumName: String?
        let duration: Double
        let syncedLyrics: String?
    }

    static let shared = LyricsLibrary()
    private let directory: URL
    private let session: URLSession

    init(directory: URL? = nil, session: URLSession = .shared) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.directory = directory ?? support.appendingPathComponent("Letras", isDirectory: true)
        self.session = session
    }

    func lyrics(for track: Track, duration: TimeInterval) async throws -> SyncedLyrics {
        if let lyrics = cached(for: track.id) { return lyrics }

        let title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw Problem.missing }

        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "lrclib.net"
        endpoint.path = "/api/search"
        endpoint.queryItems = [URLQueryItem(name: "track_name", value: title)]
        if !artist.isEmpty { endpoint.queryItems?.append(URLQueryItem(name: "artist_name", value: artist)) }
        guard let url = endpoint.url else { throw Problem.server }

        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("Musichart/1.3 (https://github.com/ElkinDelgado25/Musichart)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else { throw Problem.server }
        if http.statusCode == 429 { throw Problem.busy }
        if http.statusCode == 404 { throw Problem.missing }
        guard http.statusCode == 200 else { throw Problem.server }

        let length = duration.isFinite && duration > 0 ? duration : Double(track.duration ?? 0)
        let album = Self.normalized(track.album ?? "")
        let name = Self.normalized(title)
        let performer = Self.normalized(artist)
        let results = try JSONDecoder().decode([Result].self, from: data)
        let candidates = results.filter { result in
            Self.normalized(result.trackName) == name
                && (performer.isEmpty || Self.normalized(result.artistName) == performer)
                && (length <= 0 || abs(result.duration - length) <= 5)
                && result.syncedLyrics?.isEmpty == false
        }
        let sorted = candidates.sorted { left, right in
            let leftAlbum = !album.isEmpty && Self.normalized(left.albumName ?? "") == album
            let rightAlbum = !album.isEmpty && Self.normalized(right.albumName ?? "") == album
            if leftAlbum != rightAlbum { return leftAlbum }
            return length > 0 && abs(left.duration - length) < abs(right.duration - length)
        }
        if performer.isEmpty && candidates.count != 1 { throw Problem.missing }

        try Task.checkCancellation()
        if let lyrics = cached(for: track.id) { return lyrics }
        for result in sorted {
            if let lrc = result.syncedLyrics, let lyrics = SyncedLyrics(lrc: lrc) {
                try save(lrc, for: track.id)
                return lyrics
            }
        }
        throw Problem.missing
    }

    func importLRC(_ data: Data, for id: String) throws -> SyncedLyrics {
        guard data.count <= 512_000,
              let lrc = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16),
              let lyrics = SyncedLyrics(lrc: lrc) else { throw Problem.invalidFile }
        try save(lrc, for: id)
        return lyrics
    }

    private func cached(for id: String) -> SyncedLyrics? {
        (try? String(contentsOf: file(for: id), encoding: .utf8)).flatMap(SyncedLyrics.init(lrc:))
    }

    private func save(_ lrc: String, for id: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(lrc.utf8).write(to: file(for: id), options: .atomic)
    }

    private func file(for id: String) -> URL {
        let name = Data(id.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return directory.appendingPathComponent(name).appendingPathExtension("lrc")
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }
}
