import Foundation

/// 票根记录。字段名与安卓 `TicketRecord`（Room 实体）以及 5.5 的 localStorage 记录**逐一对应**，
/// 不改名、不合并，保证三端备份可以直接互灌。
///
/// 判别字段：
/// - `kind`：火车 / 航班 / 公交 / 地铁 / 出租车 / 客运 / 船 / 电影 / 景区 / 演唱会
/// - `mode`：5.5 备份里的旧判别字段（flight / train / bus …），导入时原样保留
///
/// 所有业务字段都是可选的：各票种只填自己那组，其余为 nil。
struct TicketRecord: Codable, Identifiable, Hashable {
    // ---- 标识 ----
    var id: String = UUID().uuidString
    var sv: Int? = 2

    // ---- 公共 ----
    var kind: String? = nil
    var mode: String? = nil
    var date: String? = nil
    var dep: String? = nil
    var arr: String? = nil
    var price: Double? = nil
    var km: Double? = nil
    var status: String? = nil
    var note: String? = nil

    // ---- 车次 / 班次 / 片名 ----
    var train: String? = nil
    var title: String? = nil
    var from: String? = nil
    var to: String? = nil
    var fromCity: String? = nil
    var toCity: String? = nil
    var fromCode: String? = nil
    var toCode: String? = nil
    var city: String? = nil
    var district: String? = nil

    // ---- 人 ----
    var name: String? = nil
    var nameEn: String? = nil

    // ---- 座位 ----
    var seatClass: String? = nil
    var seat: String? = nil
    var carriage: String? = nil
    var gate: String? = nil

    // ---- 铁路票面 ----
    var ticketNo: String? = nil
    var idNo: String? = nil
    var seatPosition: String? = nil
    var machineNo: String? = nil
    var note1: String? = nil
    var marks: String? = nil
    var model: String? = nil
    var emu: String? = nil
    var bureau: String? = nil
    var owner: String? = nil

    // ---- 航班票面 ----
    var tail: String? = nil
    var actype: String? = nil
    var acmfr: String? = nil
    var fleet: String? = nil
    var punctuality: String? = nil
    var deviation: Double? = nil
    var depPlatform: String? = nil
    var arrPlatform: String? = nil
    var ci: Int? = nil
    var airline: String? = nil
    var airlineCode: String? = nil
    var depTime: String? = nil
    var logoCustom: String? = nil
    var logoMode: String? = nil
    var headLayout: String? = nil

    // ---- 场馆票面 ----
    var venue: String? = nil
    var cinema: String? = nil
    var hall: String? = nil
    var zone: String? = nil
    var count: Int? = nil
    var entrance: String? = nil
    var ticketCode: String? = nil
    var format: String? = nil
    var language: String? = nil
    var serviceFee: Double? = nil
    var venueFee: Double? = nil
    var saleTime: String? = nil
    var staffNo: String? = nil
    var channel: String? = nil
    var orderNo: String? = nil
    var tier: String? = nil
    var ticketFormat: String? = nil
    var attendee: String? = nil
    var session: String? = nil
    var ticketType: String? = nil
    var entrySlot: String? = nil
    var entryCode: String? = nil
    var validity: String? = nil
    var refundRule: String? = nil
    var inclusions: String? = nil
    var poster: String? = nil

    // ---- 交通票面 ----
    var ship: String? = nil
    var via: String? = nil
    var invoiceNo: String? = nil
    var plate: String? = nil
    var vehicleNo: String? = nil

    // ---- 票面开关 ----
    var showQr: Bool? = nil
    var showBar: Bool? = nil

    // ---- 票面配置与快照 ----
    var faceStyle: String? = nil
    var faceColor: String? = nil
    var thumb: String? = nil
    var adjust: String? = nil
    var tk: String? = nil
    var sample: Bool? = nil

    // ---- 时间戳（毫秒）----
    var createdAt: Int64? = nil
    var updatedAt: Int64? = nil
    var addedAt: Int64? = nil

    enum CodingKeys: String, CodingKey {
        case id, sv, kind, mode, date, dep, arr, price, km, status, note
        case train, title, from, to, fromCity, toCity, fromCode, toCode, city, district
        case name, nameEn
        case seatClass, seat, carriage, gate
        case ticketNo, idNo, seatPosition, machineNo, note1, marks, model, emu, bureau, owner
        case tail, actype, acmfr, fleet, punctuality, deviation
        case depPlatform, arrPlatform, ci, airline, airlineCode, depTime
        case logoCustom, logoMode, headLayout
        case venue, cinema, hall, zone, count, entrance, ticketCode, format, language
        case serviceFee, venueFee, saleTime, staffNo, channel, orderNo, tier, ticketFormat
        case attendee, session, ticketType, entrySlot, entryCode, validity, refundRule, inclusions, poster
        case ship, via, invoiceNo, plate, vehicleNo
        case showQr, showBar
        case faceStyle, faceColor, thumb, adjust, tk, sample
        case createdAt, updatedAt
        case addedAt = "__addedAt"
    }

    init() {}

    // MARK: 便捷取值

    var kindValue: String { kind ?? "" }

    /// 票面上的起讫：优先用 `from/to`，航班与交通票面用 `dep/arr`。
    var departureText: String {
        if let f = from, !f.isEmpty { return f }
        if let d = dep, !d.isEmpty { return d }
        return "—"
    }

    var arrivalText: String {
        if let t = to, !t.isEmpty { return t }
        if let a = arr, !a.isEmpty { return a }
        return "—"
    }

    /// 参与城市统计的名字：车站名优先映射到城市，取不到就用原名。
    var cityNames: [String] {
        var out: [String] = []
        for raw in [fromCity, toCity, city] {
            if let v = raw?.trimmingCharacters(in: .whitespaces), !v.isEmpty { out.append(v) }
        }
        if out.isEmpty {
            for raw in [from, to, dep, arr] {
                if let v = raw?.trimmingCharacters(in: .whitespaces), !v.isEmpty { out.append(v) }
            }
        }
        return out
    }
}

extension TicketRecord {
    /// 示例票根判定：示例导入时同时打 `sample` 标记并带 `smp-` 前缀（与安卓 6.3.1 同口径）。
    static func isSample(_ record: TicketRecord) -> Bool {
        record.sample == true || record.id.hasPrefix("smp-")
    }
}
