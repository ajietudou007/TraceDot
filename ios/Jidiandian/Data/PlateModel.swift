import Foundation
import UIKit

// MARK: - 基础模型

struct PlateLevel: Equatable {
    let showing: String
    let level: String
    let color: UInt32
}

struct PlateTpl: Identifiable, Equatable {
    let key: String
    let name: String
    let aspect: CGFloat
    let spec: String
    var id: String { key }
}

struct PlateLevelInfo: Equatable {
    let level: String
    let color: UInt32
}

func plateColor(_ argb: UInt32, alpha: CGFloat? = nil) -> UIColor {
    let a = alpha ?? CGFloat((argb >> 24) & 0xFF) / 255.0
    let r = CGFloat((argb >> 16) & 0xFF) / 255.0
    let g = CGFloat((argb >> 8) & 0xFF) / 255.0
    let b = CGFloat(argb & 0xFF) / 255.0
    return UIColor(red: r, green: g, blue: b, alpha: a)
}

func plateHexString(_ argb: UInt32) -> String {
    String(format: "#%06x", argb & 0xFFFFFF)
}

/// 资源读取：兼容 `.app/plate/...` 与 `.app/AppResources/plate/...` 两种打包布局。
enum PlateResources {
    static func url(_ relative: String) -> URL? {
        if let u = Bundle.main.url(forResource: relative, withExtension: nil) { return u }
        if let u = Bundle.main.url(forResource: relative, withExtension: nil, subdirectory: "AppResources") { return u }
        let res = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        let direct = res.appendingPathComponent("AppResources/\(relative)")
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        return nil
    }
}

// MARK: - 目录

enum PlateCatalog {
    static let levels: [PlateLevel] = [
        PlateLevel(showing: "自定义…", level: "", color: 0xFFA7A7A7),
        PlateLevel(showing: "直达特快 (Z)", level: "直达特快", color: 0xFF141637),
        PlateLevel(showing: "直达特快 (Z)", level: "直达特快", color: 0xFF1D74C6),
        PlateLevel(showing: "直达特快 (Z)", level: "直达特快", color: 0xFF114930),
        PlateLevel(showing: "特快 (T)", level: "特快", color: 0xFF3C456C),
        PlateLevel(showing: "特快 (T)", level: "特快", color: 0xFF193ED1),
        PlateLevel(showing: "特快 (T)", level: "特快", color: 0xFF1D5841),
        PlateLevel(showing: "特快 (T)", level: "特快", color: 0xFF03AAE9),
        PlateLevel(showing: "快速 (K)", level: "快速", color: 0xFFFF3145),
        PlateLevel(showing: "快速 (K)", level: "快速", color: 0xFF36854E),
        PlateLevel(showing: "旅游 (Y)", level: "旅游", color: 0xFFFF3145),
        PlateLevel(showing: "普快", level: "普快", color: 0xFF007655),
        PlateLevel(showing: "普快", level: "普快", color: 0xFF1DAE4F),
        PlateLevel(showing: "普快", level: "普快", color: 0xFFFF3145),
        PlateLevel(showing: "普客", level: "普客", color: 0xFF436B6C),
        PlateLevel(showing: "普客", level: "普客", color: 0xFF35996B),
        PlateLevel(showing: "普客", level: "普客", color: 0xFFFF3145),
        PlateLevel(showing: "普客", level: "普客", color: 0xFF1B1D1C),
        PlateLevel(showing: "临客", level: "临客", color: 0xFFFF3145),
        PlateLevel(showing: "临客", level: "临客", color: 0xFF406148),
        PlateLevel(showing: "临客", level: "临客", color: 0xFF116384),
        PlateLevel(showing: "通勤", level: "通勤", color: 0xFF35996B)
    ]
    static let levelNames = ["直达特快", "特快", "快速", "旅游", "普快", "普客", "临客", "通勤"]
    static let defaultLevel = 8
    static let defaultRight = 3
    static let swatches: [UInt32] = [
        0xFFFF3145, 0xFFCF4A53, 0xFFF0752A, 0xFFF3B230, 0xFF7A9A2E, 0xFF36854E, 0xFF23945F, 0xFF1DAE4F,
        0xFF0F8A8A, 0xFF116384, 0xFF03AAE9, 0xFF1D74C6, 0xFF193ED1, 0xFF3C456C, 0xFF114930, 0xFF23A455,
        0xFF007655, 0xFF436B6C, 0xFF35996B, 0xFF6B4FBB, 0xFF9B3FB5, 0xFF1B1D1C
    ]

    static let templates: [PlateTpl] = [
        PlateTpl(key: "standard", name: "标准", aspect: 5, spec: "5 : 1"),
        PlateTpl(key: "t1", name: "套跑1", aspect: 5.5, spec: "5.5 : 1"),
        PlateTpl(key: "t2", name: "套跑2", aspect: 5, spec: "5 : 1"),
        PlateTpl(key: "t2a", name: "套跑2(补)", aspect: 5, spec: "5 : 1"),
        PlateTpl(key: "t3", name: "套跑3", aspect: 5.18, spec: "5.18 : 1"),
        PlateTpl(key: "t4", name: "套跑4", aspect: 5.2, spec: "5.2 : 1")
    ]

    static let pinLinks: [String: [String: String]] = [
        "standard": ["start": "startEn", "end": "endEn", "startEx": "startEnEx", "endEx": "endEnEx"],
        "t1": ["s1": "se1", "e1": "ee1", "s2": "se2", "e2": "ee2"],
        "t2": ["s1": "se1", "e1": "ee1", "s2": "se2", "e2": "ee2"],
        "t2a": ["s1": "se1", "e1": "ee1", "s2": "se2", "e2": "ee2"],
        "t3": ["s": "se", "m": "me", "e": "ee"],
        "t4": ["s1": "se1", "e1": "ee1", "s2": "se2", "e2": "ee2"]
    ]

    static func defaultsFor(_ key: String) -> [String: String] {
        var base: [String: String] = [
            "level": "\(defaultLevel)",
            "customLevel": "快速",
            "customColor": "#ff3145",
            "right": "\((key == "t3" || key == "t4") ? defaultRight : defaultLevel)",
            "customRightLevel": "快速",
            "customRightColor": "#ff3145"
        ]
        switch key {
        case "standard":
            base["exMode"] = "0"; base["cnNum"] = "0"; base["diff"] = "0"
        case "t2", "t2a":
            base["flipped"] = "0"
        case "t3":
            base["exMode"] = "0"; base["align"] = "0"
        case "t4":
            base["exMode"] = "0"
        default:
            break
        }
        return base
    }

    static func defaultData() -> [String: [String: String]] {
        var out: [String: [String: String]] = [:]
        for t in templates { out[t.key] = defaultsFor(t.key) }
        return out
    }

    static let allTextKeys: [String] = [
        "start", "end", "startEn", "endEn", "startEx", "endEx", "startEnEx", "endEnEx",
        "num1", "num2", "s1", "e1", "s2", "e2", "se1", "ee1", "se2", "ee2",
        "n11", "n12", "n21", "n22", "n1", "n2", "s", "m", "e", "se", "me", "ee",
        "es", "eEx", "ne"
    ]
}

// MARK: - Map 取值助手

extension Dictionary where Key == String, Value == String {
    func ps(_ k: String, _ def: String = "") -> String { self[k] ?? def }
    func pflag(_ k: String) -> Bool { self[k] == "1" }
    func pint(_ k: String, _ def: Int = 0) -> Int { Int(self[k] ?? "") ?? def }

    func levelInfo() -> PlateLevelInfo {
        let idx = pint("level", PlateCatalog.defaultLevel)
        if idx == 0 {
            let lv = ps("customLevel", "快速").isEmpty ? "快速" : ps("customLevel", "快速")
            let col = parseHexColor(ps("customColor", "#ff3145"), fallback: 0xFFFF3145)
            return PlateLevelInfo(level: lv, color: col)
        }
        let p = (idx >= 0 && idx < PlateCatalog.levels.count) ? PlateCatalog.levels[idx] : PlateCatalog.levels[PlateCatalog.defaultLevel]
        return PlateLevelInfo(level: p.level, color: p.color)
    }

    func rightNameInfo() -> PlateLevelInfo {
        let idx = pint("right", PlateCatalog.defaultRight)
        if idx == 0 {
            let lv = ps("customRightLevel", "快速").isEmpty ? "快速" : ps("customRightLevel", "快速")
            return PlateLevelInfo(level: lv, color: 0)
        }
        let names = PlateCatalog.levelNames
        let name = (idx - 1 >= 0 && idx - 1 < names.count) ? names[idx - 1] : "快速"
        return PlateLevelInfo(level: name, color: 0)
    }

    func rightColoredInfo() -> PlateLevelInfo {
        let idx = pint("right", PlateCatalog.defaultLevel)
        if idx == 0 {
            let lv = ps("customRightLevel", "快速").isEmpty ? "快速" : ps("customRightLevel", "快速")
            let col = parseHexColor(ps("customRightColor", "#ff3145"), fallback: 0xFFFF3145)
            return PlateLevelInfo(level: lv, color: col)
        }
        let p = (idx >= 0 && idx < PlateCatalog.levels.count) ? PlateCatalog.levels[idx] : PlateCatalog.levels[PlateCatalog.defaultLevel]
        return PlateLevelInfo(level: p.level, color: p.color)
    }
}

func parseHexColor(_ hex: String, fallback: UInt32) -> UInt32 {
    var h = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if !h.hasPrefix("#") { h = "#" + h }
    guard h.count == 7 || h.count == 9 else { return fallback }
    var s = h
    s.removeFirst()
    if s.count == 6 { s = "ff" + s }
    guard let v = UInt32(s, radix: 16) else { return fallback }
    return v
}

// MARK: - 字符过滤

enum PlateText {
    static func isCjk(_ ch: Character) -> Bool {
        guard let s = ch.unicodeScalars.first?.value else { return false }
        return (s >= 0x4E00 && s <= 0x9FA5) || (s >= 0x3400 && s <= 0x4DBF) || (s >= 0xF900 && s <= 0xFAFF)
    }

    static func filterCn(_ src: String, _ max: Int) -> String {
        var out = ""
        for ch in src {
            let c: Character = ch == "（" ? "(" : ch == "）" ? ")" : ch == "-" ? "—" : ch
            if isCjk(c) || c == " " || c == "(" || c == ")" || c == "—" { out.append(c) }
            if out.count >= max { break }
        }
        return out
    }

    static func filterStation(_ src: String, _ max: Int) -> String {
        let hasCjk = src.contains { isCjk($0) }
        var out = ""
        for ch0 in src {
            let ch: Character = ch0 == "（" ? "(" : ch0 == "）" ? ")" : ch0 == "-" ? "—" : ch0
            let isAsciiLetter = (ch >= "A" && ch <= "Z") || (ch >= "a" && ch <= "z")
            let ok = isCjk(ch) || ch == " " || ch == "(" || ch == ")" || ch == "—" || (!hasCjk && isAsciiLetter)
            if ok { out.append(ch) }
        }
        return String(out.prefix(hasCjk ? max : 24))
    }

    static func filterPin(_ src: String, _ max: Int) -> String {
        var out = ""
        for raw in src.uppercased() {
            if (raw >= "A" && raw <= "Z") || raw == " " || raw == "-" || raw == "(" || raw == ")" || raw == "—" || raw == "/" {
                out.append(raw)
            }
            if out.count >= max { break }
        }
        return out
    }

    static func filterNum(_ src: String, cnMode: Bool, _ max: Int) -> String {
        var out = ""
        for raw in src.uppercased() {
            let letterOrDigit = (raw >= "A" && raw <= "Z") || (raw >= "0" && raw <= "9")
            let ok = (cnMode ? (isCjk(raw) || letterOrDigit) : letterOrDigit)
                || raw == " " || raw == "-" || raw == "—" || raw == "(" || raw == ")" || raw == "/"
            if ok { out.append(raw) }
            if out.count >= max { break }
        }
        return out
    }

    static func halves(_ level: String) -> (String, String) {
        let s = level.isEmpty ? "快速" : level
        let arr = Array(s)
        let m = arr.count / 2
        return (String(arr[0..<m]), String(arr[m...]))
    }

    static func spaced(_ level: String) -> String {
        let (a, b) = halves(level)
        return a + "\u{3000}" + b
    }

    static func validCustomLevel(_ s: String) -> Bool {
        (s.count == 2 || s.count == 4) && s.allSatisfy { isCjk($0) }
    }
}

// MARK: - 车站库（站点模糊匹配，口径与安卓 Fuzzy 一致）

struct PlateStationItem: Equatable {
    let name: String
    let py: String
    let short: String
}

final class PlateStations {
    static let shared = PlateStations()
    private var items: [PlateStationItem]?

    private init() {}

    private func load() -> [PlateStationItem] {
        if let items { return items }
        var list: [PlateStationItem] = []
        if let url = PlateResources.url("ticket/data/stations.txt"),
           let data = try? Data(contentsOf: url),
           let text = String(data: data, encoding: .utf8) {
            let norm = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            for raw in norm.split(separator: "\n") {
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{FEFF}", with: "")
                if line.isEmpty { continue }
                let p = line.components(separatedBy: "|")
                if p.count >= 3 {
                    list.append(PlateStationItem(name: p[0], py: p[1], short: p[2]))
                }
            }
        }
        items = list
        return list
    }

    /// 精确查站名 → 官方全拼（小写）
    func stationPy(_ name: String) -> String? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { return nil }
        let hit = load().first { $0.name == n }?.py.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return hit.isEmpty ? nil : hit
    }

    private func score(_ item: PlateStationItem, _ q: String, _ lq: String, _ cjk: Bool) -> Int {
        let name = item.name
        if name.hasPrefix(q) { return 100 - q.count }
        if name.contains(q) { return 70 }
        if cjk { return 0 }
        if !item.py.isEmpty && item.py.hasPrefix(lq) { return 60 - lq.count }
        if !item.short.isEmpty && item.short.hasPrefix(lq) { return 50 - lq.count }
        if lq.count >= 3 && item.py.contains(lq) { return 30 }
        return 0
    }

    func match(_ raw: String, limit: Int = 8) -> [PlateStationItem] {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return [] }
        let list = load()
        let cjk = q.contains { PlateText.isCjk($0) }
        let lq = q.lowercased()
        var scored: [(PlateStationItem, Int)] = []
        for item in list {
            let s = score(item, q, lq, cjk)
            if s > 0 { scored.append((item, s)) }
        }
        scored.sort { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            return a.0.name < b.0.name
        }
        return scored.prefix(limit).map { $0.0 }
    }
}

// MARK: - 拼音翻译

final class PlatePinyin {
    static let shared = PlatePinyin()
    private var loaded = false
    private var cmap: [String: String] = [:]
    private var wmap: [String: String] = [:]

    private init() {}

    func ensure() {
        if loaded { return }
        loaded = true
        if let url = PlateResources.url("plate/characters.dat"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            let norm = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            for raw in norm.split(separator: "\n") {
                let line = String(raw).trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{FEFF}", with: "")
                guard let i = line.firstIndex(of: "#"), i != line.startIndex else { continue }
                let py = String(line[..<i]).trimmingCharacters(in: .whitespacesAndNewlines)
                let rest = String(line[line.index(after: i)...])
                for c in rest.split(separator: "/") {
                    let ch = c.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !ch.isEmpty { cmap[ch] = py }
                }
            }
        }
        if let url = PlateResources.url("plate/words.dat"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            let norm = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            for raw in norm.split(separator: "\n") {
                let line = String(raw).trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{FEFF}", with: "")
                guard let i = line.firstIndex(of: "#"), i != line.startIndex else { continue }
                let py = String(line[..<i]).trimmingCharacters(in: .whitespacesAndNewlines)
                let rest = String(line[line.index(after: i)...])
                for w in rest.split(separator: "/") {
                    let word = w.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !word.isEmpty { wmap[word] = py }
                }
            }
        }
    }

    func stationPy(_ name: String) -> String? {
        PlateStations.shared.stationPy(name)
    }

    func translate(_ text: String) -> String {
        ensure()
        let s = Array(text)
        var out = ""
        var i = 0
        let n = s.count
        while i < n {
            let ch = s[i]
            if ch == "-" { out.append("-") }
            else if ch == "(" || ch == ")" { out.append(ch) }
            else if i + 2 < n, let py = wmap[String(s[i...i + 2])] {
                out += py
                i += 2
            } else if i + 1 < n, let py = wmap[String(s[i...i + 1])] {
                out += py
                i += 1
            } else if let py = cmap[String(ch)] {
                out += py
            }
            i += 1
        }
        return out.uppercased()
    }
}

// MARK: - 校验与标题

enum PlateRules {
    static func validate(_ key: String, _ d: [String: String]) -> String? {
        switch key {
        case "standard":
            if d.ps("start").isEmpty { return "请输入中文始发站名称" }
            if d.ps("end").isEmpty { return "请输入中文终到站名称" }
            if d.ps("startEn").isEmpty { return "请输入始发站拼音" }
            if d.ps("endEn").isEmpty { return "请输入终到站拼音" }
            if d.pflag("exMode") {
                if d.ps("startEx").isEmpty { return "请输入中文始发站2名称" }
                if d.ps("endEx").isEmpty { return "请输入中文终到站2名称" }
                if d.ps("startEnEx").isEmpty { return "请输入始发站2拼音" }
                if d.ps("endEnEx").isEmpty { return "请输入终到站2拼音" }
            }
            if d.pflag("cnNum") {
                if d.ps("num1").isEmpty { return "请输入车次第一行信息" }
                if d.ps("num2").isEmpty { return "请输入车次第二行信息" }
            } else if d.ps("num1").isEmpty { return "请输入至少一行车次信息" }
            return nil
        case "t1":
            if d.ps("s1").isEmpty { return "请输入中文始发站1名称" }
            if d.ps("e1").isEmpty { return "请输入中文终到站1名称" }
            if d.ps("s2").isEmpty { return "请输入中文始发站2名称" }
            if d.ps("e2").isEmpty { return "请输入中文终到站2名称" }
            if d.ps("se1").isEmpty { return "请输入始发站1拼音" }
            if d.ps("ee1").isEmpty { return "请输入终到站1拼音" }
            if d.ps("se2").isEmpty { return "请输入始发站2拼音" }
            if d.ps("ee2").isEmpty { return "请输入终到站2拼音" }
            if d.ps("n11").isEmpty && d.ps("n12").isEmpty { return "请输入至少一行车次1信息" }
            if d.ps("n21").isEmpty && d.ps("n22").isEmpty { return "请输入至少一行车次2信息" }
            return nil
        case "t2", "t2a":
            if !d.pflag("flipped") {
                if d.ps("s1").isEmpty { return "请输入中文始发站1名称" }
                if d.ps("s2").isEmpty { return "请输入中文始发站2名称" }
                if d.ps("e1").isEmpty { return "请输入中文终到站名称" }
                if d.ps("se1").isEmpty { return "请输入始发站1拼音" }
                if d.ps("se2").isEmpty { return "请输入始发站2拼音" }
                if d.ps("ee1").isEmpty { return "请输入终到站拼音" }
            } else {
                if d.ps("s1").isEmpty { return "请输入中文始发站名称" }
                if d.ps("e1").isEmpty { return "请输入中文终到站1名称" }
                if d.ps("e2").isEmpty { return "请输入中文终到站2名称" }
                if d.ps("se1").isEmpty { return "请输入始发站拼音" }
                if d.ps("ee1").isEmpty { return "请输入终到站1拼音" }
                if d.ps("ee2").isEmpty { return "请输入终到站2拼音" }
            }
            if d.ps("n1").isEmpty && d.ps("n2").isEmpty { return "请输入至少一行车次信息" }
            return nil
        case "t3":
            if d.ps("s").isEmpty { return "请输入中文始发站名称" }
            if d.ps("m").isEmpty { return "请输入中文终到/始发站名称" }
            if d.ps("e").isEmpty { return "请输入中文终到站名称" }
            if d.ps("se").isEmpty { return "请输入始发站拼音" }
            if d.ps("me").isEmpty { return "请输入终到/始发站拼音" }
            if d.ps("ee").isEmpty { return "请输入终到站拼音" }
            if d.ps("n11").isEmpty && d.ps("n12").isEmpty { return "请输入至少一行车次1信息" }
            if d.ps("n21").isEmpty && d.ps("n22").isEmpty { return "请输入至少一行车次2信息" }
            if d.pflag("exMode") {
                if d.ps("es").isEmpty { return "请输入附加始发站信息" }
                if d.ps("eEx").isEmpty { return "请输入附加终到站信息" }
                if d.ps("ne").isEmpty { return "请输入附加车次信息" }
            }
            return nil
        case "t4":
            if d.ps("s1").isEmpty { return "请输入中文始发站1名称" }
            if d.ps("e1").isEmpty { return "请输入中文终到站1名称" }
            if d.ps("s2").isEmpty { return "请输入中文始发站2名称" }
            if d.ps("e2").isEmpty { return "请输入中文终到站2名称" }
            if d.ps("se1").isEmpty { return "请输入始发站1拼音" }
            if d.ps("ee1").isEmpty { return "请输入终到站1拼音" }
            if d.ps("se2").isEmpty { return "请输入始发站2拼音" }
            if d.ps("ee2").isEmpty { return "请输入终到站2拼音" }
            if d.ps("n11").isEmpty && d.ps("n12").isEmpty { return "请输入至少一行车次1信息" }
            if d.ps("n21").isEmpty && d.ps("n22").isEmpty { return "请输入至少一行车次2信息" }
            return nil
        default:
            return nil
        }
    }

    static func title(_ key: String, _ d: [String: String]) -> String {
        func v(_ k: String, _ ph: String) -> String { d.ps(k).isEmpty ? ph : d.ps(k) }
        switch key {
        case "standard":
            return "\(v("start", "始发站")) → \(v("end", "终到站"))"
        case "t1":
            return "\(v("s1", "始发站1"))→\(v("e1", "终到站1")) / \(v("s2", "始发站2"))→\(v("e2", "终到站2"))"
        case "t2", "t2a":
            return d.pflag("flipped")
                ? "\(v("s1", "始发站")) → \(v("e1", "终到站1"))·\(v("e2", "终到站2"))"
                : "\(v("s1", "始发站1"))·\(v("s2", "始发站2")) → \(v("e1", "终到站"))"
        case "t3":
            return "\(v("s", "始发站")) → \(v("m", "终到/始发站")) → \(v("e", "终到站"))"
        case "t4":
            return "\(v("s1", "始发站1"))→\(v("e1", "终到站1")) / \(v("s2", "始发站2"))→\(v("e2", "终到站2"))"
        default:
            return "水牌"
        }
    }
}

// MARK: - 草稿持久化

struct PlateState: Equatable {
    var cur: Int = 0
    var fmt: String = "png"
    var data: [String: [String: String]] = PlateCatalog.defaultData()
}

enum PlateStore {
    private static let key = "jdd_plate_v1.state"

    static func load() -> PlateState {
        let def = PlateState()
        guard let raw = UserDefaults.standard.string(forKey: key),
              let obj = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
        else { return def }
        let cur = min(max(obj["cur"] as? Int ?? 0, 0), PlateCatalog.templates.count - 1)
        let fmtRaw = obj["fmt"] as? String ?? "png"
        let fmt = ["png", "jpg", "bmp"].contains(fmtRaw) ? fmtRaw : "png"
        var merged: [String: [String: String]] = [:]
        let dataObj = obj["data"] as? [String: Any]
        for tpl in PlateCatalog.templates {
            var m = PlateCatalog.defaultsFor(tpl.key)
            if let t = dataObj?[tpl.key] as? [String: Any] {
                for (k, v) in t {
                    if let s = v as? String { m[k] = s }
                }
            }
            merged[tpl.key] = m
        }
        return PlateState(cur: cur, fmt: fmt, data: merged)
    }

    static func save(_ st: PlateState) {
        var dataObj: [String: [String: String]] = [:]
        for (k, m) in st.data { dataObj[k] = m }
        let root: [String: Any] = ["cur": st.cur, "fmt": st.fmt, "data": dataObj]
        if let d = try? JSONSerialization.data(withJSONObject: root),
           let s = String(data: d, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: key)
        }
    }

    static func resetAll() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
