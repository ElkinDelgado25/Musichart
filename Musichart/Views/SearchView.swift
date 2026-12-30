import SwiftUI

struct SearchView: View {
    @Binding var query: String

    @Environment(Library.self) private var library
    @Environment(DownloadCenter.self) private var downloads
    @Environment(PlaybackCenter.self) private var playback
    @State private var results: [Track] = []
    @State private var problem: String?
    @State private var isLoading = false

    var body: some View {
        NavigationStack {
            List(results) { track in
                let saved = library.song(track.id)
                Button {
                    if let saved {
                        playback.play(library.playbackItems(for: [saved]))
                    } else {
                        downloads.start([track])
                    }
                } label: {
                    TrackRow(track: track, mark: mark(track), file: saved.flatMap { library.url(for: $0) })
                }
                .buttonStyle(.plain)
                .accessibilityHint(saved == nil ? "Descarga esta canción" : "Reproduce esta canción")
            }
            .listStyle(.plain)
            .overlay { placeholder }
            .navigationTitle("Buscar")
            .searchable(text: $query, prompt: "Canción o artista")
            .task(id: query) { await search() }
        }
    }

    @ViewBuilder private var placeholder: some View {
        if results.isEmpty {
            if isLoading {
                ProgressView()
            } else if let problem {
                ContentUnavailableView("Sin resultados", systemImage: "magnifyingglass", description: Text(problem))
            } else {
                ContentUnavailableView(
                    "Busca una canción",
                    systemImage: "magnifyingglass",
                    description: Text("Toca un resultado para descargarlo.")
                )
            }
        }
    }

    private func mark(_ track: Track) -> TrackRow.Mark {
        if playback.current?.id == track.id { return .playing }
        if library.has(track.id) { return .saved }
        return downloads.status[track.id].map(TrackRow.Mark.progress) ?? .plain
    }

    private func search() async {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard words.count > 1 else {
            (results, problem, isLoading) = ([], nil, false)
            return
        }
        // Espera a que se termine de escribir antes de preguntar a YouTube.
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        isLoading = true
        do {
            results = try await Catalog().search(words)
            problem = nil
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            problem = error.localizedDescription
        }
        isLoading = false
    }
}
