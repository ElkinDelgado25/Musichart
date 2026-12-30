import SwiftUI
import UniformTypeIdentifiers

struct SavedView: View {
    @Environment(Library.self) private var library
    @State private var showsFolder = false
    @State private var createsPlaylist = false
    @State private var selectsAudio = false
    @State private var isImporting = false
    @State private var importError: String?
    @State private var condemned: SavedCollection?

    var body: some View {
        let songs = library.allSongs
        NavigationStack {
            List {
                if isImporting { ProgressView("Importando audio…") }
                if !library.playlists.isEmpty || !songs.isEmpty {
                    Section("Tus playlists") {
                        ForEach(library.playlists) { playlist in
                            let tracks = library.songs(in: playlist)
                            NavigationLink(value: playlist.id) {
                                LibraryCollectionRow(
                                    title: playlist.name, count: tracks.count,
                                    cover: tracks.first?.track.cover,
                                    file: tracks.first.flatMap { library.url(for: $0) }
                                )
                            }
                        }
                        if library.playlists.isEmpty {
                            Button("Crear playlist", systemImage: "plus") { createsPlaylist = true }
                        }
                    }
                }
                if !library.collections.isEmpty {
                    Section("Listas descargadas") {
                        ForEach(library.collections) { collection in
                            let tracks = library.songs(in: collection.source)
                            NavigationLink(value: collection) {
                                LibraryCollectionRow(
                                    title: collection.info.title, count: tracks.count,
                                    cover: collection.info.cover,
                                    file: tracks.first.flatMap { library.url(for: $0) }
                                )
                            }
                            .swipeActions(allowsFullSwipe: false) {
                                Button("Eliminar", systemImage: "trash", role: .destructive) { condemned = collection }
                            }
                        }
                    }
                }
                if !songs.isEmpty {
                    Section("Canciones") {
                        ForEach(songs) { SongRow(song: $0, queue: songs) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if songs.isEmpty && library.playlists.isEmpty && !isImporting {
                    ContentUnavailableView {
                        Label("Tu biblioteca", systemImage: "music.note.list")
                    } description: {
                        Text("Importa archivos de audio para escuchar y crear playlists.")
                    } actions: {
                        Button("Importar audio") { selectsAudio = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Biblioteca")
            .navigationDestination(for: UUID.self) { UserPlaylistView(id: $0) }
            .navigationDestination(for: SavedCollection.self) { SavedCollectionView(source: $0.source, title: $0.info.title) }
            .navigationDestination(for: Source.self) { PlaylistView(source: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Añadir", systemImage: "plus") {
                        Button("Crear playlist", systemImage: "text.badge.plus") { createsPlaylist = true }
                        Button("Importar audio", systemImage: "square.and.arrow.down") { selectsAudio = true }
                            .disabled(isImporting)
                        Button("Dónde se guardan", systemImage: "folder") { showsFolder = true }
                    }
                }
            }
            .sheet(isPresented: $showsFolder) { FolderSheet() }
            .sheet(isPresented: $createsPlaylist) { PlaylistEditor() }
            .fileImporter(isPresented: $selectsAudio, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                importAudio(result)
            }
            .alert("Importar audio", isPresented: Binding(
                get: { importError != nil }, set: { if !$0 { importError = nil } }
            )) {
                Button("Aceptar", role: .cancel) { importError = nil }
            } message: {
                Text(importError ?? "")
            }
            .confirmationDialog(
                "¿Eliminar «\(condemned?.info.title ?? "")» del iPhone?",
                isPresented: Binding(get: { condemned != nil }, set: { if !$0 { condemned = nil } }),
                titleVisibility: .visible,
                presenting: condemned
            ) { collection in
                Button("Eliminar canciones", role: .destructive) { library.delete(library.songs(in: collection.source)) }
            }
        }
    }

    private func importAudio(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, !urls.isEmpty else { return }
        isImporting = true
        Task { @MainActor in
            var failed = 0
            for url in urls {
                do { try await library.importAudio(url) } catch { failed += 1 }
            }
            isImporting = false
            if failed > 0 {
                importError = failed == 1
                    ? "No se pudo leer uno de los archivos de audio."
                    : "No se pudieron leer \(failed) archivos de audio."
            }
        }
    }
}

private struct LibraryCollectionRow: View {
    let title: String
    let count: Int
    let cover: URL?
    let file: URL?

    var body: some View {
        HStack(spacing: 13) {
            CoverView(cover: cover, seed: Sleeve.seed(for: title), side: 200, file: file)
                .frame(width: 59, height: 59)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).lineLimit(2)
                Text("\(count) \(count == 1 ? "canción" : "canciones")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

struct SavedCollectionView: View {
    let source: Source
    let title: String

    @Environment(Library.self) private var library
    @Environment(PlaybackCenter.self) private var playback

    var body: some View {
        let songs = library.songs(in: source)
        List {
            Section {
                Button("Reproducir", systemImage: "play.fill") { playback.play(library.playbackItems(for: songs)) }
                    .disabled(songs.isEmpty)
                NavigationLink(value: source) { Label("Ver lista de origen", systemImage: "arrow.up.right") }
            }
            Section("Canciones") {
                ForEach(songs) { SongRow(song: $0, queue: songs) }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                let files = songs.compactMap { library.url(for: $0) }
                ShareLink(items: files).disabled(files.isEmpty)
            }
        }
    }
}

private struct UserPlaylistView: View {
    let id: UUID
    @Environment(Library.self) private var library
    @Environment(PlaybackCenter.self) private var playback
    @Environment(\.dismiss) private var dismiss
    @State private var editing: UserPlaylist?
    @State private var confirmsDeletion = false

    var body: some View {
        if let playlist = library.playlists.first(where: { $0.id == id }) {
            let songs = library.songs(in: playlist)
            List {
                Section {
                    VStack(spacing: 12) {
                        CoverView(
                            cover: songs.first?.track.cover, seed: Sleeve.seed(for: playlist.name),
                            side: 650, file: songs.first.flatMap { library.url(for: $0) }
                        )
                        .frame(width: 156, height: 156)
                        .clipShape(.rect(cornerRadius: 20))
                        Text(playlist.name).font(.title2.bold()).multilineTextAlignment(.center)
                        Text("\(songs.count) \(songs.count == 1 ? "canción" : "canciones")")
                            .foregroundStyle(.secondary)
                        Button("Reproducir", systemImage: "play.fill") { playback.play(library.playbackItems(for: songs)) }
                            .buttonStyle(.borderedProminent)
                            .buttonBorderShape(.capsule)
                            .disabled(songs.isEmpty)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .listRowBackground(Color.clear)
                }
                Section("Canciones") {
                    if songs.isEmpty {
                        Button("Añadir canciones", systemImage: "plus") { editing = playlist }
                    }
                    ForEach(songs) { SongRow(song: $0, queue: songs, canDeleteFile: false) }
                        .onDelete { offsets in
                            let removed = Set(offsets.map { songs[$0].id })
                            library.setPlaylistSongs(id, to: playlist.songIDs.filter { !removed.contains($0) })
                        }
                        .onMove { offsets, destination in
                            var order = songs.map(\.id)
                            order.move(fromOffsets: offsets, toOffset: destination)
                            library.setPlaylistSongs(id, to: order)
                        }
                }
            }
            .listStyle(.insetGrouped)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { EditButton().disabled(songs.count < 2) }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Opciones de playlist", systemImage: "ellipsis") {
                        Button("Editar nombre y canciones", systemImage: "pencil") { editing = playlist }
                        let files = songs.compactMap { library.url(for: $0) }
                        if !files.isEmpty { ShareLink(items: files) }
                        Button("Eliminar playlist", systemImage: "trash", role: .destructive) { confirmsDeletion = true }
                    }
                }
            }
            .sheet(item: $editing) { PlaylistEditor(playlist: $0) }
            .confirmationDialog("¿Eliminar esta playlist?", isPresented: $confirmsDeletion, titleVisibility: .visible) {
                Button("Eliminar playlist", role: .destructive) {
                    library.deletePlaylist(id)
                    dismiss()
                }
            } message: {
                Text("Las canciones seguirán en la biblioteca.")
            }
        } else {
            ContentUnavailableView("Playlist no disponible", systemImage: "music.note.list")
        }
    }
}

private struct PlaylistEditor: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    private let playlistID: UUID?
    @State private var name: String
    @State private var selected: [String]

    init(playlist: UserPlaylist? = nil, startingWith songs: [SavedSong] = []) {
        playlistID = playlist?.id
        _name = State(initialValue: playlist?.name ?? "")
        _selected = State(initialValue: playlist?.songIDs ?? songs.map(\.id))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nombre") {
                    TextField("Nombre de la playlist", text: $name)
                }
                Section("Canciones") {
                    ForEach(library.allSongs) { song in
                        let included = selected.contains(song.id)
                        Button {
                            if included { selected.removeAll { $0 == song.id } } else { selected.append(song.id) }
                        } label: {
                            TrackRow(track: song.track, mark: included ? .selected : .unselected, file: library.url(for: song))
                        }
                        .buttonStyle(.plain)
                    }
                    if library.isEmpty { Text("Importa o guarda canciones para añadirlas.").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle(playlistID == nil ? "Nueva playlist" : "Editar playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        if let playlistID {
                            library.renamePlaylist(playlistID, to: name)
                            library.setPlaylistSongs(playlistID, to: selected)
                        } else {
                            library.createPlaylist(name, with: selected.compactMap { library.song($0) })
                        }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct SongPlaylistPicker: View {
    let song: SavedSong
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var createsPlaylist = false

    var body: some View {
        NavigationStack {
            List {
                Button("Nueva playlist", systemImage: "plus.circle") { createsPlaylist = true }
                ForEach(library.playlists) { playlist in
                    Button {
                        library.setPlaylistSongs(playlist.id, to: playlist.songIDs + [song.id])
                        dismiss()
                    } label: {
                        Label(playlist.name, systemImage: playlist.songIDs.contains(song.id) ? "checkmark" : "music.note.list")
                    }
                    .disabled(playlist.songIDs.contains(song.id))
                }
            }
            .navigationTitle("Añadir a playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
            .sheet(isPresented: $createsPlaylist) { PlaylistEditor(startingWith: [song]) }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct SongRow: View {
    let song: SavedSong
    let queue: [SavedSong]
    var canDeleteFile = true
    @Environment(Library.self) private var library
    @Environment(PlaybackCenter.self) private var playback
    @State private var addsToPlaylist = false

    var body: some View {
        Button {
            playback.play(library.playbackItems(for: queue), from: song.id)
        } label: {
            TrackRow(track: song.track, mark: playback.current?.id == song.id ? .playing : .plain, file: library.url(for: song))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Añadir a playlist", systemImage: "text.badge.plus") { addsToPlaylist = true }
            if let url = library.url(for: song) { ShareLink(item: url) }
        }
        .swipeActions(allowsFullSwipe: false) {
            if canDeleteFile {
                Button("Eliminar archivo", systemImage: "trash", role: .destructive) { library.delete([song]) }
            }
            Button("Playlist", systemImage: "text.badge.plus") { addsToPlaylist = true }.tint(MusichartColor.accent)
        }
        .sheet(isPresented: $addsToPlaylist) { SongPlaylistPicker(song: song) }
    }
}
