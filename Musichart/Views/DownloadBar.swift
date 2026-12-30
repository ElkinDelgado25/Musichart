import SwiftUI

/// Avance de la tanda, sobre la barra de pestañas.
struct DownloadBar: View {
    @Environment(DownloadCenter.self) private var downloads

    var body: some View {
        HStack(spacing: 12) {
            if downloads.isRunning {
                ProgressRing(value: downloads.progress)
            } else {
                Image(systemName: downloads.failed == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(downloads.failed == 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.orange))
            }
            Text(message)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
            Button(downloads.isRunning ? "Detener descarga" : "Cerrar", systemImage: "xmark") {
                if downloads.isRunning { downloads.cancel() } else { downloads.dismiss() }
            }
            .labelStyle(.iconOnly)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .animation(.default, value: message)
    }

    private var message: String {
        let done = downloads.saved + downloads.failed
        if downloads.isRunning { return "Descargando \(min(done + 1, downloads.total)) de \(downloads.total)" }
        let saved = "\(downloads.saved) \(downloads.saved == 1 ? "canción guardada" : "canciones guardadas")"
        return downloads.failed == 0 ? saved : "\(saved), \(downloads.failed) con error"
    }
}

struct ProgressRing: View {
    let value: Double

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 3)
            Circle()
                .trim(from: 0, to: max(0.03, value))
                .stroke(.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 20, height: 20)
        .animation(.smooth, value: value)
        .accessibilityElement()
        .accessibilityLabel("Descargando")
        .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
    }
}
