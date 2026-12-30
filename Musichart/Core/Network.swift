import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum Network {
    static func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw MusichartError.server(0) }
            switch http.statusCode {
            case 200..<300: return (data, http)
            case 403: throw MusichartError.expiredLink
            case 404: throw MusichartError.notFound
            case 429: throw MusichartError.busy
            default: throw MusichartError.server(http.statusCode)
            }
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw MusichartError.offline
        }
    }

    /// Reúne tramos consecutivos y comprueba que correspondan al mismo archivo.
    static func download(_ url: URL, step: Int = 1 << 20, progress: (Double) async -> Void) async throws -> Data {
        guard step > 0 else { throw MusichartError.badAudio }
        var file = Data()
        var total: Int?
        while file.count < (total ?? Int.max) {
            try Task.checkCancellation()
            var request = URLRequest(url: url)
            request.timeoutInterval = 40
            request.setValue("bytes=\(file.count)-\(file.count + step - 1)", forHTTPHeaderField: "Range")
            let (part, response) = try await data(for: request)
            guard !part.isEmpty else { throw MusichartError.badAudio }
            if response.statusCode == 200 {
                guard total == nil || total == part.count else { throw MusichartError.badAudio }
                await progress(1)
                return part
            }
            guard response.statusCode == 206,
                  let size = rangeTotal(
                      response.value(forHTTPHeaderField: "Content-Range"),
                      start: file.count, count: part.count, expecting: total
                  )
            else { throw MusichartError.badAudio }
            total = size
            file.append(part)
            await progress(Double(file.count) / Double(size))
        }
        return file
    }

    static func rangeTotal(_ header: String?, start: Int, count: Int, expecting total: Int?) -> Int? {
        guard let header, header.hasPrefix("bytes "), count > 0 else { return nil }
        let rangeAndSize = header.dropFirst(6).split(separator: "/", omittingEmptySubsequences: false)
        guard rangeAndSize.count == 2, let size = Int(rangeAndSize[1]), total == nil || total == size else { return nil }
        let bounds = rangeAndSize[0].split(separator: "-", omittingEmptySubsequences: false)
        guard bounds.count == 2, let from = Int(bounds[0]), let to = Int(bounds[1]),
              from == start, from >= 0, to >= from, to < size, to - from + 1 == count
        else { return nil }
        return size
    }
}
