import SwiftUI

@main
struct MusichartApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var library: Library
    @State private var downloads: DownloadCenter
    @State private var playback = PlaybackCenter.shared

    init() {
        let library = Library.shared
        _library = State(initialValue: library)
        _downloads = State(initialValue: DownloadCenter(
            library: library,
            background: BackgroundWork(),
            make: { try await SongMaker.make($0, progress: $1) }
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(downloads)
                .environment(playback)
        }
        .onChange(of: phase) { _, phase in
            if phase == .active { library.forgetMissingFiles() }
        }
    }
}
