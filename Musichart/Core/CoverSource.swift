import Foundation

/// Elige la mejor versión publicada de una portada.
enum CoverSource {
    /// Apple recomienda portadas de hasta 3000 × 3000.
    private static let largest = 3000

    private static func isAlbumArt(_ url: URL) -> Bool {
        url.host?.hasSuffix("googleusercontent.com") == true
    }

    private static func resized(_ url: URL, to side: Int, quality: Int) -> URL {
        let base = url.absoluteString.components(separatedBy: "=").first ?? url.absoluteString
        return URL(string: "\(base)=w\(side)-h\(side)-l\(quality)-rj") ?? url
    }

    /// Candidatas para guardar en el archivo, de mejor a peor. YouTube Music publica el original
    /// cuadrado y nunca lo agranda; de un video normal solo existe la miniatura 16:9.
    static func full(for track: Track) -> [URL] {
        if let cover = track.cover, isAlbumArt(cover) {
            return [resized(cover, to: largest, quality: 95), resized(cover, to: 1200, quality: 95)]
        }
        return ["maxresdefault", "hq720", "sddefault", "mqdefault"].map { still(track.id, $0) }
    }

    /// Versiones ligeras para mostrar en pantalla, de mejor a peor.
    static func preview(_ cover: URL?, side: Int) -> [URL] {
        guard let cover else { return [] }
        if isAlbumArt(cover) { return [resized(cover, to: side, quality: 90)] }
        let parts = cover.pathComponents
        guard parts.count > 2, parts[1] == "vi" else { return [cover] }
        return (side > 320 ? ["hq720", "mqdefault"] : ["mqdefault"]).map { still(parts[2], $0) }
    }

    private static func still(_ id: String, _ name: String) -> URL {
        URL(string: "https://i.ytimg.com/vi/\(id)/\(name).jpg")!
    }
}
