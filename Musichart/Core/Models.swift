import Foundation

struct Track: Identifiable, Hashable, Codable, Sendable {
    /// Identificador del video o del archivo importado.
    let id: String
    var title: String
    var artist: String
    var album: String?
    var duration: Int?
    var cover: URL?
    var trackNumber: Int?
    var trackCount: Int?
}

struct CollectionInfo: Hashable, Codable, Sendable {
    var title: String
    var author: String
    var cover: URL?
}

enum MusichartError: LocalizedError, Equatable {
    case notYouTube
    case unsupportedLink
    case personalList
    case incompletePlaylist
    case notFound
    case emptySearch
    case offline
    case busy
    case unavailable
    case ageRestricted
    case expiredLink
    case noAudio
    case badAudio
    case mp3Encoding
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .notYouTube:
            "Ese enlace no es de YouTube. Pega uno de youtube.com o music.youtube.com."
        case .unsupportedLink:
            "Pega el enlace de una playlist, un álbum o un video."
        case .personalList:
            "Esa lista es personal. Copia sus canciones a una playlist pública o no listada y pega ese enlace."
        case .incompletePlaylist:
            "Se interrumpió la lectura de las canciones pendientes."
        case .notFound:
            "No se pudo abrir. Revisa el enlace y que la playlist sea pública o no listada."
        case .emptySearch:
            "No hubo resultados. Prueba con otro nombre."
        case .offline:
            "No hay conexión con YouTube. Revisa tu internet y reintenta."
        case .busy:
            "YouTube pide una pausa. Espera unos minutos y reintenta."
        case .unavailable:
            "Este video no está disponible."
        case .ageRestricted:
            "YouTube exige iniciar sesión para verificar la edad."
        case .expiredLink, .noAudio, .badAudio:
            "YouTube no entregó el audio. Reintenta en un momento."
        case .mp3Encoding:
            "No se pudo convertir la pista a MP3."
        case .server(let code):
            "YouTube respondió con el error \(code). Reintenta en un momento."
        }
    }
}
