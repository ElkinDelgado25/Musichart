import Foundation

/// YouTube entrega el audio en un MP4 fragmentado, pensado para streaming: algunos programas de Apple
/// lo muestran con el doble de duración. Aquí se reescribe como un M4A normal, sin recomprimir,
/// con los datos y la portada donde Apple Music los busca.
enum SongFile {
    struct Tags {
        var title: String
        var artist: String
        var album: String?
        var trackNumber: Int?
        var trackCount: Int?
        var cover: Data?
    }

    static func make(from source: Data, tags: Tags) throws -> Data {
        let audio = try Fragments(source)
        let ftyp = box("ftyp", Data("M4A ".utf8), be32(512), Data("M4A isommp42".utf8))
        // El índice va antes que el audio, así que su tamaño se conoce antes que sus posiciones.
        let size = moov(audio, tags, start: 0).count
        let start = ftyp.count + size + 8
        guard start + audio.byteCount <= Int(UInt32.max) else { throw MusichartError.badAudio }

        var file = Data(capacity: start + audio.byteCount)
        file.append(ftyp)
        file.append(moov(audio, tags, start: start))
        file.append(be32(8 + audio.byteCount))
        file.append(Data("mdat".utf8))
        for chunk in audio.chunks { file.append(source.subdata(in: chunk.range)) }
        return file
    }

    // MARK: Escribir

    private static func moov(_ audio: Fragments, _ tags: Tags, start: Int) -> Data {
        let samples = audio.chunks.flatMap(\.sizes)
        let durations = audio.chunks.flatMap(\.durations)
        let total = durations.reduce(0, +)
        let audible = max(0, total - audio.leadIn)
        let matrix = [0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x4000_0000].map(be32).joined()

        let mvhd = box("mvhd", be32(0), be32(0), be32(0), be32(audio.timescale), be32(audible), be32(0x10000),
                       be16(0x100), Data(count: 10), Data(matrix), Data(count: 24), be32(2))
        let tkhd = box("tkhd", be32(7), be32(0), be32(0), be32(1), be32(0), be32(audible), Data(count: 8),
                       be16(0), be16(0), be16(0x100), be16(0), Data(matrix), be32(0), be32(0))
        // El codificador añade un instante de silencio al principio; la lista de edición lo salta.
        let edts = box("edts", box("elst", be32(0), be32(1), be32(audible), be32(audio.leadIn), be32(0x10000)))
        let mdhd = box("mdhd", be32(0), be32(0), be32(0), be32(audio.timescale), be32(total), be16(0x55C4), be16(0))
        let hdlr = box("hdlr", be32(0), be32(0), Data("soun".utf8), Data(count: 12), Data("SoundHandler\0".utf8))
        let dinf = box("dinf", box("dref", be32(0), be32(1), box("url ", be32(1))))

        let times = runs(durations)
        let stts = box("stts", be32(0), be32(times.count), times.reduce(into: Data()) { $0 += be32($1.count) + be32($1.value) })
        var layout = Data()
        var groups = 0
        var last = -1
        for (index, chunk) in audio.chunks.enumerated() where chunk.sizes.count != last {
            layout += be32(index + 1) + be32(chunk.sizes.count) + be32(1)
            groups += 1
            last = chunk.sizes.count
        }
        let stsc = box("stsc", be32(0), be32(groups), layout)
        let stsz = box("stsz", be32(0), be32(0), be32(samples.count), samples.reduce(into: Data()) { $0 += be32($1) })
        var position = start
        var offsets = Data()
        for chunk in audio.chunks {
            offsets += be32(position)
            position += chunk.range.count
        }
        let stco = box("stco", be32(0), be32(audio.chunks.count), offsets)

        let stbl = box("stbl", audio.description, stts, stsc, stsz, stco)
        let minf = box("minf", box("smhd", be32(0), be32(0)), dinf, stbl)
        let trak = box("trak", tkhd, edts, box("mdia", mdhd, hdlr, minf))
        return box("moov", mvhd, trak, box("udta", metadata(tags)))
    }

    private static func metadata(_ tags: Tags) -> Data {
        let copyright = Data([0xA9])
        func text(_ name: String, _ value: String?) -> Data {
            guard let value, !value.isEmpty else { return Data() }
            return box(copyright + Data(name.utf8), box("data", be32(1), be32(0), Data(value.utf8)))
        }
        var items = text("nam", tags.title) + text("ART", tags.artist) + text("alb", tags.album)
        if tags.album != nil, !tags.artist.isEmpty {
            items += box("aART", box("data", be32(1), be32(0), Data(tags.artist.utf8)))
        }
        if let number = tags.trackNumber {
            items += box("trkn", box("data", be32(0), be32(0), be16(0), be16(number), be16(tags.trackCount ?? 0), be16(0)))
        }
        if let cover = tags.cover {
            let isPNG = cover.starts(with: [0x89, 0x50, 0x4E, 0x47])
            items += box("covr", box("data", be32(isPNG ? 14 : 13), be32(0), cover))
        }
        let hdlr = box("hdlr", be32(0), be32(0), Data("mdirappl".utf8), Data(count: 9))
        return box("meta", be32(0), hdlr, box("ilst", items))
    }

    private static func runs(_ values: [Int]) -> [(count: Int, value: Int)] {
        values.reduce(into: []) { result, value in
            if result.last?.value == value { result[result.count - 1].count += 1 } else { result.append((1, value)) }
        }
    }

    private static func box(_ name: String, _ parts: Data...) -> Data {
        box(Data(name.utf8), parts.reduce(into: Data()) { $0.append($1) })
    }

    private static func box(_ name: Data, _ body: Data) -> Data {
        be32(8 + body.count) + name + body
    }

    private static func be32(_ value: Int) -> Data {
        withUnsafeBytes(of: UInt32(truncatingIfNeeded: value).bigEndian) { Data($0) }
    }

    private static func be16(_ value: Int) -> Data {
        withUnsafeBytes(of: UInt16(truncatingIfNeeded: value).bigEndian) { Data($0) }
    }
}

/// Lee un MP4 fragmentado con una sola pista de audio.
private struct Fragments {
    struct Chunk {
        var range: Range<Int>
        var sizes: [Int]
        var durations: [Int]
    }

    private(set) var timescale = 0
    private(set) var leadIn = 0
    private(set) var description = Data()
    private(set) var chunks: [Chunk] = []

    var byteCount: Int { chunks.reduce(0) { $0 + $1.range.count } }

    init(_ data: Data) throws {
        let reader = Reader(bytes: [UInt8](data))
        let top = try reader.boxes(in: 0..<reader.bytes.count)
        guard let moov = top.first(where: { $0.name == "moov" }) else { throw MusichartError.badAudio }

        let mdhd = try reader.find("trak/mdia/mdhd", in: moov.body)
        timescale = try reader.u32(mdhd.lowerBound + (reader.u8(mdhd.lowerBound) == 1 ? 20 : 12))
        if let elst = try? reader.find("trak/edts/elst", in: moov.body), try reader.u32(elst.lowerBound + 4) == 1 {
            let isLong = try reader.u8(elst.lowerBound) == 1
            let skip = try isLong ? reader.u32(elst.lowerBound + 20) : reader.u32(elst.lowerBound + 12)
            if skip < timescale { leadIn = skip }
        }
        let stbl = try reader.find("trak/mdia/minf/stbl", in: moov.body)
        guard let stsd = try reader.boxes(in: stbl).first(where: { $0.name == "stsd" }) else { throw MusichartError.badAudio }
        description = Data(reader.bytes[stsd.start..<stsd.body.upperBound])

        var usualDuration = 0
        var usualSize = 0
        if let trex = try? reader.find("mvex/trex", in: moov.body) {
            usualDuration = try reader.u32(trex.lowerBound + 12)
            usualSize = try reader.u32(trex.lowerBound + 16)
        }
        for moof in top where moof.name == "moof" {
            for traf in try reader.boxes(in: moof.body) where traf.name == "traf" {
                try read(traf.body, moof: moof.start, reader, usualDuration, usualSize)
            }
        }
        guard timescale > 0, !chunks.isEmpty else { throw MusichartError.badAudio }
    }

    private mutating func read(_ traf: Range<Int>, moof: Int, _ reader: Reader, _ usualDuration: Int, _ usualSize: Int) throws {
        var base = moof
        var duration = usualDuration
        var size = usualSize
        var end = moof
        for item in try reader.boxes(in: traf) {
            var at = item.body.lowerBound + 4
            let flags = try reader.u32(item.body.lowerBound) & 0xFFFFFF
            func next() throws -> Int {
                defer { at += 4 }
                return try reader.u32(at)
            }
            if item.name == "tfhd" {
                _ = try next()
                if flags & 0x1 != 0 { base = try next() << 32 | next() }
                if flags & 0x2 != 0 { _ = try next() }
                if flags & 0x8 != 0 { duration = try next() }
                if flags & 0x10 != 0 { size = try next() }
                end = base
            } else if item.name == "trun" {
                let count = try next()
                var start = end
                if flags & 0x1 != 0 { start = base + Int(Int32(truncatingIfNeeded: try next())) }
                if flags & 0x4 != 0 { _ = try next() }
                var sizes: [Int] = []
                var durations: [Int] = []
                for _ in 0..<count {
                    durations.append(flags & 0x100 != 0 ? try next() : duration)
                    sizes.append(flags & 0x200 != 0 ? try next() : size)
                    if flags & 0x400 != 0 { _ = try next() }
                    if flags & 0x800 != 0 { _ = try next() }
                }
                end = start + sizes.reduce(0, +)
                guard start >= 0, start <= end, end <= reader.bytes.count else { throw MusichartError.badAudio }
                if count > 0 { chunks.append(Chunk(range: start..<end, sizes: sizes, durations: durations)) }
            }
        }
    }

    private struct Reader {
        struct Box {
            var name: String
            var start: Int
            var body: Range<Int>
        }

        let bytes: [UInt8]

        func u8(_ at: Int) throws -> Int {
            guard bytes.indices.contains(at) else { throw MusichartError.badAudio }
            return Int(bytes[at])
        }

        func u32(_ at: Int) throws -> Int {
            guard at >= 0, at + 4 <= bytes.count else { throw MusichartError.badAudio }
            return Int(bytes[at]) << 24 | Int(bytes[at + 1]) << 16 | Int(bytes[at + 2]) << 8 | Int(bytes[at + 3])
        }

        func boxes(in range: Range<Int>) throws -> [Box] {
            var found: [Box] = []
            var at = range.lowerBound
            while at + 8 <= range.upperBound {
                var size = try u32(at)
                var head = 8
                if size == 1 {
                    size = try u32(at + 8) << 32 | u32(at + 12)
                    head = 16
                } else if size == 0 {
                    size = range.upperBound - at
                }
                guard size >= head, size <= range.upperBound - at else { throw MusichartError.badAudio }
                let name = String(decoding: bytes[at + 4..<at + 8], as: UTF8.self)
                found.append(Box(name: name, start: at, body: at + head..<at + size))
                at += size
            }
            return found
        }

        func find(_ path: String, in range: Range<Int>) throws -> Range<Int> {
            try path.split(separator: "/").reduce(range) { range, name in
                guard let box = try boxes(in: range).first(where: { $0.name == name }) else { throw MusichartError.badAudio }
                return box.body
            }
        }
    }
}
