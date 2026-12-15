import CoreGraphics
import Foundation

/// 极简 SVG path 解析器。
///
/// 只服务于项目内的两份底图：`map-land.svg`（命令仅 `M` / `l` / `Z`，6620 条子路径）
/// 与 `map-nanhai.svg`（`M` / `L` / `Z`）。因此不实现圆弧与贝塞尔命令，
/// 遇到不认识的命令只跳过它的参数，绝不整条路径作废。
///
/// 解析按 UTF-8 字节走：陆地路径 50 万字符，用 Character 逐字扫会慢一个量级。
enum SVGPathParser {

    static func path(from d: String) -> CGPath {
        let bytes = Array(d.utf8)
        let out = CGMutablePath()
        var i = 0
        var cmd = UInt8(ascii: "M")
        var cx: CGFloat = 0
        var cy: CGFloat = 0
        var sx: CGFloat = 0
        var sy: CGFloat = 0

        func skipSeparators() {
            while i < bytes.count {
                let b = bytes[i]
                if b == 0x20 || b == 0x2C || b == 0x0A || b == 0x0D || b == 0x09 { i += 1 } else { break }
            }
        }

        func number() -> CGFloat? {
            skipSeparators()
            let start = i
            if i < bytes.count, bytes[i] == 0x2B || bytes[i] == 0x2D { i += 1 }
            var digits = 0
            while i < bytes.count, bytes[i] >= 0x30, bytes[i] <= 0x39 { i += 1; digits += 1 }
            if i < bytes.count, bytes[i] == 0x2E {
                i += 1
                while i < bytes.count, bytes[i] >= 0x30, bytes[i] <= 0x39 { i += 1; digits += 1 }
            }
            if digits == 0 { i = start; return nil }
            if i < bytes.count, bytes[i] == 0x65 || bytes[i] == 0x45 {
                var j = i + 1
                if j < bytes.count, bytes[j] == 0x2B || bytes[j] == 0x2D { j += 1 }
                if j < bytes.count, bytes[j] >= 0x30, bytes[j] <= 0x39 {
                    i = j
                    while i < bytes.count, bytes[i] >= 0x30, bytes[i] <= 0x39 { i += 1 }
                }
            }
            guard let text = String(bytes: bytes[start..<i], encoding: .utf8) else { return nil }
            guard let value = Double(text) else { return nil }
            return CGFloat(value)
        }

        while i < bytes.count {
            let b = bytes[i]

            // 空白 / 逗号
            if b == 0x20 || b == 0x2C || b == 0x0A || b == 0x0D || b == 0x09 { i += 1; continue }

            // 命令字母
            if (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) {
                if b == 0x5A || b == 0x7A {           // Z / z
                    out.closeSubpath()
                    cx = sx
                    cy = sy
                } else {
                    cmd = b
                }
                i += 1
                continue
            }

            switch cmd {
            case UInt8(ascii: "M"), UInt8(ascii: "L"), UInt8(ascii: "m"), UInt8(ascii: "l"):
                guard let x = number(), let y = number() else { i += 1; continue }
                let rel = (cmd == UInt8(ascii: "m") || cmd == UInt8(ascii: "l"))
                let px = rel ? cx + x : x
                let py = rel ? cy + y : y
                if cmd == UInt8(ascii: "M") || cmd == UInt8(ascii: "m") {
                    out.move(to: CGPoint(x: px, y: py))
                    sx = px
                    sy = py
                    // 后续成对坐标是隐式 lineto
                    cmd = rel ? UInt8(ascii: "l") : UInt8(ascii: "L")
                } else {
                    out.addLine(to: CGPoint(x: px, y: py))
                }
                cx = px
                cy = py

            case UInt8(ascii: "H"), UInt8(ascii: "h"):
                guard let x = number() else { i += 1; continue }
                let px = (cmd == UInt8(ascii: "h")) ? cx + x : x
                out.addLine(to: CGPoint(x: px, y: cy))
                cx = px

            case UInt8(ascii: "V"), UInt8(ascii: "v"):
                guard let y = number() else { i += 1; continue }
                let py = (cmd == UInt8(ascii: "v")) ? cy + y : y
                out.addLine(to: CGPoint(x: cx, y: py))
                cy = py

            default:
                // 不支持的曲线命令：逐个丢弃参数
                i += 1
            }
        }
        return out
    }

    /// 从 SVG 文本里取出全部 `<path d="…">` 并拼成一条路径。
    static func mergedPath(from svg: String) -> CGPath {
        let out = CGMutablePath()
        for d in allPathData(in: svg) {
            out.addPath(path(from: d))
        }
        return out
    }

    /// 只取 `class="xxx"` 的 path（南海附图的岛屿与九段线分开着色）。
    static func mergedPath(from svg: String, className: String) -> CGPath {
        let out = CGMutablePath()
        let pattern = "<path\\s+([^>]*)>"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return out }
        let ns = svg as NSString
        re.enumerateMatches(in: svg, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let m = match else { return }
            let attrs = ns.substring(with: m.range(at: 1))
            guard attrs.contains("class=\"\(className)\"") else { return }
            guard let d = attribute("d", in: attrs) else { return }
            out.addPath(path(from: d))
        }
        return out
    }

    private static func allPathData(in svg: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: "\\sd=\"([^\"]+)\"") else { return [] }
        let ns = svg as NSString
        var out: [String] = []
        re.enumerateMatches(in: svg, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let m = match else { return }
            out.append(ns.substring(with: m.range(at: 1)))
        }
        return out
    }

    private static func attribute(_ name: String, in attrs: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "\\b\(name)=\"([^\"]+)\"") else { return nil }
        let ns = attrs as NSString
        guard let m = re.firstMatch(in: attrs, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 1))
    }
}
