import Foundation

struct SyncedLyrics: Equatable, Sendable {
    struct Word: Equatable, Sendable {
        let text: String
        let start: TimeInterval?
    }

    struct Line: Equatable, Sendable {
        let start: TimeInterval
        let words: [Word]

        var text: String { words.map(\.text).joined(separator: " ") }
    }

    struct Frame: Equatable, Sendable {
        let line: Int
        let word: Int?
    }

    let lines: [Line]

    var estimatesWordTiming: Bool {
        lines.contains { $0.words.contains { $0.start == nil } }
    }

    init?(lrc: String) {
        let input = lrc.trimmingCharacters(in: CharacterSet(charactersIn: "\u{feff}"))
        let sourceLines = input.components(separatedBy: .newlines)
        let offset = Self.offset(in: sourceLines)
        var lines: [Line] = []

        for raw in sourceLines {
            var content = raw.trimmingCharacters(in: .whitespaces)
            var starts: [TimeInterval] = []
            while let stamp = Self.lineStamp.firstMatch(in: content, range: NSRange(content.startIndex..., in: content)),
                  let start = Self.seconds(stamp, in: content),
                  let range = Range(stamp.range, in: content) {
                starts.append(start)
                content = String(content[range.upperBound...])
            }

            guard let firstStart = starts.first else { continue }
            let words = Self.words(in: content)
            guard !words.isEmpty else { continue }

            for start in starts {
                let lineStart = max(0, start + offset)
                let adjustment = start - firstStart + offset
                lines.append(Line(start: lineStart, words: words.map { word in
                    Word(text: word.text, start: word.start.map { max(lineStart, $0 + adjustment) })
                }))
            }
        }

        guard !lines.isEmpty else { return nil }
        self.lines = lines.sorted { $0.start < $1.start }
    }

    func frame(at position: TimeInterval, duration: TimeInterval) -> Frame {
        guard position.isFinite,
              let index = lines.lastIndex(where: { $0.start <= position }) else {
            return Frame(line: 0, word: nil)
        }

        let line = lines[index]
        let end: TimeInterval
        if lines.indices.contains(index + 1) {
            end = lines[index + 1].start
        } else if duration.isFinite, duration > line.start {
            end = duration
        } else {
            end = line.start + max(2, Double(line.words.count) * 0.45)
        }

        var active: Int?
        var firstWord = 0
        var start = line.words[0].start ?? line.start

        for nextWord in 1...line.words.count {
            let nextStart = nextWord == line.words.count ? end : line.words[nextWord].start
            guard let nextStart else { continue }

            if position >= start {
                let count = nextWord - firstWord
                let span = max(0.001, nextStart - start)
                let fraction = min(1, (position - start) / span)
                active = firstWord + min(count - 1, Int(fraction * Double(count)))
            }
            firstWord = nextWord
            start = nextStart
        }

        return Frame(line: index, word: active)
    }

    private static let lineStamp = try! NSRegularExpression(pattern: #"^\[(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?\]"#)
    private static let wordStamp = try! NSRegularExpression(pattern: #"<(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?>"#)

    private static func offset(in lines: [String]) -> TimeInterval {
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces).lowercased()
            guard line.hasPrefix("[offset:"), line.hasSuffix("]"),
                  let milliseconds = Double(line.dropFirst(8).dropLast().trimmingCharacters(in: .whitespaces)),
                  milliseconds.isFinite else { continue }
            return milliseconds / 1_000
        }
        return 0
    }

    private static func seconds(_ match: NSTextCheckingResult, in text: String) -> TimeInterval? {
        guard let minuteRange = Range(match.range(at: 1), in: text),
              let secondRange = Range(match.range(at: 2), in: text),
              let minutes = Double(text[minuteRange]),
              let seconds = Double(text[secondRange]) else { return nil }
        let fraction = Range(match.range(at: 3), in: text)
            .flatMap { Double("0." + text[$0]) } ?? 0
        return minutes * 60 + seconds + fraction
    }

    private static func words(in text: String) -> [Word] {
        let matches = wordStamp.matches(in: text, range: NSRange(text.startIndex..., in: text))
        var words: [Word] = []
        var cursor = text.startIndex
        var start: TimeInterval?

        func append(_ segment: Substring, at start: TimeInterval?) {
            for (index, word) in segment.split(whereSeparator: \.isWhitespace).enumerated() {
                words.append(Word(text: String(word), start: index == 0 ? start : nil))
            }
        }

        for match in matches {
            guard let range = Range(match.range, in: text) else { continue }
            append(text[cursor..<range.lowerBound], at: start)
            cursor = range.upperBound
            start = seconds(match, in: text)
        }
        append(text[cursor...], at: start)
        return words
    }
}
