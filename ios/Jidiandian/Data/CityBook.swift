import Foundation

/// 城市解析：把 5.5 备份里的站点名 / 机场名 / 场馆名归一成城市。
///
/// 与安卓 `CityResolver` 完全同一套数据与判定顺序，资源就用地图的三个原文件：
///  - `coords.json`：`cities`（城市坐标）、`stationCities`（车站→城市）、`cityProvince`（城市→省）
///  - `airports.txt`：`三字码|城市|英文|机场名`
///  - `scenic.txt`：`名称|城市|区县|等级`
///
/// 解析不出来返回 nil，由调用方降级（不计入、不崩）。
final class CityBook {

    static let shared = CityBook()

    /// 有明确出发/到达的交通票种。
    static let transport: Set<String> = ["火车", "航班", "公交", "地铁", "出租车", "客运", "船"]

    private static let suffixes = ["国际机场", "航站楼", "火车站", "高铁站", "机场", "站"]

    private var cityCoords: [String: CGPoint] = [:]
    private var stationCity: [String: String] = [:]
    private var province: [String: String] = [:]
    private var airportCity: [String: String] = [:]
    private var scenicCity: [String: String] = [:]
    /// 城市名按长度倒序，前缀匹配时优先「洛阳」而不是更短的同名前缀。
    private var cityNames: [String] = []

    private init() {
        load()
    }

    // MARK: - 查询

    func cityOfPlace(_ raw: String?) -> String? {
        guard let variants = variants(raw) else { return nil }

        // 1. 城市名本身，或车站全名
        for v in variants {
            if cityCoords[v] != nil { return v }
            if let c = stationCity[v] { return c }
        }
        // 2. 城市名前缀：成都天府 / 北京大兴 / 上海虹桥 / 洛阳龙门
        for v in variants where v.count >= 2 {
            if let hit = cityNames.first(where: { v.hasPrefix($0) }) { return hit }
        }
        // 3. 机场名：成都天府 / 双流 → 成都
        for v in variants where v.count >= 2 {
            if let c = airportCity[v] { return c }
            if let hit = airportCity.first(where: { name, _ in
                guard name.count >= 2 else { return false }
                return name.hasPrefix(v) || v.hasPrefix(name) || v.contains(name) || name.contains(v)
            }) {
                return hit.value
            }
        }
        // 4. 景区名
        for v in variants {
            if let c = scenicCity[v] { return c }
        }
        return nil
    }

    func coordOf(_ city: String?) -> CGPoint? {
        guard let city else { return nil }
        return cityCoords[city]
    }

    func provinceOf(_ city: String?) -> String? {
        guard let city else { return nil }
        return province[city]
    }

    /// 交通票的起终点；优先 from/to，缺一侧时用标题里的「A → B」逐侧补齐。
    func routeOf(_ r: TicketRecord) -> (String, String)? {
        let title = titleRoute(r)
        let from = cityOfPlace(r.fromCity) ?? cityOfPlace(r.from) ?? title?.0
        let to = cityOfPlace(r.toCity) ?? cityOfPlace(r.to) ?? title?.1
        if let from, let to { return (from, to) }
        return nil
    }

    /// 一条记录涉及的全部城市：交通票两端、场馆票的城市字段与场馆/景区。
    func citiesOf(_ r: TicketRecord) -> [String] {
        var out: [String] = []
        func add(_ s: String?) { if let s, !out.contains(s) { out.append(s) } }

        add(cityOfPlace(r.city))
        if Self.transport.contains(r.kindValue) {
            add(cityOfPlace(r.fromCity))
            add(cityOfPlace(r.from))
            add(cityOfPlace(r.toCity))
            add(cityOfPlace(r.to))
        }
        if let route = routeOf(r) {
            add(route.0)
            add(route.1)
        }
        if !Self.transport.contains(r.kindValue) {
            add(cityOfPlace(r.venue))
            add(cityOfPlace(r.cinema))
        }
        return out
    }

    /// 抵达城市：年报与账本的主口径。
    func arrivalCityOf(_ r: TicketRecord) -> String? {
        if Self.transport.contains(r.kindValue) {
            if let c = cityOfPlace(r.toCity) { return c }
            if let c = cityOfPlace(r.to) { return c }
            if let route = routeOf(r) { return route.1 }
            if let c = cityOfPlace(r.city) { return c }
            if let c = cityOfPlace(r.fromCity) { return c }
            return cityOfPlace(r.from)
        }
        if let c = cityOfPlace(r.city) { return c }
        if let c = cityOfPlace(r.venue) { return c }
        if let c = cityOfPlace(r.cinema) { return c }
        return citiesOf(r).first
    }

    /// 珍藏册 / 账本用：抵达城市优先，解析不出退回记录涉及的城市。
    func cityOfRecord(_ r: TicketRecord) -> String? {
        arrivalCityOf(r) ?? citiesOf(r).first
    }

    func provincesOf(_ records: [TicketRecord]) -> Set<String> {
        Set(records.compactMap { provinceOf(arrivalCityOf($0)) })
    }

    func provincesOfCities(_ cities: [String]) -> Set<String> {
        Set(cities.compactMap { provinceOf($0) })
    }

    // MARK: - 内部

    private func titleRoute(_ r: TicketRecord) -> (String?, String?)? {
        let title = (r.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { return nil }
        let parts = title
            .replacingOccurrences(of: "->", with: "→")
            .split(separator: "→")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if parts.count < 2 { return nil }
        let a = cityOfPlace(parts[0])
        let b = cityOfPlace(parts[1])
        return (a != nil || b != nil) ? (a, b) : nil
    }

    /// 原名 + 去机场/车站后缀 + 去「市」+ 去方位字，按顺序保留。
    private func variants(_ raw: String?) -> [String]? {
        guard var base = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        base = base.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        if base.isEmpty { return nil }

        var out: [String] = [base]
        func push(_ s: String) { if !out.contains(s) { out.append(s) } }

        for suffix in Self.suffixes where base.count > suffix.count && base.hasSuffix(suffix) {
            base.removeLast(suffix.count)
            push(base)
        }
        for v in out where v.count > 1 && v.hasSuffix("市") {
            push(String(v.dropLast()))
        }
        if let dir = base.last, "东南西北".contains(dir), base.count > 2 {
            push(String(base.dropLast()))
        }
        return out
    }

    private func load() {
        loadCoords()
        loadAirports()
        loadScenic()
        cityNames = cityCoords.keys.sorted { $0.count > $1.count }
    }

    private func loadCoords() {
        guard let data = BundleResource.data("coords", "json"),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        if let cities = root["cities"] as? [String: Any] {
            for (name, value) in cities {
                guard let arr = value as? [Any], arr.count >= 2,
                      let x = (arr[0] as? NSNumber)?.doubleValue,
                      let y = (arr[1] as? NSNumber)?.doubleValue,
                      x.isFinite, y.isFinite else { continue }
                cityCoords[name] = CGPoint(x: x, y: y)
            }
        }

        if let stations = root["stationCities"] as? [String: Any] {
            for (k, v) in stations {
                if let s = v as? String, !s.isEmpty { stationCity[k] = s }
            }
        }

        if let prov = root["cityProvince"] as? [String: Any] {
            for (k, v) in prov {
                if let s = v as? String, !s.isEmpty { province[k] = s }
            }
        }
    }

    private func loadAirports() {
        guard let text = BundleResource.text("airports", "txt") else { return }
        for line in text.split(separator: "\n") {
            let p = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard p.count >= 4 else { continue }
            let city = p[1], name = p[3]
            if !city.isEmpty && !name.isEmpty { airportCity[name] = city }
        }
    }

    private func loadScenic() {
        guard let text = BundleResource.text("scenic", "txt") else { return }
        for line in text.split(separator: "\n") {
            let p = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard p.count >= 2 else { continue }
            let name = p[0], city = p[1]
            if !name.isEmpty && !city.isEmpty { scenicCity[name] = city }
        }
    }
}

/// 资源读取：XcodeGen 把 `AppResources` 目录整体放进 bundle，这里同时兼容带子目录与扁平两种布局。
enum BundleResource {

    static func url(_ name: String, _ ext: String) -> URL? {
        if let u = Bundle.main.url(forResource: name, withExtension: ext) { return u }
        if let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "AppResources") { return u }
        let dir = Bundle.main.bundleURL.appendingPathComponent("AppResources")
        let u = dir.appendingPathComponent("\(name).\(ext)")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    static func data(_ name: String, _ ext: String) -> Data? {
        guard let u = url(name, ext) else { return nil }
        return try? Data(contentsOf: u)
    }

    static func text(_ name: String, _ ext: String) -> String? {
        guard let d = data(name, ext) else { return nil }
        return String(data: d, encoding: .utf8)
    }
}
