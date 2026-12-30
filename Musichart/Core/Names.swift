import Foundation

/// Limpieza de títulos y nombres de archivo que también funcionan en Windows y iCloud Drive.
enum Names {
    private static let noise =
        "\\s*[(\\[]\\s*(?:(?:official|oficial)\\s+(?:music\\s+|lyrics?\\s+)?(?:v[ií]deo|audio|visuali[sz]er)"
        + "|(?:v[ií]deo|audio|videoclip|visuali[sz]er)\\s+oficial|video\\s*clip|lyrics?\\s+video|lyrics?|letra"
        + "|visuali[sz]er|audio|hd|hq|4k)\\s*[)\\]]"

    static func title(_ raw: String) -> String {
        let source = raw.precomposedStringWithCanonicalMapping
        let clean = source
            .replacingOccurrences(of: noise, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return clean.isEmpty ? source.trimmingCharacters(in: .whitespaces) : clean
    }

    static func artist(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\\s+-\\s+Topic$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "VEVO$", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// «Artista - Título», sin repetir al artista si el título ya lo lleva.
    static func file(for track: Track) -> String {
        let redundant = track.artist.isEmpty
            || track.title.range(of: track.artist, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            || track.title.matches(" [-–—] ")
        return safe(redundant ? track.title : "\(track.artist) - \(track.title)")
    }

    static func safe(_ raw: String) -> String {
        var name = raw
            .replacingOccurrences(of: "[\\x00-\\x1f\\x7f]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s*[/\\\\|]\\s*", with: " - ", options: .regularExpression)
            .replacingOccurrences(of: ":\\s*", with: " - ", options: .regularExpression)
            .replacingOccurrences(of: "\"", with: "'")
            .replacingOccurrences(of: "[<>?*]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
        // El sistema de archivos admite 255 bytes por nombre; se deja margen para la extensión.
        while name.utf8.count > 200 { name.removeLast() }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: " .\t\n"))
        if name.matches("^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\\..*)?$") { name = "_\(name)" }
        return name.isEmpty ? "Sin título" : name
    }
}
