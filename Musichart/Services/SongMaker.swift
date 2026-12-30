import AVFoundation
import Foundation
import UIKit
import YouTubeKit

/// Prepara un MP3 con audio, datos y portada.
enum SongMaker {
    static func make(_ track: Track, progress: @escaping @Sendable (Double) async -> Void) async throws -> Data {
        async let cover = CoverStore.shared.cover(for: track)
        let sound = try await audio(for: track.id) { fraction in
            await progress(fraction * 0.9)
        }
        let tags = SongFile.Tags(
            title: track.title,
            artist: track.artist,
            album: track.album,
            trackNumber: track.trackNumber,
            trackCount: track.trackCount,
            cover: await cover
        )
        return try await encode(sound, tags: tags, progress: progress)
    }

    private static func encode(
        _ sound: Data,
        tags: SongFile.Tags,
        progress: @escaping @Sendable (Double) async -> Void
    ) async throws -> Data {
        try Task.checkCancellation()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: file) }
        try SongFile.make(from: sound, tags: .init(title: "", artist: "")).write(to: file)

        guard let audio = try? AVAudioFile(forReading: file, commonFormat: .pcmFormatFloat32, interleaved: false),
              audio.length > 0,
              let pcm = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 8192)
        else { throw MusichartError.mp3Encoding }
        let format = audio.processingFormat
        let encoder = try MP3Encoder(
            sampleRate: Int32(format.sampleRate.rounded()),
            channels: Int32(format.channelCount),
            frameCapacity: Int(pcm.frameCapacity)
        )
        let right = format.channelCount == 2 ? 1 : 0
        await progress(0.9)
        while audio.framePosition < audio.length {
            try Task.checkCancellation()
            do { try audio.read(into: pcm) } catch { throw MusichartError.mp3Encoding }
            guard pcm.frameLength > 0, let channels = pcm.floatChannelData else { throw MusichartError.mp3Encoding }
            try encoder.append(left: channels[0], right: channels[right], count: Int32(pcm.frameLength))
            await progress(0.9 + 0.1 * min(1, Double(audio.framePosition) / Double(audio.length)))
        }
        try Task.checkCancellation()
        return try encoder.finish(tags: tags)
    }

    private static func audio(for id: String, progress: @escaping @Sendable (Double) async -> Void) async throws -> Data {
        do {
            return try await Network.download(try await stream(for: id), progress: progress)
        } catch MusichartError.expiredLink {
            // Los enlaces de YouTube caducan; uno nuevo suele bastar.
            return try await Network.download(try await stream(for: id), progress: progress)
        }
    }

    private static func stream(for id: String) async throws -> URL {
        do {
            let streams = try await YouTube(videoID: id).streams
            let audio = streams.filterAudioOnly().filter { $0.fileExtension == .m4a }
            guard let best = audio.highestAudioBitrateStream() else { throw MusichartError.noAudio }
            try await best.waitUntilAvailable()
            return best.url
        } catch let error as YouTubeKitError {
            switch error {
            case .videoAgeRestricted: throw MusichartError.ageRestricted
            case .videoUnavailable, .videoPrivate, .membersOnly, .videoRegionBlocked, .recordingUnavailable, .liveStreamError:
                throw MusichartError.unavailable
            default: throw MusichartError.noAudio
            }
        } catch let error as URLError {
            throw error.code == .cancelled ? CancellationError() : MusichartError.offline
        }
    }
}

/// Portadas a tamaño completo. Las canciones de un álbum comparten la misma, así que se piden una vez.
private actor CoverStore {
    static let shared = CoverStore()

    private var recent: [(url: URL, work: Task<Data?, Never>)] = []

    func cover(for track: Track) async -> Data? {
        for url in CoverSource.full(for: track) {
            if let data = await image(at: url) { return data }
        }
        return nil
    }

    private func image(at url: URL) async -> Data? {
        if let known = recent.first(where: { $0.url == url }) { return await known.work.value }
        let work = Task<Data?, Never> {
            guard let (data, _) = try? await Network.data(for: URLRequest(url: url)) else { return nil }
            return Self.square(data)
        }
        recent.append((url, work))
        if recent.count > 6 { recent.removeFirst() }
        return await work.value
    }

    /// Conserva el original si ya es cuadrado; si no, recorta el centro sin reducirlo.
    private static func square(_ data: Data) -> Data? {
        guard let image = UIImage(data: data)?.cgImage else { return nil }
        let side = min(image.width, image.height)
        let isReady = data.starts(with: [0xFF, 0xD8]) || data.starts(with: [0x89, 0x50])
        if max(image.width, image.height) - side <= 4, isReady { return data }
        let area = CGRect(x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)
        return image.cropping(to: area).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.95) }
    }
}
