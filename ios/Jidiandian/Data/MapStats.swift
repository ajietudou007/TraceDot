import CoreGraphics
import Foundation

/// 地图钉点。坐标沿用原型 `CITIES`（底图用户单位），与底图完全同一套坐标，不做二次换算。
struct MapPin: Identifiable {
    var id: String { name }
    let name: String
    let x: CGFloat
    let y: CGFloat
    /// 票根张数。
    let count: Int
    /// 0 未到访 / 1 到过（1–2）/ 2 常来（3–4）/ 3 主场（5+）。
    let level: Int
    /// 名称避让：up 在上方，left / right 在侧边。
    let up: Bool
    let left: Bool
    let right: Bool

    init(name: String, x: CGFloat, y: CGFloat, count: Int, level: Int,
         up: Bool = false, left: Bool = false, right: Bool = false) {
        self.name = name
        self.x = x
        self.y = y
        self.count = count
        self.level = level
        self.up = up
        self.left = left
        self.right = right
    }
}

struct MapKindStat: Identifiable {
    var id: String { key }
    let key: String
    let name: String
    let color: UInt32
    let count: Int
    let money: Double
    let km: Double
}

struct MapModeStat: Identifiable {
    var id: String { name }
    let name: String
    let color: UInt32
    let km: Double
}

struct MapPair: Identifiable {
    var id: String { "\(a)·\(b)" }
    let a: String
    let b: String
    let count: Int
    let km: Double
}

struct MapLeg: Identifiable {
    var id: String { "\(title)-\(date)-\(km)" }
    let title: String
    let km: Double
    let date: String
}

/// 全部由票根实算，字段与原型 `mapStats()` 一一对应。
struct MapStats {
    let total: Int
    let km: Double
    let spend: Double
    let trips: Int
    let lit: Int
    let visited: Int
    /// `2019.01 – 2025.10`，无票根为空串。
    let range: String
    let firstDate: String
    let lastDate: String
    let avgGap: Int
    let peakMonth: Int
    let peakCount: Int
    let months: [Int]
    let pins: [MapPin]
    let kinds: [MapKindStat]
    let cityRank: [(String, Int)]
    let modes: [MapModeStat]
    let pairs: [MapPair]
    let legs: [MapLeg]
    /// 单段画像：平均单段 km / 平均单程 ¥ / 每公里 ¥ / 出行天数。
    let avgLegKm: Int
    let avgTicket: Int
    let perKm: String
    let travelDays: Int

    var hasAny: Bool { total > 0 }

    func countOf(_ city: String) -> Int { pins.first { $0.name == city }?.count ?? 0 }
    func levelOf(_ city: String) -> Int { pins.first { $0.name == city }?.level ?? 0 }

    static let empty = MapStats(
        total: 0, km: 0, spend: 0, trips: 0, lit: 0, visited: 0, range: "",
        firstDate: "", lastDate: "", avgGap: 0, peakMonth: 0, peakCount: 0,
        months: Array(repeating: 0, count: 12), pins: [], kinds: [], cityRank: [],
        modes: [], pairs: [], legs: [], avgLegKm: 0, avgTicket: 0, perKm: "0.00",
        travelDays: 0
    )
}

enum MapStatsBuilder {

    private struct CityDef {
        let name: String
        let x: CGFloat
        let y: CGFloat
        let up: Bool
        let left: Bool
        let right: Bool
    }

    /// 原型 `CITIES` 七座钉点（顺序即入场顺序）。
    private static let baseCities: [CityDef] = [
        CityDef(name: "北京", x: 946.3, y: 407.4, up: true, left: false, right: false),
        CityDef(name: "上海", x: 1034.3, y: 593.0, up: true, left: false, right: false),
        CityDef(name: "杭州", x: 1012.1, y: 613.0, up: false, left: true, right: false),
        CityDef(name: "拉萨", x: 506.9, y: 624.9, up: true, left: false, right: false),
        CityDef(name: "成都", x: 731.7, y: 604.6, up: false, left: true, right: false),
        CityDef(name: "西安", x: 816.4, y: 528.7, up: true, left: false, right: false),
        CityDef(name: "厦门", x: 976.0, y: 726.7, up: false, left: false, right: true),
    ]

    private static let kindOrder = ["火车", "航班", "客运", "地铁", "公交", "出租车", "船", "电影", "演唱会", "景区"]
    private static let kindName: [String: String] = [
        "火车": "火车", "航班": "航班", "客运": "客运", "地铁": "地铁", "公交": "公交",
        "出租车": "出租", "船": "轮渡", "电影": "电影", "演唱会": "演唱会", "景区": "景区",
    ]
    private static let kindColor: [String: UInt32] = [
        "火车": 0xFF2E7FF2, "航班": 0xFFFE7030, "客运": 0xFF5B8FD6, "地铁": 0xFF7FAEF7,
        "公交": 0xFF9AB0C9, "出租车": 0xFFF0A63C, "船": 0xFF6FB0C4, "电影": 0xFF132F58,
        "演唱会": 0xFFE8551C, "景区": 0xFFA9C6EE,
    ]

    static func build(_ records: [TicketRecord]) -> MapStats {
        let sortedDates = records.compactMap { DateText.isoDate($0.date) }.sorted()

        var months = Array(repeating: 0, count: 12)
        for r in records {
            guard let m = monthOf(r.date) else { continue }
            months[m] += 1
        }
        let maxMonth = months.max() ?? 0
        var peakMonth = months.firstIndex(of: maxMonth) ?? 0
        if peakMonth < 0 { peakMonth = 0 }

        // 城市计数：交通票两端都算到访，场馆票算其城市。
        var visits: [String: Int] = [:]
        var visitOrder: [String] = []
        for r in records {
            for city in CityBook.shared.citiesOf(r) {
                if visits[city] == nil { visitOrder.append(city); visits[city] = 0 }
                visits[city, default: 0] += 1
            }
        }

        var pins: [MapPin] = []
        var baseNames = Set<String>()
        for c in baseCities {
            baseNames.insert(c.name)
            let n = visits[c.name] ?? 0
            pins.append(MapPin(name: c.name, x: c.x, y: c.y, count: n, level: levelOf(n),
                               up: c.up, left: c.left, right: c.right))
        }
        // 真实数据里出现的其它城市：坐标同样取自 coords.json 的 cities 表。
        // 相邻城市（如洛阳 / 郑州）默认都在钉点下方，标签会叠在一起；靠近时把后一个挪到右侧。
        let extras: [MapPin] = visitOrder
            .filter { !baseNames.contains($0) }
            .compactMap { name in
                guard let p = CityBook.shared.coordOf(name) else { return nil }
                let n = visits[name] ?? 0
                return MapPin(
                    name: name, x: p.x, y: p.y, count: n, level: levelOf(n),
                    up: p.y < 500, left: p.x > 1140, right: p.x < 330
                )
            }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.name < rhs.name
            }

        for pin in extras {
            let crowded = pins.contains { p in
                Swift.abs(p.x - pin.x) < 26 && Swift.abs(p.y - pin.y) < 12 &&
                    !p.up && !p.left && !p.right
            } && !pin.up && !pin.left && !pin.right
            if crowded {
                pins.append(MapPin(name: pin.name, x: pin.x, y: pin.y, count: pin.count,
                                   level: pin.level, right: true))
            } else {
                pins.append(pin)
            }
        }

        let lit = pins.filter { $0.count > 0 }.count
        let visited = lit

        let kinds: [MapKindStat] = kindOrder.compactMap { k in
            let list = records.filter { $0.kindValue == k }
            if list.isEmpty { return nil }
            return MapKindStat(
                key: k,
                name: kindName[k] ?? k,
                color: kindColor[k] ?? 0xFFA9B6C9,
                count: list.count,
                money: list.reduce(0) { $0 + ($1.price ?? 0) },
                km: list.reduce(0) { $0 + ($1.km ?? 0) }
            )
        }
        .sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            return lhs.money > rhs.money
        }

        let cityRank: [(String, Int)] = visitOrder
            .map { ($0, visits[$0] ?? 0) }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0 < rhs.0
            }
            .prefix(7)
            .map { $0 }

        let kmAll = records.reduce(0) { $0 + ($1.km ?? 0) }
        let moneyAll = records.reduce(0) { $0 + ($1.price ?? 0) }
        let withKm = records.filter { ($0.km ?? 0) > 0 }

        let modes: [MapModeStat] = [
            MapModeStat(name: "铁路", color: 0xFF2E7FF2,
                        km: records.filter { $0.kindValue == "火车" || $0.kindValue == "客运" }.reduce(0) { $0 + ($1.km ?? 0) }),
            MapModeStat(name: "航空", color: 0xFFFE7030,
                        km: records.filter { $0.kindValue == "航班" }.reduce(0) { $0 + ($1.km ?? 0) }),
            MapModeStat(name: "市内", color: 0xFF7FAEF7,
                        km: records.filter { ["地铁", "公交", "出租车", "船"].contains($0.kindValue) }.reduce(0) { $0 + ($1.km ?? 0) }),
        ].filter { $0.km > 0 }

        var pairMap: [String: MapPair] = [:]
        var pairOrder: [String] = []
        for r in records {
            guard let e = routeCities(r), e.0 != e.1 else { continue }
            let key = [e.0, e.1].sorted().joined(separator: "·")
            if let prev = pairMap[key] {
                pairMap[key] = MapPair(a: prev.a, b: prev.b, count: prev.count + 1,
                                       km: prev.km + (r.km ?? 0))
            } else {
                pairMap[key] = MapPair(a: e.0, b: e.1, count: 1, km: r.km ?? 0)
                pairOrder.append(key)
            }
        }
        let pairs: [MapPair] = pairOrder
            .compactMap { pairMap[$0] }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.km > rhs.km
            }
            .prefix(3)
            .map { $0 }

        let legs: [MapLeg] = records
            .filter { ($0.km ?? 0) > 0 }
            .sorted { ($0.km ?? 0) > ($1.km ?? 0) }
            .prefix(4)
            .map { MapLeg(title: legTitle($0), km: $0.km ?? 0, date: $0.date ?? "") }

        let days = Set(records.compactMap { $0.date }).count
        var range = ""
        if let a = sortedDates.first, let b = sortedDates.last {
            let bText: String
            if a.prefix(4) != b.prefix(4) {
                bText = "\(b.prefix(4)).\(b.dropFirst(5).prefix(2)).\(b.suffix(2))"
            } else {
                bText = "\(b.dropFirst(5).prefix(2)).\(b.suffix(2))"
            }
            range = "\(a.prefix(4)).\(a.dropFirst(5).prefix(2)).\(a.suffix(2)) – \(bText)"
        }
        var avgGap = 0
        if sortedDates.count > 1,
           let a = dayNumber(sortedDates.first!), let b = dayNumber(sortedDates.last!), b > a {
            avgGap = max(1, Int((Double(b - a) / Double(sortedDates.count - 1)).rounded()))
        }

        return MapStats(
            total: records.count,
            km: kmAll,
            spend: moneyAll,
            trips: withKm.count,
            lit: lit,
            visited: visited,
            range: range,
            firstDate: sortedDates.first ?? "",
            lastDate: sortedDates.last ?? "",
            avgGap: avgGap,
            peakMonth: peakMonth,
            peakCount: maxMonth,
            months: months,
            pins: pins,
            kinds: kinds,
            cityRank: cityRank,
            modes: modes,
            pairs: pairs,
            legs: legs,
            avgLegKm: withKm.isEmpty ? 0 : Int((kmAll / Double(withKm.count)).rounded()),
            avgTicket: records.isEmpty ? 0 : Int((moneyAll / Double(records.count)).rounded()),
            perKm: kmAll <= 0 ? "0.00" : String(format: "%.2f", moneyAll / kmAll),
            travelDays: days
        )
    }

    /// 0 未到访 / 1 到过 / 2 常来 / 3 主场。
    static func levelOf(_ n: Int) -> Int {
        if n <= 0 { return 0 }
        if n <= 2 { return 1 }
        if n <= 4 { return 2 }
        return 3
    }

    /// 原型 `routeEnds`：标题里的「A → B」；原生记录优先 from/to，统一走 CityBook。
    static func routeCities(_ r: TicketRecord) -> (String, String)? {
        CityBook.shared.routeOf(r)
    }

    /// 票面缺里程时按起终点估算（5.4 km/单位 × 路径折减）。
    static func estimateKm(_ r: TicketRecord) -> Int? {
        guard let route = routeCities(r) else { return nil }
        guard let pa = CityBook.shared.coordOf(route.0),
              let pb = CityBook.shared.coordOf(route.1) else { return nil }
        let dx = Double(pa.x - pb.x)
        let dy = Double(pa.y - pb.y)
        let unit = (dx * dx + dy * dy).squareRoot()
        if unit <= 0 { return nil }
        let f: Double
        switch r.kindValue {
        case "航班": f = 1.02
        case "火车", "客运": f = 1.2
        default: f = 1.35
        }
        return max(1, Int((unit * 5.4 * f).rounded()))
    }

    private static func legTitle(_ r: TicketRecord) -> String {
        let from = (r.from ?? "").trimmingCharacters(in: .whitespaces)
        let to = (r.to ?? "").trimmingCharacters(in: .whitespaces)
        if !from.isEmpty && !to.isEmpty { return "\(from) → \(to)" }
        let t = (r.title ?? "").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "未命名行程" : t
    }

    private static func monthOf(_ date: String?) -> Int? {
        guard let iso = DateText.isoDate(date) else { return nil }
        let m = Int(iso.dropFirst(5).prefix(2)) ?? 0
        return (1...12).contains(m) ? m - 1 : nil
    }

    /// 转成天序号，用于平均间隔；解析失败返回 nil。
    private static func dayNumber(_ iso: String) -> Int? {
        guard let d = DateText.date(iso) else { return nil }
        return Int(d.timeIntervalSince1970 / 86_400)
    }
}
