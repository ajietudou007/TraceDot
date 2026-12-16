import Foundation

/// 珍藏册「导入示例」：沿用 5.5 的 10 个票种，每个票种各 4 张、同票种内票面模板不重复。
/// id 固定为 `smp-<票种>-<序号>`：重复导入只跳过，不会无限堆叠（与安卓 `SampleTickets.kt` 同口径）。
enum SampleTickets {

    private struct RailSeed {
        let style, from, to, train, seatClass, carriage, seat: String
        let price, km: Double
        let dep, arr, name, idNo: String
        let marks: String?
    }

    private struct AirSeed {
        let style, fromCity, toCity, from, fromCode, to, toCode: String
        let airline, code, no: String
        let dep, takeoff, arr, gate, seat, cabin: String
        let price, km: Double
        let tail, actype: String
    }

    private struct RoadSeed {
        let style, kind, mode: String
        let city, line, from, to: String
        let price, km: Double
        let dep, seat: String
    }

    private struct VenueSeed {
        let style, kind, mode: String
        let title, city, place, hall, seat: String
        let price: Double
        let dep: String
    }

    private static let rails: [RailSeed] = [
        RailSeed(style: "blue", from: "北京南", to: "上海虹桥", train: "G101", seatClass: "二等座", carriage: "06车", seat: "12A", price: 553, km: 1318, dep: "08:00", arr: "12:36", name: "陈星野", idNo: "110101199003074512", marks: nil),
        RailSeed(style: "red", from: "广州南", to: "深圳北", train: "G6241", seatClass: "一等座", carriage: "03车", seat: "08F", price: 94.5, km: 102, dep: "09:12", arr: "09:48", name: "林一舟", idNo: "440304199512183329", marks: "学"),
        RailSeed(style: "blueMag", from: "杭州东", to: "南京南", train: "G7642", seatClass: "商务座", carriage: "01车", seat: "02A", price: 398, km: 256, dep: "14:05", arr: "15:22", name: "苏晚", idNo: "330106199807211640", marks: nil),
        RailSeed(style: "redPaper", from: "成都东", to: "重庆北", train: "D5102", seatClass: "硬卧", carriage: "09车", seat: "018下铺", price: 96, km: 308, dep: "19:40", arr: "21:55", name: "周叙", idNo: "510107198709132210", marks: "网"),
    ]

    private static let airs: [AirSeed] = [
        AirSeed(style: "classic", fromCity: "北京", toCity: "上海", from: "首都国际机场", fromCode: "PEK", to: "虹桥国际机场", toCode: "SHA", airline: "中国东方航空", code: "MU", no: "MU5137", dep: "07:20", takeoff: "08:05", arr: "10:20", gate: "C12", seat: "32A", cabin: "经济舱", price: 780, km: 1080, tail: "B-2019", actype: "A330-300"),
        AirSeed(style: "p1", fromCity: "广州", toCity: "成都", from: "白云国际机场", fromCode: "CAN", to: "天府国际机场", toCode: "TFU", airline: "中国国际航空", code: "CA", no: "CA4302", dep: "13:35", takeoff: "14:20", arr: "17:05", gate: "B06", seat: "18F", cabin: "公务舱", price: 1680, km: 1245, tail: "B-5916", actype: "A320neo"),
        AirSeed(style: "p2", fromCity: "深圳", toCity: "杭州", from: "宝安国际机场", fromCode: "SZX", to: "萧山国际机场", toCode: "HGH", airline: "中国南方航空", code: "CZ", no: "CZ3863", dep: "18:50", takeoff: "19:35", arr: "21:40", gate: "A21", seat: "27C", cabin: "经济舱", price: 620, km: 1090, tail: "B-6621", actype: "A321"),
        AirSeed(style: "p5", fromCity: "西安", toCity: "昆明", from: "咸阳国际机场", fromCode: "XIY", to: "长水国际机场", toCode: "KMG", airline: "海南航空", code: "HU", no: "HU7311", dep: "10:15", takeoff: "11:00", arr: "13:25", gate: "D09", seat: "11A", cabin: "经济舱", price: 890, km: 1480, tail: "B-1542", actype: "B737-800"),
    ]

    private static let roads: [RoadSeed] = [
        RoadSeed(style: "b1", kind: "公交", mode: "bus", city: "北京", line: "1路", from: "天安门东", to: "国贸", price: 2, km: 12, dep: "07:42", seat: "无座"),
        RoadSeed(style: "b2", kind: "公交", mode: "bus", city: "上海", line: "71路", from: "外滩", to: "虹桥枢纽", price: 2, km: 15, dep: "18:06", seat: "无座"),
        RoadSeed(style: "b3", kind: "公交", mode: "bus", city: "杭州", line: "7路", from: "灵隐", to: "城站火车站", price: 3, km: 11, dep: "09:15", seat: "无座"),
        RoadSeed(style: "b4", kind: "公交", mode: "bus", city: "成都", line: "47路", from: "春熙路", to: "宽窄巷子", price: 2, km: 8, dep: "16:38", seat: "无座"),
        RoadSeed(style: "m1", kind: "地铁", mode: "metro", city: "上海", line: "2号线", from: "人民广场", to: "陆家嘴", price: 4, km: 9, dep: "08:12", seat: "无座"),
        RoadSeed(style: "m2", kind: "地铁", mode: "metro", city: "北京", line: "10号线", from: "国贸", to: "三元桥", price: 3, km: 11, dep: "18:44", seat: "无座"),
        RoadSeed(style: "m3", kind: "地铁", mode: "metro", city: "广州", line: "3号线", from: "体育西路", to: "珠江新城", price: 4, km: 6, dep: "12:26", seat: "无座"),
        RoadSeed(style: "m4", kind: "地铁", mode: "metro", city: "深圳", line: "1号线", from: "会展中心", to: "世界之窗", price: 5, km: 14, dep: "21:03", seat: "无座"),
        RoadSeed(style: "t1", kind: "出租车", mode: "taxi", city: "杭州", line: "出租车", from: "西湖风景区", to: "杭州东站", price: 38, km: 18, dep: "17:20", seat: "无座"),
        RoadSeed(style: "t2", kind: "出租车", mode: "taxi", city: "上海", line: "出租车", from: "虹桥机场 T2", to: "静安寺", price: 86, km: 22, dep: "09:05", seat: "无座"),
        RoadSeed(style: "t3", kind: "出租车", mode: "taxi", city: "北京", line: "出租车", from: "三里屯", to: "北京南站", price: 54, km: 16, dep: "06:48", seat: "无座"),
        RoadSeed(style: "t4", kind: "出租车", mode: "taxi", city: "成都", line: "出租车", from: "宽窄巷子", to: "双流机场", price: 71, km: 21, dep: "20:31", seat: "无座"),
        RoadSeed(style: "c1", kind: "客运", mode: "coach", city: "南京", line: "宁杭高速班线", from: "南京汽车客运站", to: "杭州汽车东站", price: 88, km: 246, dep: "07:30", seat: "12号座"),
        RoadSeed(style: "c2", kind: "客运", mode: "coach", city: "厦门", line: "厦漳快线", from: "梧村汽车站", to: "漳州客运中心", price: 24, km: 52, dep: "10:10", seat: "8号座"),
        RoadSeed(style: "c3", kind: "客运", mode: "coach", city: "昆明", line: "昆大班线", from: "西部客运站", to: "大理汽车站", price: 96, km: 330, dep: "08:40", seat: "21号座"),
        RoadSeed(style: "c4", kind: "客运", mode: "coach", city: "青岛", line: "青潍快客", from: "青岛长途站", to: "潍坊汽车站", price: 55, km: 158, dep: "15:25", seat: "5号座"),
        RoadSeed(style: "s1", kind: "船", mode: "ferry", city: "厦门", line: "轮渡", from: "厦门轮渡码头", to: "鼓浪屿三丘田码头", price: 35, km: 2, dep: "09:30", seat: "无座"),
        RoadSeed(style: "s2", kind: "船", mode: "ferry", city: "珠海", line: "九洲港快船", from: "九洲港", to: "蛇口港", price: 175, km: 36, dep: "11:00", seat: "经济舱"),
        RoadSeed(style: "s3", kind: "船", mode: "ferry", city: "大连", line: "大连—烟台", from: "大连港客运站", to: "烟台港", price: 210, km: 87, dep: "20:30", seat: "三等舱"),
        RoadSeed(style: "s4", kind: "船", mode: "ferry", city: "舟山", line: "沈家门—普陀山", from: "沈家门码头", to: "普陀山码头", price: 28, km: 6, dep: "07:55", seat: "无座"),
    ]

    private static let venues: [VenueSeed] = [
        VenueSeed(style: "f1", kind: "电影", mode: "movie", title: "星际穿越", city: "北京", place: "万达影城（朝阳大悦城店）", hall: "6号厅", seat: "7排 8座", price: 45, dep: "19:30"),
        VenueSeed(style: "f2", kind: "电影", mode: "movie", title: "流浪地球 2", city: "上海", place: "百丽宫影城（港汇恒隆店）", hall: "2号厅", seat: "5排 6座", price: 58, dep: "20:10"),
        VenueSeed(style: "s1", kind: "电影", mode: "movie", title: "海上钢琴师", city: "杭州", place: "CGV影城（西溪印象城店）", hall: "4号厅", seat: "9排 11座", price: 39, dep: "18:40"),
        VenueSeed(style: "s2", kind: "电影", mode: "movie", title: "爱在黎明破晓前", city: "成都", place: "太平洋影城（王府井店）", hall: "3号厅", seat: "6排 5座", price: 35, dep: "21:00"),
        VenueSeed(style: "j1", kind: "景区", mode: "scenic", title: "西湖", city: "杭州", place: "西湖风景名胜区", hall: "断桥残雪入口", seat: "成人票 2 张", price: 70, dep: "08:30"),
        VenueSeed(style: "j2", kind: "景区", mode: "scenic", title: "黄山", city: "黄山", place: "黄山风景区", hall: "云谷寺入口", seat: "成人票 1 张", price: 190, dep: "07:00"),
        VenueSeed(style: "j3", kind: "景区", mode: "scenic", title: "故宫博物院", city: "北京", place: "故宫博物院", hall: "午门入口", seat: "成人票 2 张", price: 60, dep: "09:00"),
        VenueSeed(style: "j4", kind: "景区", mode: "scenic", title: "鼓浪屿", city: "厦门", place: "鼓浪屿风景名胜区", hall: "三丘田码头", seat: "成人票 2 张", price: 100, dep: "10:30"),
        VenueSeed(style: "g1", kind: "演唱会", mode: "concert", title: "五月天「回到那一天」", city: "上海", place: "上海体育场", hall: "内场 A 区", seat: "A-12", price: 855, dep: "19:30"),
        VenueSeed(style: "g2", kind: "演唱会", mode: "concert", title: "林俊杰 JJ20 世界巡回演唱会", city: "北京", place: "国家体育场（鸟巢）", hall: "看台 105 区", seat: "12排 18号", price: 680, dep: "20:00"),
        VenueSeed(style: "g3", kind: "演唱会", mode: "concert", title: "薛之谦「天外来物」", city: "广州", place: "广州体育馆", hall: "内场 B 区", seat: "B-08", price: 588, dep: "19:00"),
        VenueSeed(style: "g4", kind: "演唱会", mode: "concert", title: "周杰伦「嘉年华」", city: "杭州", place: "杭州奥体中心体育场", hall: "看台 218 区", seat: "8排 21号", price: 1080, dep: "19:45"),
    ]

    /// 生成 40 张示例票根。日期按 7 天递减，保证月份分组里有内容。
    static func build(now: Date = Date()) -> [TicketRecord] {
        let stamp = Int64(Date().timeIntervalSince1970 * 1000)
        let calendar = Calendar.current
        var out: [TicketRecord] = []
        out.reserveCapacity(40)
        var idx: Int64 = 0

        func day(_ step: Int) -> String {
            let date = calendar.date(byAdding: .day, value: -step * 7, to: now) ?? now
            return WsDate.string(date)
        }

        func common(_ id: String, _ kind: String, _ mode: String, _ style: String, _ step: Int) -> TicketRecord {
            var r = TicketRecord()
            r.id = id
            r.kind = kind
            r.mode = mode
            r.faceStyle = style
            r.sample = true
            r.date = day(step)
            r.createdAt = stamp + idx
            r.updatedAt = stamp + idx
            r.addedAt = stamp + idx
            return r
        }

        for (i, s) in rails.enumerated() {
            var r = common("smp-rail-\(i)", "火车", "train", s.style, i)
            r.train = s.train
            r.from = s.from
            r.to = s.to
            r.seatClass = s.seatClass
            r.carriage = s.carriage
            r.seat = s.seat
            r.price = s.price
            r.km = s.km
            r.dep = s.dep
            r.arr = s.arr
            r.name = s.name
            r.idNo = s.idNo
            r.marks = s.marks
            r.ticketNo = "E\(120_000_000 + i * 137)"
            r.note1 = "报销凭证 遗失不补 退票改签时必须交回车站"
            r.machineNo = "0452"
            r.gate = "2A"
            r.model = "CR400AF"
            r.emu = "CR400AF-2019"
            r.bureau = "北京局集团"
            r.owner = "北京动车段"
            r.depPlatform = "3"
            r.arrPlatform = "6"
            r.punctuality = "正点"
            r.deviation = 0
            out.append(r)
            idx += 1
        }

        for (i, s) in airs.enumerated() {
            var r = common("smp-air-\(i)", "航班", "flight", s.style, i)
            r.fromCity = s.fromCity
            r.toCity = s.toCity
            r.from = s.from
            r.to = s.to
            r.fromCode = s.fromCode
            r.toCode = s.toCode
            r.airline = s.airline
            r.airlineCode = s.code
            r.train = s.no
            r.date = day(i)
            r.dep = s.dep
            r.depTime = s.takeoff
            r.arr = s.arr
            r.gate = s.gate
            r.seat = s.seat
            r.seatClass = s.cabin
            r.price = s.price
            r.km = s.km
            r.tail = s.tail
            r.actype = s.actype
            r.acmfr = "AIRBUS"
            r.fleet = "股份公司"
            r.depPlatform = "T2"
            r.arrPlatform = "T3"
            r.ci = 1
            r.name = ["陈星野", "林一舟", "苏晚", "周叙"][i]
            r.nameEn = ["CHEN XINGYE", "LIN YIZHOU", "SU WAN", "ZHOU XU"][i]
            r.ticketNo = "781\(2_345_678_900 + i)"
            r.punctuality = "正点"
            r.deviation = 0
            r.note = "请提前 40 分钟到达登机口"
            out.append(r)
            idx += 1
        }

        for (i, s) in roads.enumerated() {
            let kindStep = i / 4
            var r = common("smp-road-\(i)", s.kind, s.mode, s.style, kindStep * 4 + (i % 4) + 1)
            r.city = s.city
            r.train = s.line
            r.from = s.from
            r.to = s.to
            r.price = s.price
            r.km = s.km
            r.dep = s.dep
            r.seat = s.seat
            r.ship = s.mode == "ferry" ? s.line : nil
            r.invoiceNo = s.mode == "taxi" ? "1100\(1_100_000 + i * 7919)" : nil
            r.ticketNo = (s.mode == "metro" || s.mode == "bus") ? "2100\(3_000_000 + i * 613)" : nil
            out.append(r)
            idx += 1
        }

        for (i, s) in venues.enumerated() {
            var r = common("smp-venue-\(i)", s.kind, s.mode, s.style, (i / 4) * 4 + (i % 4) + 2)
            switch s.mode {
            case "movie":
                r.title = s.title
                r.city = s.city
                r.cinema = s.place
                r.hall = s.hall
                r.seat = s.seat
                r.price = s.price
                r.dep = s.dep
                r.ticketCode = "8842\(1000 + i * 37)"
                r.format = "2D"
                r.language = "原版"
                r.ticketNo = "0210\(8_000_000 + i * 421)"
                r.serviceFee = 3
                r.venueFee = 1
                r.saleTime = "2026-10-2\(i) 12:0\(i)"
                r.staffNo = "A10\(i)"
                r.channel = "官方小程序"
                r.orderNo = "DD2026102\(1000 + i)"
            case "scenic":
                r.title = s.title
                r.city = s.city
                r.district = nil
                r.entrance = s.place
                r.count = 2
                r.price = s.price
                r.dep = s.dep
                r.ticketType = "成人票"
                r.entrySlot = "\(s.dep) 入园"
                r.entryCode = "SC\(600_000 + i * 131)"
                r.validity = "当日有效"
                r.refundRule = "未使用可退，使用后不可退"
                r.inclusions = "景区大门票"
                r.orderNo = "JQ2026\(70_000 + i)"
            default:
                r.title = s.title
                r.city = s.city
                r.venue = s.place
                r.zone = s.hall
                r.seat = s.seat
                r.price = s.price
                r.dep = s.dep
                r.tier = "看台票"
                r.ticketFormat = "电子票"
                r.ticketCode = "CN\(900_000 + i * 173)"
                r.attendee = "陈星野"
                r.gate = "\(1 + i) 号门"
                r.session = String(format: "2026-11-%02d 19:30", 20 + (i - 8))
                r.orderNo = "YC2026\(50_000 + i)"
            }
            out.append(r)
            idx += 1
        }

        return out
    }
}
