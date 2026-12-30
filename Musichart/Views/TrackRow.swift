import SwiftUI

struct TrackRow: View {
    enum Mark: Equatable {
        case plain
        case selected
        case unselected
        case saved
        case playing
        case progress(DownloadCenter.Status)
    }

    let track: Track
    let mark: Mark
    var file: URL?

    var body: some View {
        HStack(spacing: 12) {
            CoverView(cover: track.cover, seed: Sleeve.seed(for: track.id), file: file)
                .frame(width: 48, height: 48)
                .clipShape(.rect(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .lineLimit(1)
                if case .progress(.failed(let reason)) = mark {
                    Text(reason).font(.footnote).foregroundStyle(.red).lineLimit(2)
                } else {
                    Text(track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let duration = track.duration, mark == .selected || mark == .unselected {
                Text(Duration.seconds(duration).formatted(.time(pattern: duration >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            icon.frame(width: 24)
        }
        .padding(.vertical, 7)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(mark == .selected ? .isSelected : [])
    }

    @ViewBuilder private var icon: some View {
        switch mark {
        case .plain:
            EmptyView()
        case .selected:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint).font(.title3)
        case .unselected:
            Image(systemName: "circle").foregroundStyle(.tertiary).font(.title3)
        case .saved:
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.secondary).accessibilityLabel("Descargada")
        case .playing:
            Image(systemName: "waveform").foregroundStyle(.tint).accessibilityLabel("En reproducción")
        case .progress(.waiting):
            Image(systemName: "circle.dotted").foregroundStyle(.secondary).font(.title3).accessibilityLabel("En espera")
        case .progress(.active(let value)):
            ProgressRing(value: value)
        case .progress(.failed):
            Image(systemName: "arrow.clockwise").foregroundStyle(.red).fontWeight(.semibold).accessibilityLabel("Reintentar")
        }
    }
}
