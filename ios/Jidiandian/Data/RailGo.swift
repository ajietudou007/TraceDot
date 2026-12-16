import Foundation

/// RailGo 开放数据客户端（与安卓 `RailGo.kt` / 5.5 网页工坊逐一对应，不改字段）。
/// 车次：rg-api/v2/getTrainMain、getTrainDelayAll、data/train/query
/// 车站：data/station/preselect、data/station/query、rg-api/v2/getStationBigScreen
/// 动车组：emu/car/query、emu/car/info；图鉴：train.idcmoss.cn/api/model_search.php、model_photos.php
enum RailGo {

    static let rgBase = "https://rg-api.zenglingkun.cn"
    static let dataBase = "https://data.railgo.zenglingkun.cn"
    static let emuBase = "https://emu.railgo.zenglingkun.cn"
    static let atlasBase = "https://train.idcmoss.cn/api"

    struct RailError: LocalizedError {
        let message: String
        let title: String

        init(_ message: String, _ title: String = "查询失败") {
            self.message = message
            self.title = title
        }

        var errorDescription: String? { message }
    }

    struct Stop {
        let station: String
        let telecode: String
        let arrive: String
        let depart: String
        let stopMin: Int
        let km: Double?
        let runMin: Int?
        let delay: String
        let day: String?
    }

    struct Train {
        let no: String
        let numberFull: String
        let from: String
        let to: String
        let kind: String
        let car: String
        let runner: String
        let depot: String
        let spendMin: Int
        let rundays: String
        let stops: [Stop]
    }

    struct BigRow: Identifiable {
        let no: String
        let seg: String
        let status: String
        let time: String
        let port: String
        var id: String { no + time + seg }
    }

    struct Station {
        let name: String
        let telecode: String
        let pinyin: String
        let triple: String
        let belong: String
        let bureau: String
        let city: String
        let province: String
        let level: String
        let sameCity: [String]
        let trains: [String]
        let big: [BigRow]
        let bigNote: String
    }

    struct EmuCar: Identifiable {
        let id: String
        let model: String
        let bureau: String
        let depot: String
    }

    struct EmuInfo {
        let id: String
        let model: String
        let subModel: String
        let bureau: String
        let depot: String
        let mf: String
        let month: String
        let first: String
        let biz: String
        let toilet: String
        let socket: String
        let publicGroup: String
        let note: String
    }

    struct AtlasPhoto: Hashable {
        let title: String
        let thumb: String
        let image: String
        let station: String
        let bureau: String
        let author: String
        let date: String

        var full: String { image.isEmpty ? thumb : image }
        var small: String { thumb.isEmpty ? image : thumb }
        var caption: String {
            [title, station, bureau, author, date].filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    struct AtlasModel: Identifiable, Equatable {
        let code: String
        let name: String
        let mf: String
        let photos: Int
        let color: String
        let cover: String
        let desc: String
        let refs: [AtlasPhoto]

        var id: String { code }

        static func == (lhs: AtlasModel, rhs: AtlasModel) -> Bool {
            lhs.code == rhs.code && lhs.name == rhs.name && lhs.photos == rhs.photos
        }
    }

    // MARK: - JSON 取值（对齐 org.json opt* 语义）

    private static func obj(_ o: [String: Any], _ key: String) -> [String: Any]? {
        o[key] as? [String: Any]
    }

    private static func arr(_ o: [String: Any], _ key: String) -> [Any]? {
        o[key] as? [Any]
    }

    private static func str(_ o: [String: Any], _ key: String, _ def: String = "") -> String {
        guard let v = o[key], !(v is NSNull) else { return def }
        let s = "\(v)".trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || s == "null" || s == "undefined" || s == "-" { return def }
        return s
    }

    private static func rawStr(_ o: [String: Any], _ key: String, _ def: String = "") -> String {
        guard let v = o[key], !(v is NSNull) else { return def }
        let s = "\(v)"
        return s == "null" || s == "undefined" ? def : s
    }

    private static func intOf(_ o: [String: Any], _ key: String) -> Int {
        if let n = o[key] as? NSNumber {
            let v = n.intValue
            if v >= 0 { return v }
        }
        if let s = o[key] as? String, let v = Int(s) { return v }
        return 0
    }

    private static func doubleOf(_ o: [String: Any], _ key: String) -> Double? {
        guard let v = o[key], !(v is NSNull) else { return nil }
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) }
        return nil
    }

    private static func boolOf(_ o: [String: Any], _ key: String) -> Bool {
        if let b = o[key] as? Bool { return b }
        if let n = o[key] as? NSNumber { return n.boolValue }
        if let s = o[key] as? String { return s.lowercased() == "true" || s == "1" }
        return false
    }

    // MARK: - HTTP

    private static func encodeQuery(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s
    }

    private static func getRaw(_ base: String, _ path: String, _ params: [(String, String)]) async throws -> String {
        let qs = params.map { "\(encodeQuery($0.0))=\(encodeQuery($0.1))" }.joined(separator: "&")
        guard let url = URL(string: base + path + "?" + qs) else {
            throw RailError("请求没有到达数据服务。若开启了代理软件，请确认 RailGo 接口可直连；也可稍后重试。", "网络连接失败")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Jidiandian/6.0 (iOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = String(data: data, encoding: .utf8) ?? ""
            if !(200...299).contains(status) {
                throw RailHttpStatus(code: status, body: body)
            }
            return body
        } catch let e as RailHttpStatus {
            throw mapStatus(e)
        } catch {
            throw mapStatus(RailHttpStatus(code: -1, body: ""))
        }
    }

    private struct RailHttpStatus: Error {
        let code: Int
        let body: String
    }

    private static func mapStatus(_ e: RailHttpStatus) -> RailError {
        if e.code <= 0 {
            return RailError("请求没有到达数据服务。若开启了代理软件，请确认 RailGo 接口可直连；也可稍后重试。", "网络连接失败")
        }
        return RailError("服务返回 HTTP \(e.code)，请稍后重试。", "查询失败")
    }

    private static func getObject(_ base: String, _ path: String, _ params: [(String, String)]) async throws -> [String: Any] {
        let text = try await getRaw(base, path, params)
        guard let data = text.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw RailError("服务返回了无法解析的数据，请稍后重试。", "查询失败")
        }
        return obj
    }

    private static func getArray(_ base: String, _ path: String, _ params: [(String, String)]) async throws -> [Any] {
        let text = try await getRaw(base, path, params)
        guard let data = text.data(using: .utf8),
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else {
            throw RailError("服务返回了无法解析的数据，请稍后重试。", "查询失败")
        }
        return arr
    }

    // MARK: - 车次

    private static func minutes(_ hm: String) -> Int {
        let parts = hm.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        if parts.count != 2 { return 0 }
        return (Int(parts[0]) ?? 0) * 60 + (Int(parts[1]) ?? 0)
    }

    private static func fmtDay(_ s: String) -> String {
        if s.count == 8 {
            let c = Array(s)
            return String(c[0..<4]) + "-" + String(c[4..<6]) + "-" + String(c[6..<8])
        }
        return s
    }

    private static func rundays(_ array: [Any]?) -> String {
        guard let array, !array.isEmpty else { return "—" }
        let list = array.map { fmtDay("\($0)") }
        if list.count > 4 {
            return "\(list.first ?? "") ~ \(list.last ?? "")（共 \(list.count) 天）"
        }
        return list.joined(separator: "、")
    }

    private static func delayText(_ d: [String: Any]?) -> String {
        guard let d else { return "—" }
        let code = str(d, "delayStatusCode")
        let mins = intOf(d, "delayTime")
        if code == "ON_TIME_PREDICTION" || code == "ON_TIME" { return "正点" }
        let upper = code.uppercased()
        if upper.contains("LATE") || upper.contains("DELAY") || mins > 0 {
            return mins > 0 ? "晚点 \(mins) 分" : "晚点 —"
        }
        if upper.contains("EARLY") { return "早到" }
        let status = str(d, "delayStatus")
        return status.isEmpty ? "—" : status
    }

    static func train(_ code: String, date: String) async throws -> Train {
        let dp = date.replacingOccurrences(of: "-", with: "")
        let main: [String: Any]
        do {
            main = try await getObject(rgBase, "/api/v2/getTrainMain", [("trainNum", code), ("date", dp)])
        } catch let e as RailHttpStatus {
            if e.code == 400 {
                throw RailError("\(code) 车次不存在或当日不开行。请核对车次号，如 G1 / D2281 / K404。", "时刻表查询失败")
            }
            throw mapStatus(e)
        } catch let e as RailError {
            if e.title == "查询失败" && e.message.contains("HTTP 400") {
                throw RailError("\(code) 车次不存在或当日不开行。请核对车次号，如 G1 / D2281 / K404。", "时刻表查询失败")
            }
            throw e
        }
        guard let m = obj(main, "data"), let tt = arr(m, "timetable"), !tt.isEmpty else {
            throw RailError("\(code) 在 \(date) 无开行信息（可能当日停运）。换一个日期再试。", "未找到车次")
        }

        var distMap: [String: Double] = [:]
        if let v1 = try? await getObject(dataBase, "/api/train/query", [("train", code), ("date", dp)]),
           let list = arr(v1, "timetable") {
            for item in list {
                guard let x = item as? [String: Any] else { continue }
                let key = str(x, "station") + "|" + str(x, "stationTelecode")
                if let dist = doubleOf(x, "distance") { distMap[key] = dist }
            }
        }
        var delayMap: [String: [String: Any]] = [:]
        if let d = try? await getObject(rgBase, "/api/v2/getTrainDelayAll", [("trainNum", code)]),
           let list = arr(d, "data") {
            for item in list {
                guard let x = item as? [String: Any] else { continue }
                delayMap[str(x, "stationTelecode")] = x
            }
        }

        var dayOffset = 0
        var lastArrive = ""
        var stops: [Stop] = []
        for (i, item) in tt.enumerated() {
            guard let t = item as? [String: Any] else { continue }
            let arrTime = rawStr(t, "arrive", "----")
            let depTime = rawStr(t, "depart", "----")
            if arrTime != "----" && lastArrive != "----" && !lastArrive.isEmpty
                && minutes(arrTime) < minutes(lastArrive) && i > 0 {
                dayOffset += 1
            }
            if depTime != "----" { lastArrive = depTime }
            let tele = str(t, "stationTelecode")
            let km: Double?
            if let direct = doubleOf(t, "distance") {
                km = direct
            } else {
                km = distMap[str(t, "station") + "|" + tele]
            }
            let runRaw = intOf(t, "runTime")
            let day: String?
            switch dayOffset {
            case 0: day = nil
            case 1: day = "次日"
            case 2: day = "第三日"
            default: day = "第\(dayOffset + 1)日"
            }
            stops.append(Stop(
                station: str(t, "station"),
                telecode: tele,
                arrive: arrTime,
                depart: depTime,
                stopMin: intOf(t, "stopTime"),
                km: km,
                runMin: runRaw > 0 ? runRaw : nil,
                delay: delayText(delayMap[tele]),
                day: day
            ))
            // 同一站跨零点（到 23:50、发 00:10）：本站仍算到达日，后续站点进次日
            if arrTime != "----" && depTime != "----" && minutes(depTime) < minutes(arrTime) {
                dayOffset += 1
            }
        }

        let numberFull: String = {
            if let a = arr(m, "numberFull"), !a.isEmpty {
                return a.map { "\($0)" }.joined(separator: " / ")
            }
            let fallback = str(m, "trainCode", code)
            return fallback.isEmpty ? code : fallback
        }()
        let kindRaw = str(m, "numberKind")
        let car = str(m, "car")
        let runner = str(m, "runner")
        let owner = str(m, "carOwner")
        return Train(
            no: code,
            numberFull: numberFull,
            from: stops.first?.station ?? "—",
            to: stops.last?.station ?? "—",
            kind: kindRaw.isEmpty ? "动车组" : "\(kindRaw) 字头",
            car: car.isEmpty ? "—" : car,
            runner: runner.isEmpty ? "—" : runner,
            depot: owner.isEmpty ? "—" : owner,
            spendMin: intOf(m, "spend"),
            rundays: rundays(arr(m, "rundays")),
            stops: stops
        )
    }

    // MARK: - 车站

    private static func normTrain(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let v = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if v.isEmpty { return nil }
        guard let m = Rx("([GDCZTKLSY]\\d{1,5})").first(v) else { return nil }
        return m.g[0]
    }

    private static func asArray(_ v: Any?) -> [Any] {
        if let arr = v as? [Any] { return arr }
        if let obj = v as? [String: Any], let data = obj["data"] as? [Any] { return data }
        return []
    }

    static func station(_ raw: String) async throws -> Station {
        var tries = [raw]
        if raw.hasSuffix("站") && raw.count > 2 {
            tries.append(String(raw.dropLast()))
        }
        var hit: [String: Any]?
        for keyword in tries {
            let list = try await getArray(dataBase, "/api/station/preselect", [("keyword", keyword)])
            if let first = list.first as? [String: Any] {
                hit = first
                break
            }
        }
        guard let h = hit else {
            throw RailError("\(raw) 不在车站列表中，请检查名称。", "未找到车站")
        }
        let tele = rawStr(h, "telecode")
        let res: [String: Any]
        do {
            res = try await getObject(dataBase, "/api/station/query", [("telecode", tele)])
        } catch {
            throw RailError("车站详情暂时取不到，请稍后重试。", "车站详情失败")
        }
        let st = obj(res, "data") ?? [:]
        var trains: [String] = []
        if let rawTrains = arr(res, "trains") {
            for x in rawTrains {
                let label: String
                if let s = x as? String {
                    label = s
                } else if let n = x as? NSNumber {
                    label = n.stringValue
                } else if let o = x as? [String: Any] {
                    if let a = arr(o, "numberFull") {
                        label = a.map { "\($0)" }.joined(separator: "/")
                    } else {
                        label = rawStr(o, "number")
                    }
                } else {
                    label = ""
                }
                if let norm = normTrain(label) { trains.append(norm) }
            }
        }
        if trains.isEmpty, let list = arr(st, "trainList") {
            for item in list {
                if let norm = normTrain("\(item)") { trains.append(norm) }
            }
        }
        var same: [String] = []
        let stName = str(st, "name")
        let fallbackName = str(h, "name")
        let selfName = stName.isEmpty ? fallbackName : stName
        if let sameArr = arr(st, "sameCityStationList") ?? arr(h, "sameCityStationList") {
            for item in sameArr {
                guard let o = item as? [String: Any] else { continue }
                let n = str(o, "stationName")
                if !n.isEmpty && n != selfName { same.append(n) }
            }
        }

        var big: [BigRow] = []
        var bigNote = ""
        do {
            let bs = try await getObject(rgBase, "/api/v2/getStationBigScreen", [("stationTelecode", tele)])
            if !boolOf(bs, "success") {
                bigNote = "大屏数据暂不可用"
            } else if let list = arr(bs, "data"), !list.isEmpty {
                for item in list.prefix(40) {
                    guard let r = item as? [String: Any] else { continue }
                    let ports: String
                    if let p = arr(r, "bigScreenPort") {
                        ports = p.map { "\($0)" }.joined(separator: "、")
                    } else {
                        ports = ""
                    }
                    let status = str(r, "bigScreenStatus")
                    big.append(BigRow(
                        no: rawStr(r, "trainNum"),
                        seg: "\(rawStr(r, "trainStartStation")) → \(rawStr(r, "trainEndStation"))",
                        status: status.isEmpty ? "—" : status,
                        time: rawStr(r, "time"),
                        port: ports
                    ))
                }
            } else {
                bigNote = "当前无列车候车信息"
            }
        } catch {
            bigNote = "大屏数据暂不可用"
        }

        func pick(_ key: String, _ fallback: [String: Any]) -> String {
            let a = str(st, key)
            if !a.isEmpty { return a }
            let b = str(fallback, key)
            return b.isEmpty ? "—" : b
        }
        let pinyin = str(st, "pinyin")
        let triple = str(st, "pinyinTriple")
        let level = str(st, "level")
        return Station(
            name: selfName,
            telecode: str(st, "telecode").isEmpty ? tele : str(st, "telecode"),
            pinyin: pinyin.isEmpty ? "—" : pinyin,
            triple: triple.isEmpty ? "—" : triple,
            belong: pick("belong", h),
            bureau: pick("bureau", h),
            city: pick("city", h),
            province: pick("province", h),
            level: level.isEmpty ? "—" : level,
            sameCity: same,
            trains: trains.reduce(into: [String]()) { acc, v in if !acc.contains(v) { acc.append(v) } },
            big: big,
            bigNote: bigNote
        )
    }

    // MARK: - 动车组

    static func emu(_ keyword: String) async throws -> [EmuCar] {
        let type = keyword.allSatisfy { $0.isNumber } ? "Number" : "Model"
        let res: [String: Any]
        do {
            res = try await getObject(emuBase, "/api/car/query", [("keyword", keyword), ("keywordType", type)])
        } catch let e as RailError {
            if let code = httpCodeOf(e) {
                let hint = code >= 500 ? " 可稍后重试，或先到「列车图鉴」查看车型资料。" : ""
                throw RailError("查询失败：服务返回 HTTP \(code)\(hint)", "查询失败")
            }
            throw RailError("查询失败：\(e.message)", "查询失败")
        }
        guard let list = arr(res, "data"), !list.isEmpty else {
            throw RailError("\(keyword) 没有匹配的车型或车组号。车型可试 CR400AF / CR400BF / CR200J。", "未找到车组")
        }
        return list.prefix(200).compactMap { item in
            guard let c = item as? [String: Any] else { return nil }
            return EmuCar(
                id: rawStr(c, "id"),
                model: rawStr(c, "model"),
                bureau: rawStr(c, "bureau"),
                depot: rawStr(c, "depot")
            )
        }
    }

    private static func httpCodeOf(_ e: RailError) -> Int? {
        guard let m = Rx("HTTP (\\d+)").first(e.message) else { return nil }
        return Int(m.g[1])
    }

    static func emuInfo(_ id: String) async throws -> EmuInfo {
        let res: [String: Any]
        do {
            res = try await getObject(emuBase, "/api/car/info", [("id", id)])
        } catch let e as RailError {
            throw RailError(e.message, "档案加载失败")
        }
        guard let d = obj(res, "data") else {
            throw RailError("未检索到该车组的详细档案", "档案加载失败")
        }
        let rm = obj(d, "remark") ?? [:]
        let sub = rawStr(d, "sub_model")
        let depot = str(d, "train_depot").isEmpty ? str(d, "depot") : str(d, "train_depot")
        let mf = str(d, "trainset_manufacturer").isEmpty ? str(rm, "trailer_manufacturer") : str(d, "trainset_manufacturer")
        let note = str(rm, "model")
        return EmuInfo(
            id: rawStr(d, "id").isEmpty ? id : rawStr(d, "id"),
            model: rawStr(d, "model"),
            subModel: sub.isEmpty ? "" : sub,
            bureau: str(d, "bureau").isEmpty ? "—" : str(d, "bureau"),
            depot: depot.isEmpty ? "—" : depot,
            mf: mf.isEmpty ? "—" : mf,
            month: str(d, "manufacture_month").isEmpty ? "—" : str(d, "manufacture_month"),
            first: boolOf(d, "first_class_power_legrest") ? "有" : "—",
            biz: str(d, "business_seat_type").isEmpty ? "—" : str(d, "business_seat_type"),
            toilet: str(d, "toilet_status").isEmpty ? "—" : str(d, "toilet_status"),
            socket: str(d, "socket_location").isEmpty ? "—" : str(d, "socket_location"),
            publicGroup: boolOf(d, "is_public") ? "是" : "否",
            note: note.isEmpty ? "" : note
        )
    }

    // MARK: - 图鉴

    private static func photoOf(_ o: [String: Any]?) -> AtlasPhoto? {
        guard let o else { return nil }
        let thumb = str(o, "thumbnail_url")
        let image = str(o, "image_url")
        if thumb.isEmpty && image.isEmpty { return nil }
        let author = obj(o, "author").map { str($0, "nickname") } ?? ""
        return AtlasPhoto(
            title: str(o, "title"),
            thumb: thumb,
            image: image,
            station: str(o, "station_name"),
            bureau: str(o, "railway_bureau"),
            author: author,
            date: str(o, "shoot_date")
        )
    }

    static func atlas(_ keyword: String) async throws -> [AtlasModel] {
        let res: [String: Any]
        do {
            res = try await getObject(atlasBase, "/model_search.php",
                                      [("q", keyword), ("page", "1"), ("per_page", "60")])
        } catch let e as RailError {
            throw RailError(e.message.isEmpty ? "图鉴服务暂时不可用" : e.message, "图鉴检索失败")
        }
        if !boolOf(res, "success") {
            throw RailError("「\(keyword)」没有匹配的车型资料。", "未找到车型")
        }
        guard let list = arr(res, "models"), !list.isEmpty else {
            throw RailError("「\(keyword)」没有匹配的车型资料。", "未找到车型")
        }
        return list.compactMap { item in
            guard let m = item as? [String: Any] else { return nil }
            let refs: [AtlasPhoto]
            if let a = arr(m, "reference_photos") {
                refs = a.compactMap { photoOf($0 as? [String: Any]) }
            } else {
                refs = []
            }
            let code = str(m, "model_code")
            let name = str(m, "model_name")
            let mf = str(m, "manufacturer", "—")
            let color = str(m, "model_color", "#2E7FF2")
            let total = m["total_photos"] as? NSNumber
            return AtlasModel(
                code: code,
                name: name.isEmpty ? code : name,
                mf: mf,
                photos: total?.intValue ?? refs.count,
                color: color,
                cover: refs.first?.small ?? "",
                desc: str(m, "description"),
                refs: refs
            )
        }
    }

    static func atlasPhotos(model: String, page: Int = 1, perPage: Int = 24) async throws -> (Int, [AtlasPhoto]) {
        let res: [String: Any]
        do {
            res = try await getObject(atlasBase, "/model_photos.php",
                                      [("model", model), ("page", "\(page)"), ("per_page", "\(perPage)")])
        } catch let e as RailError {
            throw RailError(e.message.isEmpty ? "图集服务暂时不可用" : e.message, "图集加载失败")
        }
        if !boolOf(res, "success") {
            throw RailError("该车型暂无可用的实拍图集", "暂无图集")
        }
        let list = (arr(res, "photos") ?? []).compactMap { photoOf($0 as? [String: Any]) }
        let total = (res["total"] as? NSNumber)?.intValue ?? list.count
        return (total, list)
    }
}

extension RailGo.Station {
    var trainCount: Int { trains.count }
}
