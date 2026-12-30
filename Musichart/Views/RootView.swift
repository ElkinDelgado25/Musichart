import SwiftUI

struct RootView: View {
    enum Section: Hashable {
        case download, saved, search
    }

    @Environment(DownloadCenter.self) private var downloads
    @Environment(PlaybackCenter.self) private var playback
    @State private var section = Section.download
    @State private var path: [Source] = []
    @State private var query = ""

    var body: some View {
        @Bindable var playback = playback
        TabView(selection: $section) {
            Tab("Descargar", systemImage: "arrow.down.circle", value: Section.download) {
                NavigationStack(path: $path) {
                    HomeView(open: { path = [$0] }, search: search)
                        .navigationDestination(for: Source.self) { PlaylistView(source: $0) }
                }
            }
            Tab("Biblioteca", systemImage: "music.note.list", value: Section.saved) {
                SavedView()
            }
            Tab(value: Section.search, role: .search) {
                SearchView(query: $query)
            }
        }
        .tint(MusichartColor.accent)
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory(isEnabled: playback.current != nil || downloads.isVisible) {
            if let item = playback.current {
                MiniPlayer(item: item)
            } else {
                DownloadBar()
            }
        }
        .fullScreenCover(isPresented: $playback.showsPlayer) { NowPlayingView() }
        .alert("Reproducción", isPresented: Binding(
            get: { playback.problem != nil && !playback.showsPlayer },
            set: { if !$0 { playback.problem = nil } }
        )) {
            Button("Aceptar", role: .cancel) { playback.problem = nil }
        } message: {
            Text(playback.problem ?? "")
        }
    }

    private func search(_ words: String) {
        query = words
        section = .search
    }
}
