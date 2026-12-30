import Foundation

/// Color de acento de una portada, siempre con contraste suficiente para texto blanco encima.
enum Palette {
    struct RGB: Equatable, Sendable {
        var red: Double
        var green: Double
        var blue: Double

        var luminance: Double {
            func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        var contrastWithWhite: Double { 1.05 / (luminance + 0.05) }
    }

    /// - Parameter pixels: bytes RGBA consecutivos.
    static func accent(pixels: [UInt8]) -> RGB? {
        var bins = Array(repeating: (weight: 0.0, red: 0.0, green: 0.0, blue: 0.0), count: 18)
        for at in stride(from: 0, to: pixels.count - 3, by: 4) {
            let (r, g, b) = (Double(pixels[at]) / 255, Double(pixels[at + 1]) / 255, Double(pixels[at + 2]) / 255)
            let high = max(r, g, b)
            let spread = high - min(r, g, b)
            guard high > 0.18, spread / high > 0.28 else { continue }
            let bin = min(17, Int(hue(r, g, b, high, spread) * 18))
            bins[bin].weight += spread
            bins[bin].red += r * spread
            bins[bin].green += g * spread
            bins[bin].blue += b * spread
        }
        guard let best = bins.max(by: { $0.weight < $1.weight }), best.weight > Double(pixels.count / 4) * 0.012 else { return nil }
        var color = RGB(red: best.red / best.weight, green: best.green / best.weight, blue: best.blue / best.weight)
        while color.contrastWithWhite < 4.5 {
            color = RGB(red: color.red * 0.96, green: color.green * 0.96, blue: color.blue * 0.96)
        }
        return color
    }

    private static func hue(_ r: Double, _ g: Double, _ b: Double, _ high: Double, _ spread: Double) -> Double {
        let sector = high == r ? (g - b) / spread : high == g ? 2 + (b - r) / spread : 4 + (r - g) / spread
        return (sector < 0 ? sector + 6 : sector) / 6
    }
}
