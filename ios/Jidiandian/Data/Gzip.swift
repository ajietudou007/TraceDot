import Foundation
import zlib

/// gzip 压缩 / 解压（RFC 1952），与安卓 `GZIPOutputStream` / `GZIPInputStream` 完全互通。
enum Gzip {

    static func compress(_ data: Data) -> Data? {
        var strm = z_stream()
        let rc = deflateInit2_(&strm, Z_DEFAULT_COMPRESSION, Z_DEFLATED, 15 + 16, 8,
                               Z_DEFAULT_STRATEGY, zlibVersion(), Int32(MemoryLayout<z_stream>.size))
        guard rc == Z_OK else { return nil }
        defer { deflateEnd(&strm) }

        var out = Data()
        var outBuf = [UInt8](repeating: 0, count: 16 * 1024)
        var status: Int32 = Z_OK

        func pump() {
            outBuf.withUnsafeMutableBufferPointer { ob in
                strm.next_out = ob.baseAddress
                strm.avail_out = uInt(ob.count)
                status = deflate(&strm, Z_FINISH)
                let produced = ob.count - Int(strm.avail_out)
                if produced > 0 { out.append(ob.baseAddress!, count: produced) }
            }
        }

        if data.isEmpty {
            repeat { pump() } while status == Z_OK && strm.avail_out == 0
        } else {
            data.withUnsafeBytes { raw in
                strm.next_in = UnsafeMutablePointer(mutating: raw.bindMemory(to: Bytef.self).baseAddress)
                strm.avail_in = uInt(data.count)
                repeat { pump() } while status == Z_OK && strm.avail_out == 0
            }
        }
        return status == Z_STREAM_END ? out : nil
    }

    static func decompress(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var strm = z_stream()
        let rc = inflateInit2_(&strm, 15 + 32, zlibVersion(), Int32(MemoryLayout<z_stream>.size))
        guard rc == Z_OK else { return nil }
        defer { inflateEnd(&strm) }

        var out = Data()
        var outBuf = [UInt8](repeating: 0, count: 16 * 1024)
        var ok = false

        data.withUnsafeBytes { raw in
            strm.next_in = UnsafeMutablePointer(mutating: raw.bindMemory(to: Bytef.self).baseAddress)
            strm.avail_in = uInt(data.count)
            while true {
                var res: Int32 = Z_OK
                outBuf.withUnsafeMutableBufferPointer { ob in
                    strm.next_out = ob.baseAddress
                    strm.avail_out = uInt(ob.count)
                    res = inflate(&strm, Z_NO_FLUSH)
                    let produced = ob.count - Int(strm.avail_out)
                    if produced > 0 { out.append(ob.baseAddress!, count: produced) }
                }
                if res == Z_STREAM_END {
                    ok = true
                    break
                }
                if res != Z_OK && res != Z_BUF_ERROR { break }
                if res == Z_BUF_ERROR && strm.avail_in == 0 { break }
            }
        }
        return ok ? out : nil
    }
}
