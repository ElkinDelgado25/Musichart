import Foundation

enum MP3Tag {
    static func make(_ tags: SongFile.Tags) -> Data {
        var frames = text("TIT2", tags.title) + text("TPE1", tags.artist) + text("TALB", tags.album)
        if tags.album != nil { frames += text("TPE2", tags.artist) }
        if let number = tags.trackNumber {
            let track = tags.trackCount.map { "\(number)/\($0)" } ?? String(number)
            frames += text("TRCK", track)
        }
        if let cover = tags.cover, !cover.isEmpty {
            let isPNG = cover.starts(with: [0x89, 0x50, 0x4E, 0x47])
            let mime = isPNG ? "image/png" : "image/jpeg"
            let description = Data([0]) + Data(mime.utf8) + Data([0, 3, 0])
            frames += frame("APIC", description + cover)
        }
        guard !frames.isEmpty, frames.count <= 0x0FFF_FFFF else { return Data() }

        let size = frames.count
        let syncsafe = [21, 14, 7, 0].map { UInt8((size >> $0) & 0x7F) }
        return Data("ID3".utf8) + Data([3, 0, 0]) + Data(syncsafe) + frames
    }

    private static func text(_ name: String, _ value: String?) -> Data {
        guard let value, !value.isEmpty, let utf16 = value.data(using: .utf16LittleEndian) else { return Data() }
        return frame(name, Data([1, 0xFF, 0xFE]) + utf16)
    }

    private static func frame(_ name: String, _ content: Data) -> Data {
        let size = withUnsafeBytes(of: UInt32(content.count).bigEndian) { Data($0) }
        return Data(name.utf8) + size + Data([0, 0]) + content
    }
}
