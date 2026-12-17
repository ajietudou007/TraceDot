import Foundation

/// 电子水牌模板（逆向自小葵铁路档案站 #/pis 车头点阵屏）
struct ElecTpl: Identifiable, Equatable {
    let id: String
    let tab: String
    let name: String
    let code: String
    let w: Int
    let h: Int
}

struct ElecState: Equatable {
    var cur: Int = 0
    var fields: [String: String] = ElecCatalog.defaults
}

enum ElecCatalog {
    static let templates: [ElecTpl] = [
        ElecTpl(id: "bfz", tab: "BFZ", name: "复兴号 · 蓝", code: "CR400BFZ/BFS/BFX", w: 1200, h: 320),
        ElecTpl(id: "afz", tab: "AFZ", name: "复兴号 · 平", code: "CR400AFZ/AFS/AFX", w: 1200, h: 304),
        ElecTpl(id: "crh2a", tab: "CRH2A", name: "绿车次 · 橙站名", code: "CRH2A/2B/380A/380AL", w: 1200, h: 288),
        ElecTpl(id: "crh3c", tab: "CRH3C", name: "橙黄 · 单站", code: "CRH3C/380B/380BL", w: 1200, h: 540)
    ]

    static let defaults: [String: String] = [
        "no": "G1",
        "car": "1",
        "seatA": "1",
        "seatB": "10",
        "time": "12:25",
        "cn": "北京南站—上海虹桥站",
        "en": "Beijingnan Station—Shanghaihongqiao Station",
        "cnDur": "10",
        "enDur": "10",
        "scroll": "1",
        "frame": "1"
    ]

    /// 内置参考班次（离线兜底）
    static let demoTrain: [String: (String, String)] = [
        "K7024": ("牡丹江", "哈尔滨"),
        "K7023": ("哈尔滨", "牡丹江"),
        "D7901": ("牡丹江", "佳木斯"),
        "D7902": ("佳木斯", "牡丹江"),
        "4172": ("牡丹江", "东方红")
    ]

    /// 「按车次填起终点」生成的英文名：站库拼音 Title case + Station
    static func stationEn(_ name: String) -> String {
        var base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.hasSuffix("站") { base.removeLast() }
        if base.isEmpty { return "" }
        var py = PlatePinyin.shared.stationPy(base) ?? ""
        if py.isEmpty { py = PlatePinyin.shared.translate(base) }
        var t = base
        if !py.isEmpty {
            t = py.prefix(1).uppercased() + py.dropFirst().lowercased()
        }
        return t + " Station"
    }
}

enum ElecStore {
    private static let key = "jdd_plate_elec_v1.state"

    static func load() -> ElecState {
        guard let raw = UserDefaults.standard.string(forKey: key),
              let obj = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
        else { return ElecState() }
        let cur = min(max(obj["cur"] as? Int ?? 0, 0), ElecCatalog.templates.count - 1)
        var f = ElecCatalog.defaults
        if let fields = obj["fields"] as? [String: Any] {
            for (k, v) in fields where f[k] != nil {
                if let s = v as? String { f[k] = s }
            }
        }
        return ElecState(cur: cur, fields: f)
    }

    static func save(_ st: ElecState) {
        let root: [String: Any] = ["cur": st.cur, "fields": st.fields]
        if let d = try? JSONSerialization.data(withJSONObject: root),
           let s = String(data: d, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: key)
        }
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
