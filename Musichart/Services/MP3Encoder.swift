import Foundation
import lame

final class MP3Encoder {
    private let handle: OpaquePointer
    private var buffer: [UInt8]
    private var frames = Data()

    init(sampleRate: Int32, channels: Int32, frameCapacity: Int) throws {
        guard (1...2).contains(channels), let handle = lame_init() else { throw MusichartError.mp3Encoding }
        lame_set_debugf(handle, nil)
        lame_set_bWriteVbrTag(handle, 1)
        lame_set_write_id3tag_automatic(handle, 0)
        guard lame_set_in_samplerate(handle, sampleRate) == 0,
              lame_set_num_channels(handle, channels) == 0,
              lame_set_VBR(handle, vbr_default) == 0,
              lame_set_VBR_q(handle, 2) == 0,
              lame_init_params(handle) == 0 else {
            lame_close(handle)
            throw MusichartError.mp3Encoding
        }
        self.handle = handle
        buffer = [UInt8](repeating: 0, count: frameCapacity * 5 / 4 + 7200)
    }

    deinit { lame_close(handle) }

    func append(left: UnsafePointer<Float>, right: UnsafePointer<Float>, count: Int32) throws {
        let written = buffer.withUnsafeMutableBufferPointer { output in
            lame_encode_buffer_ieee_float(handle, left, right, count, output.baseAddress, Int32(output.count))
        }
        guard written >= 0 else { throw MusichartError.mp3Encoding }
        frames.append(contentsOf: buffer.prefix(Int(written)))
    }

    func finish(tags: SongFile.Tags) throws -> Data {
        let written = buffer.withUnsafeMutableBufferPointer { output in
            lame_encode_flush(handle, output.baseAddress, Int32(output.count))
        }
        guard written >= 0 else { throw MusichartError.mp3Encoding }
        frames.append(contentsOf: buffer.prefix(Int(written)))
        guard !frames.isEmpty else { throw MusichartError.mp3Encoding }

        let headerSize = buffer.withUnsafeMutableBufferPointer { output in
            lame_get_lametag_frame(handle, output.baseAddress, output.count)
        }
        if headerSize > 0, headerSize <= buffer.count, headerSize <= frames.count {
            frames.replaceSubrange(0..<headerSize, with: buffer.prefix(headerSize))
        }
        return MP3Tag.make(tags) + frames
    }
}
