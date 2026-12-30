import AVKit
import SwiftUI

struct NowPlayingView: View {
    @Environment(PlaybackCenter.self) private var playback
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var showsQueue = false
    @State private var selectedSong: SavedSong?
    @State private var scrub: Double?

    var body: some View {
        GeometryReader { screen in
            let artSize = max(0, min(screen.size.width - 48, screen.size.height * 0.51, 480))
            ScrollView {
                VStack(spacing: 20) {
                    Button("Minimizar reproductor", systemImage: "chevron.down") { dismiss() }
                        .labelStyle(.iconOnly)
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .frame(minHeight: 44)

                    if let item = playback.current {
                        CoverView(cover: item.track.cover, seed: Sleeve.seed(for: item.id), side: 1000, file: item.url)
                            .frame(width: artSize, height: artSize)
                            .clipShape(.rect(cornerRadius: 25))
                            .shadow(color: .black.opacity(0.28), radius: 24, y: 14)
                        trackInfo(item)
                        timeline
                        transport
                        actions
                    }
                    if let problem = playback.problem {
                        Text(problem)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: 500)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .frame(width: screen.size.width)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(.white)
        .background { backdrop.ignoresSafeArea() }
        .preferredColorScheme(.dark)
        .onChange(of: playback.current?.id) { _, _ in scrub = nil }
        .sheet(isPresented: $showsQueue) { PlaybackQueueView() }
        .sheet(item: $selectedSong) { SongPlaylistPicker(song: $0) }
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

    private func trackInfo(_ item: PlaybackItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.track.title)
                    .font(.title2.weight(.bold))
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                if !item.track.artist.isEmpty {
                    Text(item.track.artist)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Menu("Más opciones", systemImage: "ellipsis") {
                if let song = library.song(item.id) {
                    Button("Añadir a playlist", systemImage: "text.badge.plus") { selectedSong = song }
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
