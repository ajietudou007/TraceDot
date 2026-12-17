import Foundation
import UIKit

/// 电子水牌 GIF89a 动图编码器（600px 宽、10 fps、循环播放；中位切分全局调色板 + LZW）
enum ElecGifEncoder {
    private static let gifW = 600
    private static let fps = 10

    static func encode(tplId: String, fields: [String: String], onProgress: ((Int) -> Void)? = nil) -> Data {
        let t = ElecCatalog.templates.first { $0.id == tplId } ?? ElecCatalog.templates[0]
        let cnDur = ElecRenderer.num(fields, "cnDur", 10)
        let enDur = ElecRenderer.num(fields, "enDur", 10)
        let cnMs = Int64(cnDur * 1000)
        let enMs = Int64(enDur * 1000)
        let secs = cnDur + enDur
        let frames = max(10, Int((secs * CGFloat(fps)).rounded()))
        let gw = gifW
        let gh = max(1, Int((CGFloat(gw) * CGFloat(t.h) / CGFloat(t.w)).rounded()))
        let scale = CGFloat(gw) / CGFloat(t.w)

        var out = Data()
        out.append(contentsOf: [0x47, 0x49, 0x46, 0x38, 0x39, 0x61]) // GIF89a
        out.append(UInt8(gw & 255)); out.append(UInt8((gw >> 8) & 255))
        out.append(UInt8(gh & 255)); out.append(UInt8((gh >> 8) & 255))
        out.append(contentsOf: [0xF7, 0, 0])

        // 采样：中文段中段 + 英文段中段
        var samples: [Int] = []
        for st in [cnMs / 2, cnMs + enMs / 2] {
            let img = ElecRenderer.render(tplId: t.id, fields: fields, timeMs: st, staticMode: false, scale: scale)
            let px = pixels(of: img, width: gw, height: gh)
            var j = 0
            while j < px.count {
                samples.append(px[j] & 0xFFFFFF)
                j += 2
            }
        }
        let unique = Array(Set(samples))
        let palette: [Int]
        if unique.count <= 256 {
            var arr = [Int](repeating: 0, count: 256)
            for (k, c) in unique.enumerated() where k < 256 { arr[k] = c }
            palette = arr
        } else {
            palette = quantize(unique, maxColors: 256)
        }
        let lut = buildLut(palette)

        // 全局调色板
        var gct = [UInt8](repeating: 0, count: 768)
        for i in 0..<256 {
            let c = palette[i]
            gct[i * 3] = UInt8((c >> 16) & 255)
            gct[i * 3 + 1] = UInt8((c >> 8) & 255)
            gct[i * 3 + 2] = UInt8(c & 255)
        }
        out.append(contentsOf: gct)

        // NETSCAPE2.0 循环播放
        out.append(contentsOf: [0x21, 0xFF, 0x0B, 0x4E, 0x45, 0x54, 0x53, 0x43, 0x41, 0x50, 0x45, 0x32, 0x2E, 0x30, 0x03, 0x01, 0x00, 0x00, 0x00])

        let delay = max(1, Int((100.0 / Double(fps)).rounded()))
        let lzw = GifLzw()
        for i in 0..<frames {
            let ms = Int64(i * 1000 / fps)
            let img = ElecRenderer.render(tplId: t.id, fields: fields, timeMs: ms, staticMode: false, scale: scale)
            let px = pixels(of: img, width: gw, height: gh)
            var indices = [UInt8](repeating: 0, count: gw * gh)
            for (p, c) in px.enumerated() {
                let key = (((c >> 19) & 31) << 10) | (((c >> 11) & 31) << 5) | ((c >> 3) & 31)
                indices[p] = UInt8(lut[key] & 0xFF)
            }
            // Graphic Control Extension
            out.append(contentsOf: [0x21, 0xF9, 0x04, 0x04, UInt8(delay & 255), UInt8((delay >> 8) & 255), 0x00, 0x00])
            // Image Descriptor
            out.append(contentsOf: [0x2C, 0x00, 0x00, 0x00, 0x00, UInt8(gw & 255), UInt8((gw >> 8) & 255), UInt8(gh & 255), UInt8((gh >> 8) & 255), 0x00])
            lzw.write(indices, out: &out)
            if i % 5 == 0 || i == frames - 1 {
                onProgress?((i + 1) * 100 / frames)
            }
        }
        out.append(0x3B)
        return out
    }

    private static func pixels(of image: UIImage, width: Int, height: Int) -> [Int] {
        var buf = [UInt8](repeating: 0, count: width * height * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: &buf, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
            return [Int](repeating: 0, count: width * height)
        }
        UIGraphicsPushContext(ctx)
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        UIGraphicsPopContext()
        var out = [Int](repeating: 0, count: width * height)
        for i in 0..<(width * height) {
            let p = i * 4
            out[i] = 0xFF000000 | (Int(buf[p]) << 16) | (Int(buf[p + 1]) << 8) | Int(buf[p + 2])
        }
        return out
    }

    // MARK: - 中位切分调色板

    private static func quantize(_ pixels: [Int], maxColors: Int) -> [Int] {
        let sample = pixels.count > 24000 ? Array(pixels.prefix(24000)) : pixels
        var boxes: [[Int]] = [sample]
        while boxes.count < maxColors {
            var bi = -1
            var best: Int64 = -1
            var bestCh = 0
            for i in 0..<boxes.count {
                let b = boxes[i]
                if b.count < 2 { continue }
                var rmin = 255, rmax = 0, gmin = 255, gmax = 0, bmin = 255, bmax = 0
                for c in b {
                    let r = (c >> 16) & 255, g = (c >> 8) & 255, bl = c & 255
                    if r < rmin { rmin = r }; if r > rmax { rmax = r }
                    if g < gmin { gmin = g }; if g > gmax { gmax = g }
                    if bl < bmin { bmin = bl }; if bl > bmax { bmax = bl }
                }
                let rr = rmax - rmin, gr = gmax - gmin, br = bmax - bmin
                let ch: Int
                if rr >= gr && rr >= br { ch = 0 } else if gr >= br { ch = 1 } else { ch = 2 }
                let range = max(rr, gr, br)
                if range <= 0 { continue }
                let score = Int64(range) * Int64(min(b.count, 4096))
                if score > best {
                    best = score; bi = i; bestCh = ch
                }
            }
            if bi < 0 { break }
            let sorted = boxes[bi].sorted { a, b in
                switch bestCh {
                case 0: return ((a >> 16) & 255) < ((b >> 16) & 255)
                case 1: return ((a >> 8) & 255) < ((b >> 8) & 255)
                default: return (a & 255) < (b & 255)
                }
            }
            let mid = sorted.count / 2
            boxes.remove(at: bi)
            boxes.append(Array(sorted[0..<mid]))
            boxes.append(Array(sorted[mid..<sorted.count]))
        }
        var out = [Int](repeating: 0, count: maxColors)
        for i in 0..<min(boxes.count, maxColors) {
            let b = boxes[i]
            if b.isEmpty { continue }
            var sr = 0, sg = 0, sb = 0
            for c in b {
                sr += (c >> 16) & 255
                sg += (c >> 8) & 255
                sb += c & 255
            }
            let n = b.count
            out[i] = ((sr / n) << 16) | ((sg / n) << 8) | (sb / n)
        }
        return out
    }

    private static func buildLut(_ pal: [Int]) -> [Int] {
        var pr = [Int](repeating: 0, count: 256)
        var pg = [Int](repeating: 0, count: 256)
        var pb = [Int](repeating: 0, count: 256)
        for i in 0..<256 {
            pr[i] = (pal[i] >> 16) & 255
            pg[i] = (pal[i] >> 8) & 255
            pb[i] = pal[i] & 255
        }
        var lut = [Int](repeating: 0, count: 32768)
        for i in 0..<32768 {
            let r = ((i >> 10) & 31) * 8 + 4
            let g = ((i >> 5) & 31) * 8 + 4
            let b = (i & 31) * 8 + 4
            var best = Int.max
            var bi = 0
            for j in 0..<256 {
                let dr = r - pr[j], dg = g - pg[j], db = b - pb[j]
                let d = dr * dr * 3 + dg * dg * 6 + db * db
                if d < best {
                    best = d; bi = j
                    if d == 0 { break }
                }
            }
            lut[i] = bi
        }
        return lut
    }

    // MARK: - GIF LZW

    private final class GifLzw {
        private var dict: [Int32]
        private var gen: [Int32]
        private var curGen: Int32 = 0

        init() {
            dict = [Int32](repeating: 0, count: 4096 * 256)
            gen = [Int32](repeating: 0, count: 4096 * 256)
        }

        private func nextGen() {
            curGen += 1
            if curGen == Int32.max {
                for i in 0..<gen.count { gen[i] = 0 }
                curGen = 1
            }
        }

        func write(_ indices: [UInt8], out: inout Data) {
            nextGen()
            let size = indices.count
            var codeSize = 9
            var nextCode = 258
            var raw = [UInt8]()
            raw.reserveCapacity(size / 2 + 64)
            var bitBuf: UInt32 = 0
            var bitCnt = 0

            func emit(_ code: Int) {
                bitBuf |= UInt32(code) << bitCnt
                bitCnt += codeSize
                while bitCnt >= 8 {
                    raw.append(UInt8(bitBuf & 0xFF))
                    bitBuf >>= 8
                    bitCnt -= 8
                }
                if nextCode > ((1 << codeSize) - 1) && codeSize < 12 { codeSize += 1 }
            }

            emit(256)
            if size > 0 {
                var prefix = Int(indices[0])
                for i in 1..<size {
                    let k = Int(indices[i])
                    let key = (prefix << 8) | k
                    if gen[key] == curGen {
                        prefix = Int(dict[key])
                    } else {
                        emit(prefix)
                        if nextCode < 4096 {
                            dict[key] = Int32(nextCode)
                            gen[key] = curGen
                            nextCode += 1
                        } else {
                            emit(256)
                            nextGen()
                            codeSize = 9
                            nextCode = 258
                        }
                        prefix = k
                    }
                }
                emit(prefix)
            }
            emit(257)
            if bitCnt > 0 { raw.append(UInt8(bitBuf & 0xFF)) }

            out.append(8) // LZW minimum code size
            var p = 0
            while p < raw.count {
                let n = min(255, raw.count - p)
                out.append(UInt8(n))
                out.append(contentsOf: raw[p..<p + n])
                p += n
            }
            out.append(0)
        }
    }
}
