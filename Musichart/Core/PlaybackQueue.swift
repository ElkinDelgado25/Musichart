import Foundation

struct PlaybackItem: Identifiable, Equatable, Sendable {
    let track: Track
    let url: URL

    var id: String { track.id }
}

struct PlaybackQueue {
    enum RepeatMode {
        case off, all, one

        var next: Self {
            switch self {
            case .off: .all
            case .all: .one
            case .one: .off
            }
        }
    }

    private var original: [PlaybackItem] = []
    private(set) var items: [PlaybackItem] = []
    private(set) var index = 0
    private(set) var isShuffled = false
    var repeatMode: RepeatMode = .off

    var current: PlaybackItem? { items.indices.contains(index) ? items[index] : nil }

    mutating func load(_ input: [PlaybackItem], startingAt id: String?) {
        var seen = Set<String>()
        original = input.filter { seen.insert($0.id).inserted }
        let start = original.first { $0.id == id } ?? original.first
        if isShuffled, let start {
            items = [start] + original.filter { $0.id != start.id }.shuffled()
            index = 0
        } else {
            items = original
            index = items.firstIndex { $0.id == start?.id } ?? 0
        }
    }

    @discardableResult
    mutating func select(_ id: String) -> PlaybackItem? {
        guard let position = items.firstIndex(where: { $0.id == id }) else { return nil }
        index = position
        return current
    }

    mutating func toggleShuffle() {
        isShuffled.toggle()
        guard let current else { return }
        let played = items.prefix(index)
        if isShuffled {
            let remaining = Set(items.dropFirst(index + 1).map(\.id))
            items = Array(played) + [current] + original.filter { remaining.contains($0.id) }.shuffled()
        } else {
            items = original
            index = items.firstIndex { $0.id == current.id } ?? 0
        }
    }

    var hasNext: Bool {
        index + 1 < items.count || (repeatMode == .all && !items.isEmpty)
    }

    @discardableResult
    mutating func advance(automatic: Bool) -> PlaybackItem? {
        if automatic && repeatMode == .one { return current }
        guard hasNext else { return nil }
        index = (index + 1) % items.count
        return current
    }

    @discardableResult
    mutating func previous() -> PlaybackItem? {
        guard !items.isEmpty else { return nil }
        if index > 0 {
            index -= 1
        } else if repeatMode == .all {
            index = items.count - 1
        }
        return current
    }
}
