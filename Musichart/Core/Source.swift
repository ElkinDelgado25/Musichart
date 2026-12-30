import Foundation

/// Lo que se puede abrir a partir de un enlace.
enum Source: Hashable, Codable, Sendable {
    case playlist(String)
    case album(String)
    case mix(id: String, seed: String)
    case song(String)

    /// Un enlace se abre; cualquier otro texto se busca.
    enum Entry: Equatable {
        case open(Source)
        case search(String)
    }

    private static let hosts: Set<String> = [
        "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com", "youtu.be",
    ]

    static func read(_ raw: String) throws -> Entry? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.matches("^(PL|OLAK5uy_|RDCLAK5uy_|UU|FL|RD)[A-Za-z0-9_-]{10,}$") {
            return .open(try list(text, seed: nil))
        }
        guard let link = link(in: text) else { return .search(text) }
        return try open(link)
    }

    private static func link(in text: String) -> URLComponents? {
        if let range = text.range(of: "https?://[^\\s]+", options: [.regularExpression, .caseInsensitive]) {
            let punctuation = CharacterSet(charactersIn: ".,)]}»”\"'")
            return URLComponents(string: String(text[range]).trimmingCharacters(in: punctuation))
        }
        guard text.matches("^((www|m|music)\\.)?(youtube\\.com|youtu\\.be)/") else { return nil }
        return URLComponents(string: "https://\(text)")
    }

    private static func open(_ link: URLComponents) throws -> Entry {
        let host = link.host?.lowercased() ?? ""
        guard hosts.contains(host) else { throw MusichartError.notYouTube }
        let query = Dictionary(
            (link.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { first, _ in first }
        )
        let path = link.path.split(separator: "/").map(String.init)

        var video = query["v"]
        if host == "youtu.be" {
            video = path.first
        } else if path.count > 1, ["shorts", "live", "embed"].contains(path[0]) {
            video = path[1]
        }
        if let id = video, !isVideo(id) { video = nil }

        if let id = query["list"], id.matches("^[A-Za-z0-9_-]+$") {
            return .open(try list(id, seed: video))
        }
        if let video { return .open(.song(video)) }
        if path.count > 1, path[0] == "browse", path[1].matches("^[A-Za-z0-9_-]+$") {
            if path[1].hasPrefix("MPREb_") { return .open(.album(path[1])) }
            if path[1].hasPrefix("VL") { return .open(try list(String(path[1].dropFirst(2)), seed: nil)) }
        }
        if let words = query["search_query"] ?? query["q"], !words.isEmpty,
           ["results", "search"].contains(path.first ?? "") {
            return .search(words.replacingOccurrences(of: "+", with: " "))
        }
        throw MusichartError.unsupportedLink
    }

    private static func list(_ id: String, seed: String?) throws -> Source {
        if ["LL", "LM", "WL"].contains(id) { throw MusichartError.personalList }
        guard id.hasPrefix("RD"), !id.hasPrefix("RDCLAK") else { return .playlist(id) }
        // Los mixes no son playlists guardadas: YouTube los genera a partir de un video.
        let own = String(id.dropFirst(2))
        guard let seed = seed ?? (isVideo(own) ? own : nil) else { throw MusichartError.unsupportedLink }
        return .mix(id: id, seed: seed)
    }

    private static func isVideo(_ id: String) -> Bool {
        id.matches("^[A-Za-z0-9_-]{11}$")
    }
}

extension String {
    func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
