import Foundation

/// 成就定义：与安卓 `Achievement.kt` 逐条对齐（id / 标题 / 描述 / 分组 / 阈值 / 图标 / 隐藏）。
struct AchievementDef: Identifiable {
    let id: String
    let title: String
    let desc: String
    let group: String
    let target: Int
    /// 安卓 Lucide 图标名，iOS 用 `AchievementIcon.symbol` 映射到 SF Symbols。
    let icon: String
    let hidden: Bool
    let progress: (AchievementStats) -> Int

    init(_ id: String, _ title: String, _ desc: String, _ group: String, _ target: Int,
         _ icon: String, hidden: Bool = false, progress: @escaping (AchievementStats) -> Int) {
        self.id = id
        self.title = title
        self.desc = desc
        self.group = group
        self.target = target
        self.icon = icon
        self.hidden = hidden
        self.progress = progress
    }
}

struct AchievementState: Identifiable {
    let def: AchievementDef
    let progress: Int
    let unlocked: Bool

    var id: String { def.id }
    var ratio: Double {
        guard def.target > 0 else { return 0 }
        return min(1, max(0, Double(progress) / Double(def.target)))
    }
}

/// 一次遍历算出的全部指标，规则只读它，避免重复扫描记录。
struct AchievementStats {
    var total = 0
    var km = 0
    var price = 0
    var kinds: Set<String> = []
    var cityCount = 0
    var trains = 0
    var gTrains = 0
    var dTrains = 0
    var greenTrains = 0
    var cTrains = 0
    var zTrains = 0
    var tTrains = 0
    var sTrains = 0
    var nightTrains = 0
    var sleeper = 0
    var standing = 0
    var hk = 0
    var models: Set<String> = []
    var bureaus: Set<String> = []
    var plateau = 0
    var mohe = 0
    var fuyuan = 0
    var flights = 0
    var airlines: Set<String> = []
    var firstClass = 0
    var wideBody = 0
    var nightFlights = 0
    var specialAirports = 0
    var borderCount = 0
    var maxRoundTrip = 0
    var loopTrips = 0
    var movies = 0
    var scenics = 0
    var concerts = 0
    var venues: Set<String> = []
    var cinemas: Set<String> = []
    var metro = 0
    var bus = 0
    var taxi = 0
    var ferry = 0
    var coach = 0
    var maxStreak = 0
    var thumbPercent = 0
    var maxSameDay = 0
    var monthsCovered = 0
    var dawnTrips = 0
    var earlyTrips = 0
    var weekendTrips = 0
    var weekdayTrips = 0
    var holidayTrips = 0
    var springTrips = 0
    var summerTrips = 0
    var autumnTrips = 0
    var winterTrips = 0
    var yearTrips = 0
    var longTrips = 0
    var shortTrips = 0
    var maxSingleKm = 0
    var maxSinglePrice = 0
}

enum AchievementEngine {

    private static let borderKeys = ["乌鲁木齐", "喀什", "拉萨", "日喀则", "哈尔滨", "漠河", "海口", "三亚"]
    private static let plateauKeys = ["拉萨", "日喀则"]
    private static let airportKeys = ["拉萨", "稻城", "林芝", "阿里"]

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        f.isLenient = false
        return f
    }()

    /// 与安卓 `LocalDate.parse` 同口径：只接受真实的 yyyy-MM-dd，残缺值不参与日/月统计。
    private static func parseDay(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        guard let date = dayFormatter.date(from: raw) else { return nil }
        return dayFormatter.string(from: date) == raw ? date : nil
    }

    static func stats(_ records: [TicketRecord]) -> AchievementStats {
        var s = AchievementStats()
        var km = 0.0
        var price = 0.0
        var maxSingleKm = 0.0
        var maxSinglePrice = 0.0
        var plateau = 0
        var mohe = 0
        var fuyuan = 0
        var early = 0
        var weekend = 0
        var weekday = 0
        var holiday = 0
        var spring = 0
        var summer = 0
        var autumn = 0
        var winter = 0
        var yearTrips = 0
        var longTrips = 0
        var shortTrips = 0
        let currentYear = Calendar.current.component(.year, from: Date())

        var kinds = Set<String>()
        var cities = Set<String>()
        var airlines = Set<String>()
        var models = Set<String>()
        var bureaus = Set<String>()
        var venues = Set<String>()
        var cinemas = Set<String>()
        var specialAirports = Set<String>()
        var roundTrips: [String: Int] = [:]
        var dayCount: [String: Int] = [:]
        var loopKeys = Set<String>()
        var loopTrips = 0
        var withThumb = 0
        var borderHits = Set<String>()
        var days = Set<String>()
        var months = Set<String>()

        for r in records {
            if let k = r.kind { kinds.insert(k) }
            let single = r.km ?? 0
            km += single
            let singlePrice = r.price ?? 0
            price += singlePrice
            if single > maxSingleKm { maxSingleKm = single }
            if single >= 1000 { longTrips += 1 }
            if single > 0 && single <= 100 { shortTrips += 1 }
            if singlePrice > maxSinglePrice { maxSinglePrice = singlePrice }

            if let day = parseDay(r.date) {
                let iso = dayFormatter.string(from: day)
                dayCount[iso, default: 0] += 1
                days.insert(iso)
                months.insert(String(iso.prefix(7)))
                let comps = Calendar.current.dateComponents([.year, .month, .day, .weekday], from: day)
                let month = comps.month ?? 0
                let dom = comps.day ?? 0
                let weekdayNum = comps.weekday ?? 0
                switch month {
                case 3, 4, 5: spring += 1
                case 6, 7, 8: summer += 1
                case 9, 10, 11: autumn += 1
                default: winter += 1
                }
                if weekdayNum == 1 || weekdayNum == 7 { weekend += 1 } else { weekday += 1 }
                if (comps.year ?? 0) == currentYear { yearTrips += 1 }
                let md = month * 100 + dom
                if md == 101 || md == 501 || md == 502 || md == 503 || (month == 10 && dom <= 7) {
                    holiday += 1
                }
            }

            for raw in [r.fromCity, r.toCity, r.from, r.to] {
                guard let raw else { continue }
                var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if name.hasSuffix("站") { name.removeLast() }
                if !name.isEmpty { cities.insert(name) }
                if borderKeys.contains(where: { name.contains($0) }) { borderHits.insert(name) }
            }
            if let t = r.thumb, !t.isEmpty { withThumb += 1 }

            let dep = r.dep ?? ""
            let nightDep = dep >= "22:00" || (!dep.isEmpty && dep < "05:00")
            let earlyDep = !dep.isEmpty && dep < "05:00"
            if nightDep { s.nightTrains += 1 }

            switch r.kindValue {
            case "火车":
                s.trains += 1
                let number = (r.train ?? "").uppercased()
                switch number.first {
                case "G": s.gTrains += 1
                case "D": s.dTrains += 1
                case "K": s.greenTrains += 1
                case "T": s.greenTrains += 1; s.tTrains += 1
                case "Z": s.greenTrains += 1; s.zTrains += 1
                case "C": s.cTrains += 1
                case "S": s.sTrains += 1
                default: break
                }
                if let m = r.model?.trimmingCharacters(in: .whitespaces), !m.isEmpty {
                    models.insert(m.uppercased())
                }
                if let b = r.bureau?.trimmingCharacters(in: .whitespaces), !b.isEmpty {
                    bureaus.insert(b)
                }
                var fromName = r.from ?? ""
                if fromName.hasSuffix("站") { fromName.removeLast() }
                var toName = r.to ?? ""
                if toName.hasSuffix("站") { toName.removeLast() }
                if plateauKeys.contains(where: { fromName.contains($0) || toName.contains($0) }) { plateau += 1 }
                if fromName.contains("漠河") || toName.contains("漠河") { mohe += 1 }
                if fromName.contains("抚远") || toName.contains("抚远") { fuyuan += 1 }
                if fromName.contains("香港西九龙") || toName.contains("香港西九龙") { s.hk += 1 }
                if earlyDep { early += 1 }
                let sc = r.seatClass ?? ""
                if sc.contains("卧") { s.sleeper += 1 }
                if sc.contains("无座") { s.standing += 1 }
                let key = [r.from, r.to].compactMap { $0 }.sorted().joined(separator: "|")
                if !key.isEmpty && key != "|" { roundTrips[key, default: 0] += 1 }
                let loopKey = "\(r.date ?? "nil")|\(r.from ?? "nil")|\(r.to ?? "nil")"
                if r.date != nil && r.from != nil && r.to != nil,
                   records.contains(where: { o in
                       o.id != r.id && o.date == r.date && o.from == r.to && o.to == r.from
                   }) {
                    if !loopKeys.contains(loopKey) {
                        loopKeys.insert(loopKey)
                        loopTrips += 1
                    }
                }
            case "航班":
                s.flights += 1
                if nightDep { s.nightFlights += 1 }
                if earlyDep { early += 1 }
                if let a = r.airline, !a.isEmpty { airlines.insert(a) }
                let sc = (r.seatClass ?? "").uppercased()
                if let first = sc.first, ["F", "A", "P"].contains(String(first)) { s.firstClass += 1 }
                let ac = (r.actype ?? "").uppercased().replacingOccurrences(of: " ", with: "")
                if ["A330", "A350", "A380", "B747", "B777", "B787"].contains(where: { ac.contains($0) }) {
                    s.wideBody += 1
                }
                var fromName = r.from ?? ""
                if fromName.hasSuffix("站") { fromName.removeLast() }
                var toName = r.to ?? ""
                if toName.hasSuffix("站") { toName.removeLast() }
                if let hit = airportKeys.first(where: { fromName.contains($0) || toName.contains($0) }) {
                    specialAirports.insert(hit)
                }
            case "电影": s.movies += 1
            case "景区": s.scenics += 1
            case "演唱会": s.concerts += 1
            case "地铁": s.metro += 1
            case "公交": s.bus += 1
            case "出租车": s.taxi += 1
            case "船": s.ferry += 1
            case "客运": s.coach += 1
            default: break
            }

            if r.kindValue == "电影" || r.kindValue == "演唱会" || r.kindValue == "景区" {
                if let v = r.venue?.trimmingCharacters(in: .whitespaces), !v.isEmpty { venues.insert(v) }
                if let c = r.cinema?.trimmingCharacters(in: .whitespaces), !c.isEmpty { cinemas.insert(c) }
            }
        }

        let dawnTrips = records.filter {
            ($0.kindValue == "火车" || $0.kindValue == "航班")
                && ($0.dep ?? "") >= "04:00" && ($0.dep ?? "") < "05:00"
        }.count

        // 最长连续出行天数
        var streak = 0
        let sortedDays = days.compactMap { parseDay($0) }.sorted()
        var cur = 0
        var prev: Date?
        let calendar = Calendar.current
        for day in sortedDays {
            if let prev, let next = calendar.date(byAdding: .day, value: 1, to: prev),
               calendar.isDate(next, inSameDayAs: day) {
                cur += 1
            } else {
                cur = 1
            }
            if cur > streak { streak = cur }
            prev = day
        }

        s.total = records.count
        s.km = Int(km.rounded(.towardZero))
        s.price = Int(price.rounded(.towardZero))
        s.kinds = kinds
        s.cityCount = cities.count
        s.models = models
        s.bureaus = bureaus
        s.plateau = plateau
        s.mohe = mohe
        s.fuyuan = fuyuan
        s.airlines = airlines
        s.specialAirports = specialAirports.count
        s.borderCount = borderHits.count
        s.maxRoundTrip = roundTrips.values.max() ?? 0
        s.loopTrips = loopTrips
        s.venues = venues
        s.cinemas = cinemas
        s.maxStreak = streak
        s.thumbPercent = records.isEmpty ? 0 : withThumb * 100 / records.count
        s.maxSameDay = dayCount.values.max() ?? 0
        s.monthsCovered = months.count
        s.dawnTrips = dawnTrips
        s.earlyTrips = early
        s.weekendTrips = weekend
        s.weekdayTrips = weekday
        s.holidayTrips = holiday
        s.springTrips = spring
        s.summerTrips = summer
        s.autumnTrips = autumn
        s.winterTrips = winter
        s.yearTrips = yearTrips
        s.longTrips = longTrips
        s.shortTrips = shortTrips
        s.maxSingleKm = Int(maxSingleKm.rounded(.towardZero))
        s.maxSinglePrice = Int(maxSinglePrice.rounded(.towardZero))
        return s
    }

    /// 100 个成就。顺序即徽章墙顺序。
    static let all: [AchievementDef] = [
        // ---- 收藏与里程 ----
        AchievementDef("first", "初出茅庐", "收藏第一张票根", "收藏", 1, "Ticket") { $0.total },
        AchievementDef("ten", "小有收藏", "累计收藏 10 张票根", "收藏", 10, "Layers") { $0.total },
        AchievementDef("fifty", "半百票根", "累计收藏 50 张票根", "收藏", 50, "Package") { $0.total },
        AchievementDef("hundred", "百票人生", "累计收藏 100 张票根", "收藏", 100, "Archive") { $0.total },
        AchievementDef("price10k", "万元旅人", "累计票价达到 10,000 元", "收藏", 10000, "Wallet") { $0.price },
        AchievementDef("km1k", "千里之行", "累计里程达到 1,000 km", "里程", 1000, "Footprints") { $0.km },
        AchievementDef("km10k", "万里长征", "累计里程达到 10,000 km", "里程", 10000, "Route") { $0.km },
        AchievementDef("km50k", "五万里路", "累计里程达到 50,000 km", "里程", 50000, "Mountain") { $0.km },
        AchievementDef("km100k", "十万八千里", "累计里程达到 100,000 km", "里程", 100000, "Earth") { $0.km },

        // ---- 铁路 ----
        AchievementDef("train10", "铁道常客", "乘坐火车 10 次", "铁路", 10, "TrainFront") { $0.trains },
        AchievementDef("train50", "铁路迷", "乘坐火车 50 次", "铁路", 50, "TrainTrack") { $0.trains },
        AchievementDef("train100", "铁道人生", "乘坐火车 100 次", "铁路", 100, "TramFront") { $0.trains },
        AchievementDef("g20", "G 字头达人", "乘坐 G 字头列车 20 次", "铁路", 20, "Zap") { $0.gTrains },
        AchievementDef("d20", "动车飞驰", "乘坐 D 字头列车 20 次", "铁路", 20, "Wind") { $0.dTrains },
        AchievementDef("green10", "绿皮情怀", "乘坐 K / T / Z 列车 10 次", "铁路", 10, "Leaf") { $0.greenTrains },
        AchievementDef("night10", "夜行者", "22:00 后发车 10 次", "铁路", 10, "MoonStar") { $0.nightTrains },
        AchievementDef("sleeper10", "卧铺旅人", "购买卧铺票 10 次", "铁路", 10, "BedDouble") { $0.sleeper },
        AchievementDef("standing5", "站票英雄", "购买无座票 5 次", "铁路", 5, "PersonStanding") { $0.standing },
        AchievementDef("hk", "维港之约", "抵达或出发香港西九龙", "铁路", 1, "Building2") { $0.hk },
        AchievementDef("dawn", "凌晨四点的车站", "04:00–05:00 出发", "隐藏", 1, "Sunrise", hidden: true) { $0.dawnTrips },

        // ---- 航班 ----
        AchievementDef("fly1", "首次起飞", "收藏第一张登机牌", "航班", 1, "Plane") { $0.flights },
        AchievementDef("fly10", "飞行常客", "乘坐航班 10 次", "航班", 10, "PlaneTakeoff") { $0.flights },
        AchievementDef("fly50", "云上旅人", "乘坐航班 50 次", "航班", 50, "PlaneLanding") { $0.flights },
        AchievementDef("airline5", "航司收集", "体验 5 家不同航空公司", "航班", 5, "Building") { $0.airlines.count },
        AchievementDef("firstclass", "头等舱", "购买头等舱 / 公务舱 1 次", "航班", 1, "Crown") { $0.firstClass },
        AchievementDef("widebody", "宽体体验", "乘坐 A330/350/380、B747/777/787 1 次", "航班", 1, "Armchair") { $0.wideBody },

        // ---- 城市 ----
        AchievementDef("city5", "五城足迹", "打卡 5 个城市", "城市", 5, "MapPin") { $0.cityCount },
        AchievementDef("city10", "十城记", "打卡 10 个城市", "城市", 10, "Map") { $0.cityCount },
        AchievementDef("city20", "走南闯北", "打卡 20 个城市", "城市", 20, "Compass") { $0.cityCount },
        AchievementDef("city30", "三十城", "打卡 30 个城市", "城市", 30, "Globe") { $0.cityCount },
        AchievementDef("border2", "边疆行者", "到达新疆 / 西藏 / 黑龙江 / 海南中的 2 个", "城市", 2, "Flag") { $0.borderCount },
        AchievementDef("border4", "天涯海角", "到达新疆 / 西藏 / 黑龙江 / 海南全部 4 个", "城市", 4, "MountainSnow") { $0.borderCount },
        AchievementDef("roundtrip5", "双城记", "同一线路往返 5 次", "城市", 5, "Repeat") { $0.maxRoundTrip },
        AchievementDef("loop", "环线旅行", "同一天 A→B→A", "隐藏", 1, "RefreshCw", hidden: true) { $0.loopTrips },

        // ---- 场馆 ----
        AchievementDef("movie1", "首映观众", "收藏第一张电影票", "场馆", 1, "Film") { $0.movies },
        AchievementDef("movie10", "影院常客", "观看电影 10 场", "场馆", 10, "Clapperboard") { $0.movies },
        AchievementDef("movie50", "银幕人生", "观看电影 50 场", "场馆", 50, "Popcorn") { $0.movies },
        AchievementDef("scenic5", "山河行者", "打卡 5 个景区", "场馆", 5, "Trees") { $0.scenics },
        AchievementDef("scenic15", "大好河山", "打卡 15 个景区", "场馆", 15, "TreePalm") { $0.scenics },
        AchievementDef("concert1", "现场之王", "收藏第一张演唱会票", "场馆", 1, "Music") { $0.concerts },
        AchievementDef("concert3", "追光者", "观看演唱会 3 场", "场馆", 3, "Mic") { $0.concerts },

        // ---- 城市交通 ----
        AchievementDef("metro10", "地铁通勤", "乘坐地铁 10 次", "交通", 10, "Train") { $0.metro },
        AchievementDef("metro50", "地下城主", "乘坐地铁 50 次", "交通", 50, "Waypoints") { $0.metro },
        AchievementDef("bus10", "公交漫游", "乘坐公交 10 次", "交通", 10, "Bus") { $0.bus },
        AchievementDef("taxi5", "的士速递", "乘坐出租车 5 次", "交通", 5, "CarTaxiFront") { $0.taxi },
        AchievementDef("ferry1", "渡口", "收藏第一张船票", "交通", 1, "Ship") { $0.ferry },
        AchievementDef("coach5", "长途客车", "乘坐客运 5 次", "交通", 5, "BusFront") { $0.coach },

        // ---- 习惯与收集 ----
        AchievementDef("allkinds", "全票种", "十种票根各收集 1 张", "收集", 10, "LayoutGrid") { s in
            s.kinds.filter { !$0.isEmpty }.count
        },
        AchievementDef("streak7", "七日连击", "连续 7 天都有出行记录", "收集", 7, "Flame") { $0.maxStreak },
        AchievementDef("streak30", "月度常客", "连续 30 天都有出行记录", "收集", 30, "CalendarDays") { $0.maxStreak },
        AchievementDef("months", "月月出行", "一年 12 个月都有记录", "收集", 12, "CalendarRange") { $0.monthsCovered },
        AchievementDef("sameday3", "一日三票", "同一天收藏 3 张票根", "收集", 3, "Copy") { $0.maxSameDay },
        AchievementDef("thumb", "完美收藏", "全部记录都带票面缩略图（≥10 条）", "收集", 100, "Image") {
            $0.total < 10 ? 0 : $0.thumbPercent
        },
        AchievementDef("long2000", "最长的路", "单程里程超过 2,000 km", "隐藏", 2000, "Ruler", hidden: true) { $0.maxSingleKm },

        // ---- 新增：收藏累计与票价 ----
        AchievementDef("total200", "两百票根", "累计收藏 200 张票根", "收藏", 200, "Album") { $0.total },
        AchievementDef("total500", "票根博物馆", "累计收藏 500 张票根", "收藏", 500, "Library") { $0.total },
        AchievementDef("price50k", "五万元旅人", "累计票价达到 50,000 元", "收藏", 50000, "Banknote") { $0.price },
        AchievementDef("price100k", "十万元旅程", "累计票价达到 100,000 元", "收藏", 100000, "Coins") { $0.price },
        AchievementDef("maxprice", "一票千金", "单张票价达到 3,000 元", "收藏", 3000, "BadgeDollarSign") { $0.maxSinglePrice },

        // ---- 新增：里程结构 ----
        AchievementDef("km200k", "二十万里", "累计里程达到 200,000 km", "里程", 200000, "Milestone") { $0.km },
        AchievementDef("longtrips10", "千里单骑", "单程 ≥ 1,000 km 的行程 10 次", "里程", 10, "Signpost") { $0.longTrips },
        AchievementDef("shorttrips20", "短途漫游", "单程 ≤ 100 km 的行程 20 次", "里程", 20, "MoveHorizontal") { $0.shortTrips },

        // ---- 新增：车次类型 / 车型 / 铁路局 / 特殊车站 ----
        AchievementDef("c20", "城际快线", "乘坐 C 字头城际列车 20 次", "铁路", 20, "RailSymbol") { $0.cTrains },
        AchievementDef("z5", "直达特快", "乘坐 Z 字头直达列车 5 次", "铁路", 5, "Gauge") { $0.zTrains },
        AchievementDef("t5", "特快列车", "乘坐 T 字头特快列车 5 次", "铁路", 5, "Timer") { $0.tTrains },
        AchievementDef("s5", "市域小火车", "乘坐 S 字头市域列车 5 次", "铁路", 5, "CableCar") { $0.sTrains },
        AchievementDef("train200", "铁路传奇", "乘坐火车 200 次", "铁路", 200, "TrainFrontTunnel") { $0.trains },
        AchievementDef("model5", "车型收藏", "体验 5 种不同车型", "铁路", 5, "Boxes") { $0.models.count },
        AchievementDef("bureau3", "铁路局巡礼", "乘坐过 3 个铁路局的车次", "铁路", 3, "Landmark") { $0.bureaus.count },
        AchievementDef("plateau", "高原天路", "抵达拉萨或日喀则", "铁路", 1, "Snowflake") { $0.plateau },
        AchievementDef("mohe", "一路向北", "抵达中国最北的漠河", "铁路", 1, "Navigation") { $0.mohe },
        AchievementDef("fuyuan", "东方第一站", "抵达中国最东的抚远", "铁路", 1, "SunDim") { $0.fuyuan },

        // ---- 新增：航班 ----
        AchievementDef("fly100", "云端常客", "乘坐航班 100 次", "航班", 100, "Rocket") { $0.flights },
        AchievementDef("airline3", "三家航司", "体验 3 家不同航空公司", "航班", 3, "Briefcase") { $0.airlines.count },
        AchievementDef("airline8", "航司图鉴", "体验 8 家不同航空公司", "航班", 8, "BriefcaseBusiness") { $0.airlines.count },
        AchievementDef("specialairport", "高原机场", "起降拉萨 / 稻城 / 林芝 / 阿里任一机场", "航班", 1, "CloudSun") { $0.specialAirports },
        AchievementDef("nightflight", "红眼航班", "22:00 后起飞的航班 5 次", "航班", 5, "Moon") { $0.nightFlights },
        AchievementDef("firstclass3", "公务舱常客", "购买头等舱 / 公务舱 3 次", "航班", 3, "Gem") { $0.firstClass },

        // ---- 新增：城市与往返 ----
        AchievementDef("city40", "四十城", "打卡 40 个城市", "城市", 40, "LandPlot") { $0.cityCount },
        AchievementDef("city50", "五十城", "打卡 50 个城市", "城市", 50, "Globe2") { $0.cityCount },
        AchievementDef("roundtrip10", "常来常往", "同一线路往返 10 次", "城市", 10, "ArrowLeftRight") { $0.maxRoundTrip },
        AchievementDef("roundtrip20", "双城生活", "同一线路往返 20 次", "城市", 20, "ArrowRightLeft") { $0.maxRoundTrip },

        // ---- 新增：场馆与单品类收藏 ----
        AchievementDef("movie100", "百年银幕", "观看电影 100 场", "场馆", 100, "Projector") { $0.movies },
        AchievementDef("scenic30", "山河图鉴", "打卡 30 个景区", "场馆", 30, "TreePine") { $0.scenics },
        AchievementDef("concert10", "巡演追随", "观看演唱会 10 场", "场馆", 10, "Guitar") { $0.concerts },
        AchievementDef("venue5", "场馆巡礼", "打卡 5 个不同场馆", "场馆", 5, "Theater") { $0.venues.count },
        AchievementDef("cinema5", "影院地图", "打卡 5 家不同影院", "场馆", 5, "Video") { $0.cinemas.count },

        // ---- 新增：交通 ----
        AchievementDef("metro100", "地下长龙", "乘坐地铁 100 次", "交通", 100, "Tunnel") { $0.metro },
        AchievementDef("bus50", "公交达人", "乘坐公交 50 次", "交通", 50, "Van") { $0.bus },
        AchievementDef("ferry5", "渡江人", "收藏 5 张船票", "交通", 5, "Anchor") { $0.ferry },
        AchievementDef("coach10", "客运十次", "乘坐客运 10 次", "交通", 10, "Truck") { $0.coach },

        // ---- 新增：季节 / 节假日 / 年份 ----
        AchievementDef("spring10", "春日行客", "3–5 月出行 10 次", "收集", 10, "Flower2") { $0.springTrips },
        AchievementDef("summer10", "盛夏远行", "6–8 月出行 10 次", "收集", 10, "Sun") { $0.summerTrips },
        AchievementDef("autumn10", "秋日私语", "9–11 月出行 10 次", "收集", 10, "TreeDeciduous") { $0.autumnTrips },
        AchievementDef("winter10", "冬日旅人", "12–2 月出行 10 次", "收集", 10, "Snowman") { $0.winterTrips },
        AchievementDef("holiday5", "假期出行", "元旦 / 劳动节 / 国庆出行 5 次", "收集", 5, "PartyPopper") { $0.holidayTrips },
        AchievementDef("weekend20", "周末出发", "周六日出行 20 次", "收集", 20, "CalendarHeart") { $0.weekendTrips },
        AchievementDef("weekday20", "工作日出行", "周一至周五出行 20 次", "收集", 20, "CalendarCheck") { $0.weekdayTrips },
        AchievementDef("year20", "当年足迹", "当年出行 20 次", "收集", 20, "CalendarClock") { $0.yearTrips },
        AchievementDef("early10", "凌晨出发", "00:00–05:00 出发 10 次", "收集", 10, "AlarmClock") { $0.earlyTrips },
    ]

    static func evaluate(_ records: [TicketRecord]) -> [AchievementState] {
        let s = stats(records)
        return all.map { def in
            let p = min(max(def.progress(s), 0), def.target)
            return AchievementState(def: def, progress: p, unlocked: p >= def.target)
        }
    }
}

/// 安卓 Lucide 图标名 → 同义 SF Symbols。
enum AchievementIcon {
    private static let map: [String: String] = [
        "Ticket": "ticket", "Layers": "square.stack.3d.up", "Package": "shippingbox", "Archive": "archivebox",
        "Wallet": "wallet.pass", "Footprints": "shoeprints.fill", "Route": "point.topleft.down.curvedto.point.bottomright.up",
        "Mountain": "mountain.2", "Earth": "globe.asia.australia", "TrainFront": "train.side.front.car",
        "TrainTrack": "tram.tunnel.fill", "TramFront": "tram.fill", "Zap": "bolt", "Wind": "wind",
        "Leaf": "leaf", "MoonStar": "moon.stars", "BedDouble": "bed.double", "PersonStanding": "figure.stand",
        "Building2": "building.2", "Sunrise": "sunrise", "Plane": "airplane", "PlaneTakeoff": "airplane.departure",
        "PlaneLanding": "airplane.arrival", "Building": "building", "Crown": "crown", "Armchair": "sofa",
        "MapPin": "mappin.and.ellipse", "Map": "map", "Compass": "safari", "Globe": "globe",
        "Flag": "flag", "MountainSnow": "mountain.2", "Repeat": "repeat", "RefreshCw": "arrow.triangle.2.circlepath",
        "Film": "film", "Clapperboard": "movieclapper", "Popcorn": "popcorn", "Trees": "tree",
        "TreePalm": "tree", "Music": "music.note", "Mic": "mic", "Train": "tram",
        "Waypoints": "point.3.connected.trianglepath.dotted", "Bus": "bus", "CarTaxiFront": "car",
        "Ship": "ferry", "BusFront": "bus.doubledecker", "LayoutGrid": "square.grid.2x2", "Flame": "flame",
        "CalendarDays": "calendar", "CalendarRange": "calendar", "Copy": "doc.on.doc", "Image": "photo",
        "Ruler": "ruler", "RailSymbol": "tram", "Gauge": "gauge", "Timer": "timer", "CableCar": "cablecar",
        "TrainFrontTunnel": "tram.tunnel.fill", "Boxes": "shippingbox", "Landmark": "building.columns",
        "Snowflake": "snowflake", "Navigation": "location.north.line", "SunDim": "sun.min", "Rocket": "rocket",
        "Briefcase": "briefcase", "BriefcaseBusiness": "briefcase", "CloudSun": "cloud.sun", "Moon": "moon",
        "Gem": "gem", "LandPlot": "map", "Globe2": "globe", "ArrowLeftRight": "arrow.left.arrow.right",
        "ArrowRightLeft": "arrow.left.arrow.right", "Projector": "projector", "TreePine": "tree",
        "Guitar": "guitars", "Theater": "theatermasks", "Video": "video", "Tunnel": "tram.tunnel.fill",
        "Van": "van.passenger", "Anchor": "anchor", "Truck": "truck.box", "Album": "book",
        "Library": "books.vertical", "Banknote": "banknote", "Coins": "circle.circle", "BadgeDollarSign": "dollarsign.circle",
        "Milestone": "signpost.right", "Signpost": "signpost.right", "MoveHorizontal": "arrow.left.and.right",
        "Flower2": "camera.macro", "Sun": "sun.max", "TreeDeciduous": "tree", "Snowman": "snowman",
        "PartyPopper": "party.popper", "CalendarHeart": "calendar", "CalendarCheck": "calendar.badge.checkmark",
        "CalendarClock": "calendar.badge.clock", "AlarmClock": "alarm",
    ]

    static func symbol(_ name: String) -> String {
        map[name] ?? "ticket"
    }
}
