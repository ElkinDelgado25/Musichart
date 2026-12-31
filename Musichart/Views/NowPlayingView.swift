import AVKit
import SwiftUI
import UniformTypeIdentifiers

struct NowPlayingView: View {
    private struct LyricsRequest: Equatable {
        let id: String?
        let attempt: Int
    }

    @Environment(PlaybackCenter.self) private var playback
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var showsQueue = false
    @State private var selectedSong: SavedSong?
    @State private var scrub: Double?
    @State private var lyrics: SyncedLyrics?
    @State private var lyricsProblem: String?
    @State private var lyricSongID: String?
    @State private var lyricsAttempt = 0
    @State private var importsLyrics = false
    @State private var importSongID: String?
    @State private var lyricsImportProblem: String?

    var body: some View {
        GeometryReader { screen in
            let wide = screen.size.width >= 620
            ScrollView {
                Group {
                    if let item = playback.current {
                        if wide {
                            let available = screen.size.width - 72
                            HStack(alignment: .center, spacing: 24) {
                                player(item, artSize: min(250, available * 0.25, screen.size.height * 0.42), wide: true)
                                    .frame(width: available * 0.59)
                                lyricPane(for: item)
                                    .padding(.top, 4)
                                    .frame(width: available * 0.41, alignment: .leading)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 24) {
                                player(item, artSize: max(0, min(screen.size.width - 48, screen.size.height * 0.28, 248)), wide: false)
                                lyricPane(for: item)
                            }
                            .frame(maxWidth: 500)
                        }
                    } else {
                        minimize
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(width: screen.size.width)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(.white)
        .background { backdrop.ignoresSafeArea() }
        .preferredColorScheme(.dark)
        .onChange(of: playback.current?.id) { _, _ in scrub = nil }
        .task(id: LyricsRequest(id: playback.current?.id, attempt: lyricsAttempt)) { await loadLyrics() }
        .fileImporter(
            isPresented: $importsLyrics,
            allowedContentTypes: [UTType(filenameExtension: "lrc") ?? .plainText, .plainText]
        ) { result in
            guard let id = importSongID else { return }
            Task { await importLyrics(result, for: id) }
        }
        .alert("Importar letra", isPresented: Binding(
            get: { lyricsImportProblem != nil },
            set: { if !$0 { lyricsImportProblem = nil } }
        )) {
            Button("Aceptar", role: .cancel) { lyricsImportProblem = nil }
        } message: {
            Text(lyricsImportProblem ?? "")
        }
        .sheet(isPresented: $showsQueue) { PlaybackQueueView() }
        .sheet(item: $selectedSong) { SongPlaylistPicker(song: $0) }
    }

    private var minimize: some View {
        Button("Minimizar reproductor", systemImage: "chevron.down") { dismiss() }
            .labelStyle(.iconOnly)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .frame(minHeight: 44)
    }

    private func player(_ item: PlaybackItem, artSize: CGFloat, wide: Bool) -> some View {
        VStack(spacing: wide ? 12 : 15) {
            HStack(spacing: 11) {
                playerMark
                    .resizable()
                    .frame(width: 40, height: 40)
                    .clipShape(.rect(cornerRadius: 9))
                    .accessibilityLabel("Musichart")
                VStack(alignment: .leading, spacing: 3) {
                    if let album = item.track.album, !album.isEmpty {
                        Text(album).font(.subheadline.weight(.bold)).lineLimit(2)
                    }
                    Text(item.track.artist.isEmpty ? "Musichart" : item.track.artist)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                minimize
            }
            if wide {
                HStack(alignment: .center, spacing: 16) {
                    artwork(item, size: artSize)
                    trackInfo(item, wide: true)
                        .padding(.top, 8)
                }
            } else {
                artwork(item, size: artSize)
                trackInfo(item, wide: false)
            }
            timeline
            transport
            if !wide { actions }
            if let problem = playback.problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var playerMark: Image {
        #if SWIFT_PACKAGE
        Image("MusichartMark", bundle: .module)
        #else
        Image("MusichartMark")
        #endif
    }

    private func artwork(_ item: PlaybackItem, size: CGFloat) -> some View {
        CoverView(cover: item.track.cover, seed: Sleeve.seed(for: item.id), side: 800, file: item.url)
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: 22))
            .shadow(color: .black.opacity(0.28), radius: 20, y: 10)
    }

    @ViewBuilder
    private func lyricPane(for item: PlaybackItem) -> some View {
        if lyricSongID == item.id, let lyrics {
            TimelineView(.animation(minimumInterval: 0.08, paused: scrub != nil || !playback.isPlaying)) { _ in
                let frame = lyrics.frame(at: scrub ?? playback.lyricPosition, duration: playback.duration)
                VStack(alignment: .leading, spacing: 15) {
                    if frame.line > 0 { quietLine(lyrics.lines[frame.line - 1]) }
                    Text(highlighted(lyrics.lines[frame.line], word: frame.word))
                        .font(.largeTitle.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach((frame.line + 1)..<min(frame.line + 3, lyrics.lines.count), id: \.self) { index in
                        quietLine(lyrics.lines[index])
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHint(lyrics.estimatesWordTiming ? "El tiempo de algunas palabras es aproximado." : "")
            }
        } else if lyricSongID == item.id, let lyricsProblem {
            VStack(alignment: .leading, spacing: 10) {
                Text(lyricsProblem)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                Button("Buscar de nuevo") { lyricsAttempt += 1 }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(hex: 0xFFC2D1))
            }
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .leading)
        } else {
            ProgressView()
                .tint(.white)
                .accessibilityLabel("Buscando la letra")
                .frame(maxWidth: .infinity, minHeight: 100)
        }
    }

    private func quietLine(_ line: SyncedLyrics.Line) -> some View {
        Text(line.text)
            .font(.title3.weight(.medium))
            .foregroundStyle(.white.opacity(0.62))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func highlighted(_ line: SyncedLyrics.Line, word active: Int?) -> AttributedString {
        var lineText = AttributedString()
        for (index, word) in line.words.enumerated() {
            if index > 0 { lineText += AttributedString(" ") }
            var token = AttributedString(word.text)
            token.foregroundColor = index == active ? Color(hex: 0xFF8CA9) : .white
            lineText += token
        }
        return lineText
    }

    private func loadLyrics() async {
        guard let track = playback.current?.track else { return }
        if lyricSongID != track.id {
            lyrics = nil
            lyricSongID = track.id
        }
        lyricsProblem = nil
        do {
            let downloaded = try await LyricsLibrary.shared.lyrics(for: track, duration: playback.duration)
            guard !Task.isCancelled, playback.current?.id == track.id else { return }
            lyrics = downloaded
        } catch {
            guard !Task.isCancelled, playback.current?.id == track.id, lyrics == nil else { return }
            lyricsProblem = (error as? LyricsLibrary.Problem)?.errorDescription ?? "No se pudo descargar la letra."
        }
    }

    private func importLyrics(_ result: Result<URL, Error>, for id: String) async {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            let imported = try await LyricsLibrary.shared.importLRC(data, for: id)
            guard playback.current?.id == id else { return }
            lyricSongID = id
            lyrics = imported
            lyricsProblem = nil
        } catch {
            guard playback.current?.id == id else { return }
            lyricsImportProblem = (error as? LyricsLibrary.Problem)?.errorDescription ?? "No se pudo abrir el archivo de letra."
        }
    }

    private var backdrop: some View {
        GeometryReader { screen in
            ZStack {
                MusichartColor.night
                if let artwork = playback.artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: screen.size.width, height: screen.size.height)
                        .clipped()
                        .blur(radius: 64)
                        .opacity(0.58)
                } else {
                    RadialGradient(colors: [MusichartColor.accent.opacity(0.4), .clear],
                                   center: .topTrailing, startRadius: 20, endRadius: 440)
                }
                LinearGradient(colors: [.black.opacity(0.2), MusichartColor.night.opacity(0.9)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
    }

    private func trackInfo(_ item: PlaybackItem, wide: Bool) -> some View {
        HStack(spacing: 12) {
            Text(item.track.title)
                .font((wide ? Font.largeTitle : .title2).weight(.bold))
                .lineLimit(wide ? 3 : 2)
                .minimumScaleFactor(0.78)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            Menu("Más opciones", systemImage: "ellipsis") {
                if let song = library.song(item.id) {
                    Button("Añadir a playlist", systemImage: "text.badge.plus") { selectedSong = song }
                }
                Button("Importar archivo LRC", systemImage: "text.document") {
                    importSongID = item.id
                    importsLyrics = true
                }
                if wide {
                    Button("Cola de reproducción", systemImage: "list.bullet") { showsQueue = true }
                }
                ShareLink(item: item.url)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
    }

    private var timeline: some View {
        let position = scrub ?? playback.elapsed
        return VStack(spacing: 0) {
            Slider(
                value: Binding(get: { scrub ?? playback.elapsed }, set: { scrub = $0 }),
                in: 0...max(1, playback.duration),
                onEditingChanged: { isEditing in
                    if !isEditing, let scrub {
                        playback.seek(to: scrub)
                        self.scrub = nil
                    }
                }
            )
            .tint(.white)
            .disabled(playback.duration == 0)
            .accessibilityLabel("Posición de reproducción")
            .accessibilityValue(clock(position))
            HStack {
                Text(clock(position))
                Spacer()
                Text("−" + clock(max(0, playback.duration - position)))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.white.opacity(0.72))
            .accessibilityHidden(true)
        }
    }

    private var transport: some View {
        HStack(spacing: 26) {
            control("Anterior", icon: "backward.fill", action: playback.previous)
            Button(playback.isPlaying ? "Pausar" : "Reproducir", systemImage: playback.isPlaying ? "pause.fill" : "play.fill") {
                playback.toggle()
            }
            .labelStyle(.iconOnly)
            .font(.system(size: 38, weight: .semibold))
            .frame(width: 68, height: 64)
            .contentShape(.rect)
            control("Siguiente", icon: "forward.fill", action: playback.next)
                .disabled(!playback.queue.hasNext)
                .opacity(playback.queue.hasNext ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private var actions: some View {
        HStack(spacing: 4) {
            Button("Aleatorio", systemImage: "shuffle") { playback.toggleShuffle() }
                .foregroundStyle(playback.queue.isShuffled ? Color(hex: 0xFFC2D1) : .white)
                .accessibilityAddTraits(playback.queue.isShuffled ? .isSelected : [])
            Button(repeatLabel, systemImage: playback.queue.repeatMode == .one ? "repeat.1" : "repeat") {
                playback.cycleRepeat()
            }
            .foregroundStyle(playback.queue.repeatMode == .off ? Color.white : Color(hex: 0xFFC2D1))
            AirPlayPicker()
                .frame(width: 44, height: 44)
            Button("Cola de reproducción", systemImage: "list.bullet") { showsQueue = true }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(PlayerAccessoryStyle())
        .padding(.horizontal, 10)
        .glassEffect(.regular.tint(.white.opacity(0.12)), in: .capsule)
    }

    private var repeatLabel: String {
        switch playback.queue.repeatMode {
        case .off: "Repetir desactivado"
        case .all: "Repetir lista"
        case .one: "Repetir canción"
        }
    }

    private func control(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: icon, action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 27, weight: .semibold))
            .frame(width: 52, height: 52)
            .contentShape(.rect)
    }

    private func clock(_ seconds: Double) -> String {
        let value = seconds.isFinite ? Int(max(0, seconds)) : 0
        return Duration.seconds(value).formatted(.time(pattern: value >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

private struct PlayerAccessoryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private struct AirPlayPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .white
        picker.activeTintColor = UIColor(MusichartColor.accent)
        picker.prioritizesVideoDevices = false
        picker.accessibilityLabel = "Salida de audio"
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

private struct PlaybackQueueView: View {
    @Environment(PlaybackCenter.self) private var playback
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(playback.queue.items) { item in
                Button {
                    playback.select(item.id)
                    dismiss()
                } label: {
                    TrackRow(track: item.track, mark: playback.current?.id == item.id ? .playing : .plain, file: item.url)
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .navigationTitle("Cola")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
        }
    }
}

struct MiniPlayer: View {
    @Environment(PlaybackCenter.self) private var playback
    @Environment(DownloadCenter.self) private var downloads
    let item: PlaybackItem

    var body: some View {
        HStack(spacing: 5) {
            Button {
                playback.showsPlayer = true
            } label: {
                HStack(spacing: 9) {
                    CoverView(cover: item.track.cover, seed: Sleeve.seed(for: item.id), file: item.url)
                        .frame(width: 37, height: 37)
                        .clipShape(.rect(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.track.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if !item.track.artist.isEmpty {
                            Text(item.track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .accessibilityHint("Abre el reproductor")
            Button(playback.isPlaying ? "Pausar" : "Reproducir", systemImage: playback.isPlaying ? "pause.fill" : "play.fill") {
                playback.toggle()
            }
            .labelStyle(.iconOnly)
            .font(.title3.weight(.semibold))
            .frame(width: 44, height: 44)
            if downloads.isVisible {
                Menu {
                    if downloads.isRunning {
                        Button("Detener descarga", role: .destructive) { downloads.cancel() }
                    } else {
                        Button("Cerrar estado de descarga") { downloads.dismiss() }
                    }
                } label: {
                    if downloads.isRunning {
                        ProgressRing(value: downloads.progress).frame(width: 36, height: 44)
                    } else {
                        Image(systemName: downloads.failed == 0 ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .frame(width: 36, height: 44)
                    }
                }
                .accessibilityLabel("Estado de descargas")
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 8)
        .padding(.trailing, 4)
    }
}
