import SwiftUI

struct PlaylistView: View {
    let source: Source

    @Environment(Library.self) private var library
    @Environment(DownloadCenter.self) private var downloads
    @Environment(PlaybackCenter.self) private var playback
    @State private var info: CollectionInfo?
    @State private var tracks: [Track] = []
    @State private var skipped: Set<String> = []
    @State private var isLoading = true
    @State private var problem: String?
    @State private var attempt = 0
    @State private var accent: Color?
    @State private var isTitleHidden = true

    private let heroHeight: CGFloat = 310

    var body: some View {
        Group {
            if let problem, tracks.isEmpty {
                ContentUnavailableView {
                    Label("No se pudo abrir", systemImage: "music.note.list")
                } description: {
                    Text(problem)
                } actions: {
                    Button("Reintentar") { attempt += 1 }.buttonStyle(.borderedProminent)
                }
            } else if tracks.isEmpty {
                ProgressView("Abriendo…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content
            }
        }
        .tint(accent ?? MusichartColor.accent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(info?.title ?? "").font(.headline).lineLimit(1).opacity(isTitleHidden ? 0 : 1)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Más opciones", systemImage: "ellipsis") {
                    Button("Seleccionar todas", systemImage: "checkmark.circle") { skipped = [] }
                    Button("No seleccionar ninguna", systemImage: "circle") { skipped = Set(tracks.map(\.id)) }
                    if !savedFiles.isEmpty { ShareLink(items: savedFiles) }
                }
                .disabled(tracks.isEmpty)
            }
        }
        .task(id: attempt) { await load() }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                CoverView(cover: info?.cover, seed: Sleeve.seed(for: info?.title ?? ""), side: 1200)
                    .frame(height: heroHeight)
                    .mask {
                        LinearGradient(
                            stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                            startPoint: .top, endPoint: .bottom
                        )
                    }
                    .visualEffect { [heroHeight] view, proxy in
                        let pull = max(0, proxy.frame(in: .scrollView).minY)
                        return view.scaleEffect(1 + pull / heroHeight, anchor: .bottom)
                    }
                header
                ForEach(tracks) { track in
                    row(track)
                }
                footer
            }
        }
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y < heroHeight - 60 } action: { _, isAbove in
            withAnimation(.smooth) { isTitleHidden = isAbove }
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text(info?.title ?? "")
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let author = info?.author, !author.isEmpty {
                Text(author).foregroundStyle(.secondary)
            }
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { playlistActions }
                VStack(spacing: 9) { playlistActions }
            }
            .font(.headline)
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .padding(.top, 14)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    @ViewBuilder private var playlistActions: some View {
        Button {
            playback.play(library.playbackItems(for: savedSongs))
        } label: {
            Label("Reproducir", systemImage: "play.fill")
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .disabled(savedSongs.isEmpty)
        Button {
            downloads.start(pending, source: source, info: info)
        } label: {
            Label(downloadTitle, systemImage: "arrow.down")
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .disabled(pending.isEmpty || isLoading)
    }

    private func row(_ track: Track) -> some View {
        Button { tap(track) } label: {
            TrackRow(track: track, mark: mark(track), file: library.song(track.id).flatMap { library.url(for: $0) })
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .overlay(alignment: .bottom) { Divider().padding(.leading, 80) }
    }

    @ViewBuilder private var footer: some View {
        if isLoading {
            ProgressView().padding(24)
        } else if let problem {
            VStack(spacing: 10) {
                Text("La lista quedó incompleta. \(problem)").foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Reintentar") { attempt += 1 }.buttonStyle(.bordered)
            }
            .font(.subheadline)
            .padding(24)
        }
    }

    // MARK: Estado

    private var pending: [Track] {
        tracks.filter { track in
            guard !skipped.contains(track.id), !library.has(track.id) else { return false }
            switch downloads.status[track.id] {
            case .waiting, .active: return false
            case .failed, nil: return true
            }
        }
    }

    private var savedSongs: [SavedSong] { tracks.compactMap { library.song($0.id) } }
    private var savedFiles: [URL] { savedSongs.compactMap { library.url(for: $0) } }

    private var downloadTitle: String {
        if isLoading { return "Cargando…" }
        if !pending.isEmpty { return "Descargar \(pending.count)" }
        return tracks.allSatisfy({ library.has($0.id) }) ? "Descargada" : "Descargar"
    }

    private var summary: String {
        let count = "\(tracks.count) \(tracks.count == 1 ? "canción" : "canciones")"
        let minutes = tracks.compactMap(\.duration).reduce(0, +) / 60
        guard minutes > 0, !isLoading else { return count }
        return minutes < 60 ? "\(count), \(minutes) min" : "\(count), \(minutes / 60) h \(minutes % 60) min"
    }

    private func mark(_ track: Track) -> TrackRow.Mark {
        if playback.current?.id == track.id { return .playing }
        if library.has(track.id) { return .saved }
        if let status = downloads.status[track.id] { return .progress(status) }
        return skipped.contains(track.id) ? .unselected : .selected
    }

    private func tap(_ track: Track) {
        if library.has(track.id) {
            playback.play(library.playbackItems(for: savedSongs), from: track.id)
            return
        }
        switch downloads.status[track.id] {
        case .failed: downloads.start([track], source: source, info: info)
        case .waiting, .active: break
        case nil:
            if skipped.remove(track.id) == nil { skipped.insert(track.id) }
        }
    }

    private func load() async {
        guard isLoading || problem != nil else { return }
        (isLoading, problem) = (true, nil)
        var known = Set(tracks.map(\.id))
        do {
            for try await page in Catalog().pages(of: source) {
                info = page.info ?? info
                tracks += page.tracks.filter { known.insert($0.id).inserted }
                if accent == nil { accent = await ImageStore.accent(of: info?.cover) }
            }
            // Al cambiar de pestaña la lectura se corta sin error; se retoma al volver.
            try Task.checkCancellation()
        } catch is CancellationError {
            return
        } catch {
            problem = error.localizedDescription
        }
        isLoading = false
    }
}
