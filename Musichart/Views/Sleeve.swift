import SwiftUI

/// Funda de disco geométrica: llena el muro inicial y sustituye a las portadas mientras cargan.
struct Sleeve: View {
    let seed: Int

    private static let inks: [(UInt32, UInt32, UInt32)] = [
        (0xF2452E, 0xFFD9B8, 0x7A1220), (0x1F3FD6, 0xFFC53D, 0xEEF1FF), (0xF7B32B, 0xD7263D, 0x2B1A4F),
        (0x0F8F6F, 0xF4EFE2, 0xFF7A59), (0x4B1D52, 0xFF5C8A, 0xFFD166), (0xEFE7DA, 0xE4572E, 0x17324D),
        (0x17324D, 0x7FD1AE, 0xF9DC5C), (0xFF8FAB, 0x5B1A8B, 0xFFF3F6), (0x111827, 0xFF3B5C, 0xF5F5F7),
        (0x79B8FF, 0x0B2A6B, 0xFFF27A),
    ]

    /// La misma canción recibe siempre la misma funda.
    static func seed(for text: String) -> Int {
        text.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
    }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 100, y: size.height / 100)
            let ink = Self.inks[(seed * 7 + seed / Self.inks.count) % Self.inks.count]
            let (base, first, second) = (Color(hex: ink.0), Color(hex: ink.1), Color(hex: ink.2))
            context.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: .color(base))
            Self.draw(seed * 5 % 9, in: context, base, first, second)
        }
        .accessibilityHidden(true)
    }

    private static func disc(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private static func draw(_ motif: Int, in context: GraphicsContext, _ base: Color, _ first: Color, _ second: Color) {
        switch motif {
        case 0: // Anillos
            for i in 0..<6 {
                context.fill(disc(62, 58, 62 - Double(i) * 10), with: .color([first, base, second][i % 3]))
            }
        case 1: // Medias lunas
            for i in 0..<3 {
                var path = Path()
                path.addArc(center: CGPoint(x: 50, y: 40 + i * 25), radius: 36, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                path.closeSubpath()
                context.fill(path, with: .color(i % 2 == 0 ? first : second))
            }
        case 2: // Cuartos
            for i in 0..<4 {
                let corner = CGPoint(x: (i % 2) * 50, y: (i / 2) * 50)
                var path = Path()
                path.move(to: corner)
                path.addArc(center: corner, radius: 50, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
                path.closeSubpath()
                context.fill(path, with: .color(i % 3 == 0 ? first : second))
            }
        case 3: // Rayos
            for i in 0..<12 {
                let angles = [Double(i) * 15, Double(i) * 15 + 7.5].map { $0 * .pi / 180 }
                var path = Path()
                path.move(to: CGPoint(x: 50, y: 104))
                for angle in angles { path.addLine(to: CGPoint(x: 50 + 130 * cos(angle), y: 104 - 130 * sin(angle))) }
                path.closeSubpath()
                context.fill(path, with: .color(first))
            }
        case 4: // Onda de sonido
            for (i, height) in [16.0, 34, 56, 28, 72, 46, 80, 38, 60, 26, 14].enumerated() {
                let bar = CGRect(x: 10 + Double(i) * 7.4, y: 50 - height / 2, width: 4.4, height: height)
                context.fill(Path(roundedRect: bar, cornerRadius: 2.2), with: .color(i % 4 == 2 ? second : first))
            }
        case 5: // Vinilo
            context.fill(disc(100, 50, 46), with: .color(second))
            for i in 0..<4 { context.stroke(disc(100, 50, 40 - Double(i) * 6), with: .color(base), lineWidth: 0.9) }
            context.fill(disc(100, 50, 13), with: .color(first))
        case 6: // Escalera
            for i in 0..<5 {
                let step = CGRect(x: i * 20, y: 80 - i * 18, width: 20, height: 100)
                context.fill(Path(step), with: .color(i == 3 ? second : first))
            }
        case 7: // Eclipse
            context.fill(disc(38, 50, 28), with: .color(first))
            var overlap = context
            overlap.blendMode = .multiply
            overlap.fill(disc(62, 50, 28), with: .color(second))
        default: // Horizonte
            context.fill(disc(38, 42, 27), with: .color(first))
            context.fill(Path(CGRect(x: 0, y: 78, width: 100, height: 9)), with: .color(second))
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum MusichartColor {
    static let accent = Color(hex: 0xC51C46)
    static let night = Color(hex: 0x171630)
}

/// Las dimensiones de las fundas dependen del espacio disponible en la pantalla.
struct SleeveWall: View {
    let covers: [URL]

    var body: some View {
        GeometryReader { viewport in
            let side = max(68, viewport.size.width * 0.3)
            let gap: CGFloat = 9
            let columns = max(5, Int(ceil(viewport.size.width / (side + gap))) + 2)
            let rows = max(4, Int(ceil(viewport.size.height / (side + gap))) + 2)
            VStack(spacing: gap) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<columns, id: \.self) { column in
                            tile(row * columns + column, side: side)
                        }
                    }
                    .offset(x: row.isMultiple(of: 2) ? -side * 0.18 : side * 0.12)
                }
            }
            .fixedSize()
            .rotationEffect(.degrees(-9))
            .position(x: viewport.size.width * 0.48, y: viewport.size.height * 0.42)
        }
        .clipped()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func tile(_ index: Int, side: CGFloat) -> some View {
        let slot = index * 7 % 30
        return CoverView(cover: slot < covers.count ? covers[slot] : nil, seed: index + 3, side: Int(side * 3))
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: 9))
    }
}
