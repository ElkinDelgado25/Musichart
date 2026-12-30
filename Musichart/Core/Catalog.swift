import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Lee playlists, álbumes, mixes y búsquedas desde YouTube Music, que a diferencia de YouTube
/// entrega artista, álbum y portada cuadrada por separado.
struct Catalog: Sendable {
    struct Page: Sendable {
        var info: CollectionInfo?
        var tracks: [Track]
    }

    private static let songsOnly = "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D"
    private static let maxPages = 60
    private let requestData: @Sendable (URLRequest) async throws -> Data

    init(requestData: @escaping @Sendable (URLRequest) async throws -> Data = { request in
        try await Network.data(for: request).0
    }) {
        self.requestData = requestData
    }

    // MARK: Abrir

    func pages(of source: Source) -> AsyncThrowingStream<Page, Error> {
        AsyncThrowingStream { continuation in
            let work = Task {
                do {
                    switch source {
                    case .playlist(let id):
                        try await playlist(id) { continuation.yield($0) }
                    case .album(let id):
                        continuation.yield(try await album(id))
                    case .mix(let id, let seed):
                        continuation.yield(try await mix(id, seed: seed))
                    case .song(let id):
                        let track = try await song(id)
                        continuation.yield(Page(
                            info: CollectionInfo(title: track.title, author: track.artist, cover: track.cover),
                            tracks: [track]
                        ))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    func search(_ query: String) async throws -> [Track] {
        let answer = try await ask("search", ["query": query, "params": Self.songsOnly])
        let tracks = unique(answer.all("musicResponsiveListItemRenderer").compactMap(Self.row))
        guard !tracks.isEmpty else { throw MusichartError.emptySearch }
        return tracks
    }

    private func playlist(_ id: String, yield: (Page) -> Void) async throws {
        var answer = try await ask("browse", ["browseId": "VL\(id)"])
        var info = Self.header(answer)
        var seen = Set<String>()
        var requestedPages = Set<String>()
        var album: String?
        let isAlbum = id.hasPrefix("OLAK5uy_")

        for number in 1...Self.maxPages {
            info = info ?? Self.header(answer)
            let previousCount = seen.count
            var tracks = answer.all("musicResponsiveListItemRenderer").compactMap(Self.row)
            tracks = tracks.filter { seen.insert($0.id).inserted }
            if previousCount == 0, let first = tracks.first {
                if isAlbum {
                    album = first.album ?? info?.title
                    if album == nil { album = try? await song(first.id).album }
                    info = CollectionInfo(title: album ?? first.title, author: first.artist, cover: info?.cover ?? first.cover)
                }
                info = info ?? CollectionInfo(title: "Playlist de YouTube Music", author: "", cover: first.cover)
                if info?.cover == nil { info?.cover = first.cover }
            }
            if isAlbum {
                for index in tracks.indices {
                    tracks[index].album = album ?? tracks[index].album
                    tracks[index].trackNumber = previousCount + index + 1
                }
            }
            if !tracks.isEmpty { yield(Page(info: info, tracks: tracks)) }

            guard let next = Self.continuation(in: answer) else {
                if seen.isEmpty { throw MusichartError.notFound }
                return
            }
            guard number < Self.maxPages, requestedPages.insert(next).inserted else {
                throw MusichartError.incompletePlaylist
            }
            try Task.checkCancellation()
            answer = try await ask("browse", ["continuation": next])
        }
    }

    private static func continuation(in answer: JSON) -> String? {
        let item = answer.all("continuationItemRenderer").lazy.compactMap { $0.first("token").string }.first
        return item ?? answer.all("nextContinuationData").lazy.compactMap { $0["continuation"].string }.first
    }

    private func album(_ id: String) async throws -> Page {
        let answer = try await ask("browse", ["browseId": id])
        guard let info = Self.header(answer) else { throw MusichartError.notFound }
        var tracks = unique(answer.all("musicResponsiveListItemRenderer").compactMap(Self.row))
        guard !tracks.isEmpty else { throw MusichartError.notFound }
        for index in tracks.indices {
            tracks[index].album = info.title
            tracks[index].trackNumber = index + 1
            tracks[index].trackCount = tracks.count
            tracks[index].cover = info.cover
            if tracks[index].artist.isEmpty { tracks[index].artist = info.author }
        }
        return Page(info: info, tracks: tracks)
    }

    private func mix(_ id: String, seed: String) async throws -> Page {
        let answer = try await ask("next", ["videoId": seed, "playlistId": id])
        let tracks = unique(answer.all("playlistPanelVideoRenderer").compactMap(Self.panel))
        guard let first = tracks.first else { throw MusichartError.notFound }
        return Page(info: CollectionInfo(title: "Mix de \(first.title)", author: "", cover: first.cover), tracks: tracks)
    }

    func song(_ id: String) async throws -> Track {
        let answer = try await ask("next", ["videoId": id])
        let tracks = answer.all("playlistPanelVideoRenderer").compactMap(Self.panel)
        guard let track = tracks.first(where: { $0.id == id }) else { throw MusichartError.notFound }
        return track
    }

    private func unique(_ tracks: [Track]) -> [Track] {
        var seen = Set<String>()
        return tracks.filter { seen.insert($0.id).inserted }
    }

    // MARK: Interpretar

    static func header(_ answer: JSON) -> CollectionInfo? {
        let responsive = answer.first("musicResponsiveHeaderRenderer")
        let header = responsive.exists ? responsive : answer.first("musicDetailHeaderRenderer")
        let title = header["title"].text
        guard !title.isEmpty else { return nil }
        var author = header["straplineTextOne"].text
        if author.isEmpty { author = header["facepile"]["avatarStackViewModel"]["text"].text }
        return CollectionInfo(title: title, author: author, cover: largest(in: header["thumbnail"]))
    }

    static func row(_ item: JSON) -> Track? {
        let columns = item["flexColumns"].array.map {
            $0["musicResponsiveListItemFlexColumnRenderer"]["text"]["runs"].array
        }
        // Las canciones retiradas siguen en la lista, pero sin video que reproducir.
        guard let name = columns.first,
              let id = item["playlistItemData"]["videoId"].string
                ?? name.first?["navigationEndpoint"]["watchEndpoint"]["videoId"].string
        else { return nil }
        let details = columns.dropFirst().flatMap { $0 }
        let length = item["fixedColumns"][0]["musicResponsiveListItemFixedColumnRenderer"]["text"].text
        return Track(
            id: id,
            title: Names.title(name.compactMap { $0["text"].string }.joined()),
            artist: artist(columns.count > 1 ? columns[1] : []),
            album: album(details),
            duration: seconds(length) ?? details.lazy.compactMap { seconds($0["text"].string ?? "") }.first,
            cover: largest(in: item["thumbnail"])
        )
    }

    static func panel(_ item: JSON) -> Track? {
        guard let id = item["videoId"].string else { return nil }
        let byline = item["longBylineText"]["runs"].array
        return Track(
            id: id,
            title: Names.title(item["title"].text),
            artist: artist(byline),
            album: album(byline),
            duration: seconds(item["lengthText"].text),
            cover: largest(in: item["thumbnail"])
        )
    }

    private static func kind(_ run: JSON) -> String {
        let configs = run["navigationEndpoint"]["browseEndpoint"]["browseEndpointContextSupportedConfigs"]
        return configs["browseEndpointContextMusicConfig"]["pageType"].string ?? ""
    }

    private static func artist(_ runs: [JSON]) -> String {
        let linked = runs.filter { kind($0).contains("ARTIST") || kind($0).contains("USER_CHANNEL") }
        if !linked.isEmpty {
            return linked.compactMap { $0["text"].string }.map(Names.artist).joined(separator: ", ")
        }
        let plain = runs.compactMap { $0["text"].string }.joined()
        return Names.artist(plain.components(separatedBy: " • ").first ?? "")
    }

    private static func album(_ runs: [JSON]) -> String? {
        runs.first { kind($0).contains("ALBUM") }?["text"].string
    }

    private static func largest(in thumbnail: JSON) -> URL? {
        let options = thumbnail["thumbnails"].exists ? thumbnail["thumbnails"] : thumbnail.first("thumbnails")
        return options.array.last?["url"].string.flatMap(URL.init(string:))
    }

    static func seconds(_ clock: String) -> Int? {
        guard clock.matches("^[0-9]+(:[0-9]{2})+$") else { return nil }
        return clock.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
    }

    // MARK: Red

    private func ask(_ endpoint: String, _ body: [String: Any]) async throws -> JSON {
        var request = URLRequest(url: URL(string: "https://music.youtube.com/youtubei/v1/\(endpoint)?prettyPrint=false")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue(
            // La versión de escritorio enlaza artistas y álbum por separado; la móvil los une en un texto.
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        var payload = body
        payload["context"] = ["client": ["clientName": "WEB_REMIX", "clientVersion": "1.20261201.01.00", "hl": "es"]]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return try JSON(data: await requestData(request))
    }
}
