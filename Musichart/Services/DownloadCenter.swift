import Foundation
import Observation

/// Cola de descargas: tres a la vez, cancelable y con el avance total.
@MainActor
@Observable
final class DownloadCenter {
    enum Status: Equatable {
        case waiting
        case active(Double)
        case failed(String)
    }

    private struct Job {
        let track: Track
        let source: Source?
        let info: CollectionInfo?
        let path: String
        let folder: SaveFolder
    }

    typealias Maker = @Sendable (Track, @escaping @Sendable (Double) async -> Void) async throws -> Data

    private(set) var status: [String: Status] = [:]
    private(set) var total = 0
    private(set) var saved = 0
    private(set) var failed = 0
    private var waiting: [Job] = []
    private var running: [String: Task<Void, Never>] = [:]

    @ObservationIgnored private let library: Library
    @ObservationIgnored private let background: BackgroundWork
    @ObservationIgnored private let make: Maker
    @ObservationIgnored private var reserved: Set<String> = []
    @ObservationIgnored private var wasCancelled = false
    @ObservationIgnored private let parallel = 3

    init(library: Library, background: BackgroundWork, make: @escaping Maker) {
        self.library = library
        self.background = background
        self.make = make
        background.onExpire = { [weak self] in self?.cancel() }
    }

    var isRunning: Bool { !waiting.isEmpty || !running.isEmpty }
    var isVisible: Bool { total > 0 }

    var progress: Double {
        guard total > 0 else { return 0 }
        let active = status.values.reduce(0.0) { sum, status in
            if case .active(let value) = status { return sum + value }
            return sum
        }
        return min(1, (Double(saved + failed) + active) / Double(total))
    }

    func start(_ tracks: [Track], source: Source? = nil, info: CollectionInfo? = nil) {
        let isNewBatch = !isRunning
        if isNewBatch { clear() }
        // Un video suelto no necesita carpeta propia.
        var isSingle = source == nil
        if case .song = source { isSingle = true }
        let folder = library.folder
        for track in tracks where !library.has(track.id) && !isBusy(track.id) {
            let path = library.path(for: track, in: folder, group: isSingle ? nil : info?.title, avoiding: reserved)
            reserved.insert(path.lowercased())
            waiting.append(Job(
                track: track, source: isSingle ? nil : source, info: isSingle ? nil : info,
                path: path, folder: folder
            ))
            status[track.id] = .waiting
            total += 1
        }
        guard !waiting.isEmpty else { return }
        if isNewBatch { background.begin(count: total) }
        pump()
    }

    func cancel() {
        wasCancelled = true
        for task in running.values { task.cancel() }
        for job in waiting { status[job.track.id] = nil }
        waiting = []
        (total, saved, failed) = (0, 0, 0)
        if running.isEmpty { background.end(success: false) }
    }

    /// Oculta el resumen cuando ya no queda nada en curso.
    func dismiss() {
        if !isRunning { clear() }
    }

    private func clear() {
        (total, saved, failed) = (0, 0, 0)
        status = [:]
        reserved = []
        wasCancelled = false
    }

    private func isBusy(_ id: String) -> Bool {
        switch status[id] {
        case .waiting, .active: true
        case .failed, nil: false
        }
    }

    private func pump() {
        while running.count < parallel, !waiting.isEmpty {
            let job = waiting.removeFirst()
            status[job.track.id] = .active(0)
            running[job.track.id] = Task { await run(job) }
        }
    }

    private func run(_ job: Job) async {
        let id = job.track.id
        do {
            let data = try await make(job.track) { [weak self] value in
                await self?.report(id, value)
            }
            try Task.checkCancellation()
            try await Self.write(data, job)
            library.add(job.track, path: job.path, folder: job.folder, source: job.source, info: job.info)
            status[id] = nil
            if !Task.isCancelled { saved += 1 }
        } catch {
            if Task.isCancelled || error is CancellationError {
                status[id] = nil
            } else {
                fail(id, error)
            }
        }
        running[id] = nil
        pump()
        reportBackground()
        if !isRunning { background.end(success: !wasCancelled && failed == 0) }
    }

    nonisolated private static func write(_ data: Data, _ job: Job) async throws {
        try job.folder.write(data, to: job.path)
    }

    private func fail(_ id: String, _ error: Error) {
        let message = (error as? MusichartError)?.localizedDescription ?? "No se pudo guardar. Revisa el espacio y la carpeta elegida."
        status[id] = .failed(message)
        failed += 1
        // Sin conexión o con YouTube limitando, insistir con el resto solo empeora las cosas.
        guard let known = error as? MusichartError, known == .offline || known == .busy else { return }
        for job in waiting { status[job.track.id] = .failed(message) }
        failed += waiting.count
        waiting = []
    }

    private func report(_ id: String, _ value: Double) {
        guard case .active = status[id] else { return }
        status[id] = .active(value)
        reportBackground()
    }

    private func reportBackground() {
        background.update(done: saved + failed, total: total, fraction: progress)
    }
}
