import Foundation

/// 五个统计桶，与 `album-model` 的 all / train / plane / other 一致。
enum StatBucket: String, CaseIterable, Identifiable {
    case all, train, plane, other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全部票根"
        case .train: return "火车票"
        case .plane: return "飞机票"
        case .other: return "其他票种"
        }
    }

    static func of(_ kind: String) -> StatBucket {
        switch kind {
        case "火车": return .train
        case "航班": return .plane
        default: return .other
        }
    }
}

/// 珍藏册筛选状态，语义与 5.5 的 {stat, kind, year, city} 一致。
struct AlbumFilter: Equatable {
    var stat: StatBucket = .all
    var kind: String = "全部"
    var year: String = ""
    var city: String = ""

    var isActive: Bool {
        stat != .all || kind != "全部" || !year.isEmpty || !city.isEmpty
    }
}

struct MonthGroup: Identifiable {
    var id: String { ym }
    let ym: String
    let label: String
    let items: [TicketRecord]
}

/// 账本四格：只按年份 + 城市收口，类别筛选不进账本。
struct AlbumLedger {
    let total: Int
    let cities: Int
    let km: Double
    let spend: Double
}

enum AlbumModel {

    static let kinds = ["全部", "火车", "航班", "影演", "景区", "市内"]

    /// 原型 FILTERS：六组，影演合电影+演唱会，市内合地铁+公交。
    static func kindLabel(_ kind: String) -> String {
        switch kind {
        case "火车": return "火车"
        case "航班": return "航班"
        case "公交": return "公交"
        case "地铁": return "地铁"
        case "出租车": return "出租车"
        case "客运": return "客运"
        case "船": return "轮渡"
        case "电影": return "电影"
        case "景区": return "景区"
        case "演唱会": return "演唱会"
        default: return kind.isEmpty ? "票根" : kind
        }
    }

    /// 原型 matchFilter：影演 = 电影/演唱会，市内 = 地铁/公交。
    static func matchesKind(_ kind: String, filter: String) -> Bool {
        switch filter {
        case "全部": return true
        case "影演": return kind == "电影" || kind == "演唱会"
        case "市内": return kind == "地铁" || kind == "公交"
        default: return kind == filter
        }
    }

    static func counts(_ records: [TicketRecord]) -> [StatBucket: Int] {
        var m: [StatBucket: Int] = [:]
        for b in StatBucket.allCases { m[b] = 0 }
        for r in records {
            m[.all, default: 0] += 1
            m[StatBucket.of(r.kindValue), default: 0] += 1
        }
        return m
    }

    static func yearOf(_ r: TicketRecord) -> String {
        DateText.year(r.date) ?? ""
    }

    static func cityOf(_ r: TicketRecord) -> String {
        if let c = CityBook.shared.cityOfRecord(r) { return c }
        let raw = (r.city ?? "").trimmingCharacters(in: .whitespaces)
        return raw
    }

    static func years(_ records: [TicketRecord]) -> [String] {
        Array(Set(records.compactMap { yearOf($0).isEmpty ? nil : yearOf($0) })).sorted(by: >)
    }

    static func cities(_ records: [TicketRecord]) -> [String] {
        Array(Set(records.compactMap { cityOf($0).isEmpty ? nil : cityOf($0) })).sorted()
    }

    static func ledger(_ records: [TicketRecord]) -> AlbumLedger {
        AlbumLedger(
            total: records.count,
            cities: Set(records.compactMap { cityOf($0).isEmpty ? nil : cityOf($0) }).count,
            km: records.reduce(0) { $0 + ($1.km ?? 0) },
            spend: records.reduce(0) { $0 + ($1.price ?? 0) }
        )
    }

    /// 封面流：取最近一个有票根的月份，日期倒序，最多 limit 张。
    static func latestMonthRecords(_ records: [TicketRecord], limit: Int = 5) -> [TicketRecord] {
        let dated: [(String, TicketRecord)] = records.compactMap { r in
            guard let ym = monthKey(r.date) else { return nil }
            return (ym, r)
        }
        guard let latest = dated.map({ $0.0 }).max() else { return [] }
        return dated
            .filter { $0.0 == latest }
            .sorted { ($0.1.date ?? "") + ($0.1.dep ?? "") > ($1.1.date ?? "") + ($1.1.dep ?? "") }
            .prefix(limit)
            .map { $0.1 }
    }

    /// 月份键：只有 `yyyy-MM` 形态才算已知日期。
    private static func monthKey(_ date: String?) -> String? {
        let raw = date ?? ""
        guard raw.count >= 7 else { return nil }
        let s = String(raw.prefix(7))
        return s.range(of: "^\\d{4}-\\d{2}$", options: .regularExpression) != nil ? s : nil
    }

    static func filter(_ records: [TicketRecord], _ f: AlbumFilter) -> [TicketRecord] {
        records.filter { r in
            (f.stat == .all || StatBucket.of(r.kindValue) == f.stat) &&
                (f.kind == "全部" || matchesKind(r.kindValue, filter: f.kind)) &&
                (f.year.isEmpty || yearOf(r) == f.year) &&
                (f.city.isEmpty || cityOf(r) == f.city)
        }
    }

    /// 按年月分组，组内按 日期+出发时间 倒序；未知日期归到最后。
    static func groupByMonth(_ records: [TicketRecord]) -> [MonthGroup] {
        let sorted = records.sorted { ($0.date ?? "") + ($0.dep ?? "") > ($1.date ?? "") + ($1.dep ?? "") }
        var order: [String] = []
        var map: [String: [TicketRecord]] = [:]
        for r in sorted {
            let ym = monthKey(r.date) ?? "unknown"
            if map[ym] == nil { order.append(ym); map[ym] = [] }
            map[ym]?.append(r)
        }
        let known = order.filter { $0 != "unknown" }.sorted(by: >)
        let unknown = order.filter { $0 == "unknown" }
        return (known + unknown).map { ym in
            let label: String
            if ym == "unknown" {
                label = "日期未知"
            } else {
                let parts = ym.split(separator: "-")
                label = "\(parts[0]) 年 \(Int(parts[1]) ?? 0) 月"
            }
            return MonthGroup(ym: ym, label: label, items: map[ym] ?? [])
        }
    }

    static func priceText(_ price: Double?) -> String {
        guard let v = price else { return "—" }
        let abs = Swift.abs(v)
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.minimumFractionDigits = abs.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
        f.maximumFractionDigits = 2
        let body = f.string(from: NSNumber(value: abs)) ?? String(format: "%.2f", abs)
        return "¥" + (v < 0 ? "-" : "") + body
    }

    /// 行程标题：行程类票种 =「出发 → 到达」；场馆类 = 片名 / 景区名 / 演出名。
    static func titleOf(_ r: TicketRecord) -> String {
        let from = ((r.from ?? "").isEmpty ? (r.fromCity ?? "") : (r.from ?? "")).trimmingCharacters(in: .whitespaces)
        let to = ((r.to ?? "").isEmpty ? (r.toCity ?? "") : (r.to ?? "")).trimmingCharacters(in: .whitespaces)
        switch r.kindValue {
        case "电影":
            let t = (r.title ?? "").trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? (r.cinema ?? r.venue ?? kindLabel(r.kindValue)) : t
        case "景区":
            let t = (r.title ?? "").trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? (r.entrance ?? kindLabel(r.kindValue)) : t
        case "演唱会":
            let t = (r.title ?? "").trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? (r.venue ?? kindLabel(r.kindValue)) : t
        default:
            if !from.isEmpty && !to.isEmpty { return "\(from) → \(to)" }
            if !from.isEmpty { return from }
            if !to.isEmpty { return to }
            let t = (r.title ?? "").trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? kindLabel(r.kindValue) : t
        }
    }

    /// 列表副标题：按票种取不同的二三层信息，不重复标题里的区段。
    static func subtitle(_ r: TicketRecord) -> String {
        var parts: [String] = []
        switch r.kindValue {
        case "电影":
            parts = [r.cinema ?? r.venue, r.hall, r.format, r.seat].compactMap { $0 }
        case "景区", "演唱会":
            let city = cityOf(r)
            parts = [city.isEmpty ? nil : city, r.district].compactMap { $0 }
            if let f = r.format ?? r.ticketType {
                if let c = r.count { parts.append("\(f) ×\(c)") } else { parts.append(f) }
            }
        default:
            if let train = r.train {
                parts.append(r.kindValue == "火车" ? "\(train) 次" : train)
            }
            if let s = r.seatClass ?? r.format { parts.append(s) }
            if let seat = r.seat {
                if let carriage = r.carriage { parts.append("\(carriage) 车 \(seat)") } else { parts.append(seat) }
            }
        }
        let joined = parts.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: " · ")
        return joined.isEmpty ? kindLabel(r.kindValue) : joined
    }

    /// 只读详情行，顺序与 5.5 的 album-model 详情一致。
    static func detailRows(_ r: TicketRecord) -> [(String, String)] {
        var rows: [(String, String)] = []
        func add(_ k: String, _ v: String?) {
            guard let v, !v.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            rows.append((k, v))
        }

        add("票种", kindLabel(r.kindValue) + ((r.emu ?? r.model).map { " · \($0)" } ?? ""))
        add("出发 / 到达", [r.from, r.to].compactMap { $0 }.joined(separator: " → "))

        var dateTime: [String] = []
        if let d = r.date, !d.isEmpty { dateTime.append(d) }
        let times = [r.dep, r.arr].compactMap { $0 }.joined(separator: " → ")
        if !times.isEmpty { dateTime.append(times) }
        add("日期 / 时间", dateTime.isEmpty ? nil : dateTime.joined(separator: " · "))

        let seatClass = [r.seatClass, r.format].compactMap { $0 }.joined(separator: " · ")
        add("席别", seatClass.isEmpty ? nil : seatClass)

        if ["火车", "航班", "客运", "船"].contains(r.kindValue) {
            let carriage = r.carriage.map { "\($0) 车" }
            let v = [carriage, r.seat].compactMap { $0 }.joined(separator: " ")
            add("车厢 / 座位", v.isEmpty ? nil : v)
        } else {
            let count = r.count.map { "\($0) 人" }
            let v = [r.seat, count].compactMap { $0 }.joined(separator: " · ")
            add("座位 / 人数", v.isEmpty ? nil : v)
        }

        add("票价", r.price == nil ? nil : priceText(r.price))
        add("里程", r.km.map { "\(Int($0.rounded(.down))) km" })
        if let p = r.punctuality {
            add("正晚点", p)
        } else if let s = r.status, s != "正常" {
            add("正晚点", s)
        }
        let city = cityOf(r)
        add("城市", city.isEmpty ? nil : city)
        add("区县", r.district)
        add("场馆", r.venue ?? r.cinema)
        let hall = [r.hall, r.zone].compactMap { $0 }.joined(separator: " · ")
        add("厅 / 分区", hall.isEmpty ? nil : hall)
        add("检票 / 入口", r.gate ?? r.entrance)
        add("取票码", r.ticketCode)
        add("票号", r.ticketNo)
        add("订单号", r.orderNo)
        add("备注", r.note)
        if let millis = r.addedAt {
            let d = Date(timeIntervalSince1970: Double(millis) / 1000)
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH:mm"
            add("入册时间", f.string(from: d))
        }
        return rows
    }

    static var todayText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
