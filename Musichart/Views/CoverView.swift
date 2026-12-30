import SwiftUI
import UIKit

/// Portada recortada al centro; muestra una funda mientras llega la imagen.
struct CoverView: View {
    let cover: URL?
    let seed: Int
    /// Tamaño que se pide, en píxeles.
    var side = 160
    var file: URL?

    @State private var image: UIImage?

    var body: some View {
        // El color ocupa el espacio asignado y la imagen se ajusta a él sin deformarlo.
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Sleeve(seed: seed)
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: file ?? cover) {
                image = nil
                if let file, let embedded = await ImageStore.artwork(from: file, side: side) {
                    if !Task.isCancelled { image = embedded }
                } else {
                    let picture = await ImageStore.image(from: CoverSource.preview(cover, side: side))
                    if !Task.isCancelled { image = picture }
                }
            }
    }
}

enum ImageStore {
    private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 400
        return cache
    }()

    private static let artworkCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 40 * 1024 * 1024
        return cache
    }()

    static func artwork(from file: URL, side: Int = 1000) async -> UIImage? {
        let key = "\(file.absoluteString)#\(side)" as NSString
        if let image = artworkCache.object(forKey: key) { return image }
        guard let image = await LocalAudio.artwork(at: file, side: side) else { return nil }
        artworkCache.setObject(image, forKey: key, cost: Int(image.size.width * image.size.height) * 4)
        return image
    }

    static func image(from options: [URL]) async -> UIImage? {
        for url in options {
            if let known = cache.object(forKey: url as NSURL) { return known }
            guard let (data, _) = try? await Network.data(for: URLRequest(url: url)),
                  let image = UIImage(data: data)?.preparingForDisplay()
            else { continue }
            cache.setObject(image, forKey: url as NSURL)
            return image
        }
        return nil
    }

    /// Color de acento de una portada, o `nil` si es prácticamente gris.
    static func accent(of cover: URL?) async -> Color? {
        guard let image = await image(from: CoverSource.preview(cover, side: 160))?.cgImage else { return nil }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn, let color = Palette.accent(pixels: pixels) else { return nil }
        return Color(red: color.red, green: color.green, blue: color.blue)
    }
}
