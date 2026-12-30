import AVFoundation
import Foundation
import ImageIO
import UIKit

enum LocalAudio {
    static func track(from url: URL) async throws -> Track {
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let asset = AVURLAsset(url: url)
        guard !(try await asset.loadTracks(withMediaType: .audio)).isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let metadata = (try? await asset.load(.commonMetadata)) ?? []
        let title = await text(.commonIdentifierTitle, in: metadata)
        let artist = await text(.commonIdentifierArtist, in: metadata)
        let album = await text(.commonIdentifierAlbumName, in: metadata)
        let duration = (try? await asset.load(.duration))?.seconds
        return Track(
            id: "local-\(UUID().uuidString)",
            title: title ?? url.deletingPathExtension().lastPathComponent,
            artist: artist ?? "",
            album: album,
            duration: duration.flatMap { $0.isFinite && $0 >= 0 && $0 < Double(Int.max) ? Int($0) : nil }
        )
    }

    static func artwork(at url: URL, side: Int) async -> UIImage? {
        guard url.isFileURL,
              let metadata = try? await AVURLAsset(url: url).load(.commonMetadata),
              let item = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierArtwork).first,
              let data = try? await item.load(.dataValue),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side,
              ] as CFDictionary)
        else { return nil }
        return UIImage(cgImage: thumbnail)
    }

    static func copy(_ url: URL, to path: String, in folder: SaveFolder) async throws {
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinationError) { item in
            do { try folder.copy(item, to: path) } catch { copyError = error }
        }
        if let coordinationError { throw coordinationError }
        if let copyError { throw copyError }
    }

    private static func text(_ identifier: AVMetadataIdentifier, in metadata: [AVMetadataItem]) async -> String? {
        guard let item = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: identifier).first,
              let value = try? await item.load(.stringValue)
        else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
