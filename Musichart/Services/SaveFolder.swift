import Foundation

/// Carpeta raíz donde quedan las canciones: la de la app en Archivos u otra elegida por la persona.
struct SaveFolder: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    var bookmark: Data?

    static let local = SaveFolder(id: "local", name: "En mi iPhone", bookmark: nil)

    init(id: String, name: String, bookmark: Data?) {
        self.id = id
        self.name = name
        self.bookmark = bookmark
    }

    /// - Parameter picked: carpeta recién elegida en el selector de Archivos.
    init(picked: URL) throws {
        let granted = picked.startAccessingSecurityScopedResource()
        defer { if granted { picked.stopAccessingSecurityScopedResource() } }
        self.init(
            id: UUID().uuidString,
            name: picked.lastPathComponent,
            bookmark: try picked.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        )
    }

    func url() throws -> URL {
        try FolderAccess.shared.url(for: self)
    }

    func write(_ data: Data, to path: String) throws {
        try placeFile(at: path) { try data.write(to: $0, options: .atomic) }
    }

    func copy(_ source: URL, to path: String) throws {
        try placeFile(at: path) { try FileManager.default.copyItem(at: source, to: $0) }
    }

    private func placeFile(at path: String, stage: (URL) throws -> Void) throws {
        let target = try url().appendingPathComponent(path)
        let files = FileManager.default
        try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        var blocked: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(writingItemAt: target, options: [], error: &blocked) { url in
            let staging = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).partial")
            defer { try? files.removeItem(at: staging) }
            do {
                try stage(staging)
                try files.moveItem(at: staging, to: url)
            } catch {
                failure = error
            }
        }
        if let blocked { throw blocked }
        if let failure { throw failure }
    }

    func remove(_ path: String) throws {
        let target = try url().appendingPathComponent(path)
        guard FileManager.default.fileExists(atPath: target.path) else { return }
        try FileManager.default.removeItem(at: target)
        let parent = target.deletingLastPathComponent()
        if parent != (try url()), try FileManager.default.contentsOfDirectory(atPath: parent.path).isEmpty {
            try FileManager.default.removeItem(at: parent)
        }
    }
}

/// Mantiene abierto el permiso de cada carpeta externa mientras la app vive,
/// para poder escribir en segundo plano y compartir los archivos.
private final class FolderAccess: @unchecked Sendable {
    static let shared = FolderAccess()

    private let lock = NSLock()
    private var opened: [String: URL] = [:]

    func url(for folder: SaveFolder) throws -> URL {
        guard let bookmark = folder.bookmark else {
            return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        }
        lock.lock()
        defer { lock.unlock() }
        if let url = opened[folder.id] { return url }
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
        opened[folder.id] = url
        return url
    }
}
