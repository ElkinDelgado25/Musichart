import Foundation
import Observation

struct SavedSong: Codable, Identifiable, Hashable, Sendable {
    var track: Track
    /// Ruta relativa a la carpeta raíz.
    var path: String
    var folder: String
    var date: Date

    var id: String { track.id }
}

struct SavedCollection: Codable, Identifiable, Hashable, Sendable {
    var source: Source
    var info: CollectionInfo
    var songs: [String]
    var date: Date

    var id: Source { source }
}

struct UserPlaylist: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var songIDs: [String]
}

/// Registro de lo que ya se descargó, para no repetirlo y poder compartirlo.
@MainActor
@Observable
final class Library {
    static let shared = Library()

    private struct Contents: Codable {
        var collections: [SavedCollection] = []
        var songs: [String: SavedSong] = [:]
        var folders: [SaveFolder] = [.local]
        var current = SaveFolder.local.id
        var playlists: [UserPlaylist]?
    }

    private var contents: Contents
    @ObservationIgnored private let file: URL

    init(file: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.file = file ?? support.appendingPathComponent("biblioteca.json")
        contents = (try? JSONDecoder().decode(Contents.self, from: Data(contentsOf: self.file))) ?? Contents()
        forgetMissingFiles()
    }

    // MARK: Consultar

    var collections: [SavedCollection] {
        contents.collections.filter { !$0.songs.isEmpty }.sorted { $0.date > $1.date }
    }

    /// Canciones descargadas sueltas, fuera de cualquier playlist.
    var singles: [SavedSong] {
        let grouped = Set(contents.collections.flatMap(\.songs))
        return contents.songs.values.filter { !grouped.contains($0.id) }.sorted { $0.date > $1.date }
    }

    var isEmpty: Bool { contents.songs.isEmpty }

    var allSongs: [SavedSong] { contents.songs.values.sorted { $0.date > $1.date } }

    private(set) var playlists: [UserPlaylist] {
        get { contents.playlists ?? [] }
        set {
            contents.playlists = newValue
            save()
        }
    }

    var covers: [URL] {
        contents.songs.values.sorted { $0.date > $1.date }.compactMap(\.track.cover)
    }

    func has(_ id: String) -> Bool { contents.songs[id] != nil }

    func song(_ id: String) -> SavedSong? { contents.songs[id] }

    func songs(in source: Source) -> [SavedSong] {
        contents.collections.first { $0.source == source }?.songs.compactMap { contents.songs[$0] } ?? []
    }

    func songs(in playlist: UserPlaylist) -> [SavedSong] {
        playlist.songIDs.compactMap { contents.songs[$0] }
    }

    func playbackItems(for songs: [SavedSong]) -> [PlaybackItem] {
        songs.compactMap { song in url(for: song).map { PlaybackItem(track: song.track, url: $0) } }
    }

    func url(for song: SavedSong) -> URL? {
        try? folder(song.folder)?.url().appendingPathComponent(song.path)
    }

    /// Ruta libre para una canción; dos temas distintos pueden llamarse igual.
    func path(
        for track: Track, in folder: SaveFolder, group: String?,
        avoiding reserved: Set<String>, fileExtension: String = "mp3"
    ) -> String {
        let base = Names.file(for: track)
        let knownPaths = contents.songs.values.lazy
            .filter { $0.id != track.id && $0.folder == folder.id }
            .map { $0.path.lowercased() }
        let taken = reserved.union(knownPaths)
        let root = try? folder.url()
        for number in 1... {
            let name = number == 1 ? "\(base).\(fileExtension)" : "\(base) (\(number)).\(fileExtension)"
            let path = group.map { "\(Names.safe($0))/\(name)" } ?? name
            if taken.contains(path.lowercased()) { continue }
            if let root, FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) { continue }
            return path
        }
        return "\(track.id).\(fileExtension)"
    }

    // MARK: Cambiar

    @discardableResult
    func createPlaylist(_ name: String, with songs: [SavedSong] = []) -> UUID? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        var seen = Set<String>()
        let ids = songs.map(\.id).filter { seen.insert($0).inserted }
        let playlist = UserPlaylist(id: UUID(), name: name, songIDs: ids)
        playlists.insert(playlist, at: 0)
        return playlist.id
    }

    func renamePlaylist(_ id: UUID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].name = name
    }

    func setPlaylistSongs(_ id: UUID, to songIDs: [String]) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        var seen = Set<String>()
        playlists[index].songIDs = songIDs.filter { has($0) && seen.insert($0).inserted }
    }

    func deletePlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
    }

    func importAudio(_ source: URL) async throws {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let fileExtension = source.pathExtension.lowercased()
        guard !fileExtension.isEmpty, fileExtension.matches("^[a-z0-9]+$") else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let track = try await LocalAudio.track(from: source)
        let folder = SaveFolder.local
        let path = path(for: track, in: folder, group: nil, avoiding: [], fileExtension: fileExtension)
        try await LocalAudio.copy(source, to: path, in: folder)
        add(track, path: path, folder: folder, source: nil, info: nil)
    }

    func add(_ track: Track, path: String, folder: SaveFolder, source: Source?, info: CollectionInfo?) {
        contents.songs[track.id] = SavedSong(track: track, path: path, folder: folder.id, date: Date())
        if let source, let info {
            if let index = contents.collections.firstIndex(where: { $0.source == source }) {
                contents.collections[index].info = info
                contents.collections[index].date = Date()
                if !contents.collections[index].songs.contains(track.id) {
                    contents.collections[index].songs.append(track.id)
                }
            } else {
                contents.collections.append(SavedCollection(source: source, info: info, songs: [track.id], date: Date()))
            }
        }
        save()
    }

    func delete(_ songs: [SavedSong]) {
        for song in songs {
            do {
                try folder(song.folder)?.remove(song.path)
            } catch {
                continue // Si el archivo no se pudo borrar, sigue figurando en la lista.
            }
            forget(song.id)
        }
        save()
    }

    // MARK: Carpeta

    var folder: SaveFolder { folder(contents.current) ?? .local }

    func use(_ folder: SaveFolder) {
        if !contents.folders.contains(where: { $0.id == folder.id }) { contents.folders.append(folder) }
        contents.current = folder.id
        save()
    }

    private func folder(_ id: String) -> SaveFolder? {
        contents.folders.first { $0.id == id }
    }

    /// Las canciones borradas desde Archivos dejan de contar como descargadas.
    func forgetMissingFiles() {
        let missing = contents.songs.values.filter { song in
            guard song.folder == SaveFolder.local.id, let url = url(for: song) else { return false }
            return !FileManager.default.fileExists(atPath: url.path)
        }
        guard !missing.isEmpty else { return }
        for song in missing { forget(song.id) }
        save()
    }

    private func forget(_ id: String) {
        contents.songs[id] = nil
        for index in contents.collections.indices { contents.collections[index].songs.removeAll { $0 == id } }
        contents.collections.removeAll { $0.songs.isEmpty }
        contents.playlists = contents.playlists?.map { playlist in
            var updated = playlist
            updated.songIDs.removeAll { $0 == id }
            return updated
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(contents).write(to: file, options: .atomic)
        } catch {
            print("No se pudo guardar la biblioteca: \(error)")
        }
    }
}
