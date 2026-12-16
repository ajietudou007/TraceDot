import Foundation

/// V5.5 `studio/ticket-parse.js` 的原生移植（iOS 版）：
/// 行程信息提示 PDF / 短信 / 粘贴文本三套离线解析，规则与安卓 `TicketTextParse.kt` 逐条对齐。
enum TicketTextParse {

    struct ParsedTicket {
        var trainNo: String?
        var startStation: String?
        var endStation: String?
        var date: String?
        var time: String?
        var carriageNo: String?
        var seatNo: String?
        var seatPosition: String?
        var seatClass: String?
        var checkinRoom: String?
        var name: String?
        var identity: String?
        var ticketNo: String?
        var ticketMachineId: String?
        var qrcodeContent: String?
        var price: String?
        var source: String?
        var infoLine1: Int = 2
        var flagStudent: Bool = false
        var flagDiscount: Bool = false
        var flagOnline: Bool = false
        var flagChild: Bool = false

        var hasAnything: Bool {
            let list = [trainNo, startStation, endStation, date, time, carriageNo, seatNo,
                        seatClass, name, identity, ticketNo, price]
            return list.contains { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).count > 0 }
        }
    }

    struct Item {
        let str: String
        let x: Float
        let y: Float
    }

    private static let badStation = Rx("[车票元座号铺]$|儿童|成人|学生|退票|改签")
    private static let seatClassRe = Rx("(特等座|一等座|二等座|商务座|软座|硬座|软卧|硬卧|动卧|动座|无座)")

    static func pad2(_ value: String) -> String {
        value.count < 2 ? "0" + value : value
    }

    // MARK: - 行程信息 / 短信文本解析

    static func parseTicketText(_ text: String, gridLines: [String]? = nil, gridYs: [Float]? = nil) -> ParsedTicket {
        let t = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        var out = ParsedTicket()

        if let m = Rx("(^|\\D)([GCDTKZ]\\d{1,5})(?!\\d)").first(t) {
            out.trainNo = m.g[2]
        }

        // 站名：行级识别。12306 票面「站」标签行单独成行，站名在它上方紧邻的一行。
        var tagIdx = -1
        if let gridLines, gridYs != nil {
            tagIdx = gridLines.firstIndex { Rx("^\\s*(站\\s*)+$").wholeMatch($0) } ?? -1
        }
        if tagIdx > 0, let gridLines {
            let names = gridLines[tagIdx - 1].trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .split(separator: " ").map(String.init)
                .filter { Rx("^[\\u4e00-\\u9fa5]{2,6}$").wholeMatch($0) }
            if names.count >= 2 {
                out.startStation = names[0]
                out.endStation = names[1]
            }
        }

        // 兜底 1：拼音行（票面区含 2 段以上纯字母的行）
        if (out.startStation ?? "").isEmpty || (out.endStation ?? "").isEmpty {
            let noticeIdx = (text as NSString).range(of: "温馨提示").location
            if let trainMatch = Rx("(G|C|D|T|K|Z)\\d{1,5}").first(text), noticeIdx != NSNotFound {
                var best: [String]?
                var bestDist = Int.max
                let nsText = text as NSString
                let seg = nsText.substring(to: min(noticeIdx, nsText.length))
                var off = 0
                for ln in seg.components(separatedBy: "\n") {
                    let pinyins = ln.trimmingCharacters(in: .whitespaces)
                        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                        .split(separator: " ").map(String.init)
                        .filter { Rx("^[A-Za-z]{2,}$").wholeMatch($0) }
                    if pinyins.count >= 2 {
                        let dist = abs(off - trainMatch.range.location)
                        if dist < bestDist {
                            bestDist = dist
                            best = pinyins
                        }
                    }
                    off += (ln as NSString).length + 1
                }
                if let best {
                    if (out.startStation ?? "").isEmpty { out.startStation = best[0] }
                    if (out.endStation ?? "").isEmpty { out.endStation = best[1] }
                }
            }
        }

        // 兜底 1.5：文本被拼成一段时（PDF 文本层无空格）按「A站 至 B站」直接切分
        if (out.startStation ?? "").isEmpty || (out.endStation ?? "").isEmpty {
            if let m = Rx("([\\u4e00-\\u9fa5]{2,6})\\s*站\\s*(?:至|到|—|-|→|~)\\s*([\\u4e00-\\u9fa5]{2,6})\\s*站").first(t) {
                if (out.startStation ?? "").isEmpty { out.startStation = m.g[1] }
                if (out.endStation ?? "").isEmpty { out.endStation = m.g[2] }
            }
        }

        // 兜底 2：按「站」标签取 站X / X站 顺序
        if (out.startStation ?? "").isEmpty || (out.endStation ?? "").isEmpty {
            let stationRe = Rx("([\\u4e00-\\u9fa5]{2,5})\\s*站(?![\\u4e00-\\u9fa5])|站\\s*([\\u4e00-\\u9fa5]{2,5})(?![\\u4e00-\\u9fa5])")
            var raw: [(String, Int)] = []
            let ns = t as NSString
            for m in stationRe.allMatches(t) {
                var name = m.g[1].isEmpty ? m.g[2] : m.g[1]
                if name.isEmpty { continue }
                // 短信连排（「G1234次北京南站」「08:35开上海虹桥站」）会把连接字吃进站名，按语义剥掉
                if name.count > 2, let first = name.first, "次开至经往".contains(first) {
                    name = String(name.dropFirst())
                }
                let before = ns.substring(to: min(m.range.location, ns.length))
                let ckIn = indexOfFirstAny(before, ["检票口", "检票:"])
                let noticeIn = (before as NSString).range(of: "温馨提示").location
                let noticePos = noticeIn == NSNotFound ? -1 : noticeIn
                if ckIn >= 0 && ckIn > noticePos { continue }
                if noticePos >= 0 && noticePos > (ckIn >= 0 ? ckIn : -1) { continue }
                raw.append((name, m.range.location))
            }
            var stations: [String] = []
            for pair in raw.sorted(by: { $0.1 < $1.1 }) {
                if !stations.contains(pair.0) { stations.append(pair.0) }
            }
            if stations.count >= 2 {
                if (out.startStation ?? "").isEmpty { out.startStation = stations[0] }
                if (out.endStation ?? "").isEmpty { out.endStation = stations[1] }
            } else if stations.count == 1 {
                let only = stations[0]
                if let ttm = Rx("(G|C|D|T|K|Z)\\d{1,5}").first(t) {
                    let after = raw.filter { $0.1 > ttm.range.location }
                    if let first = after.first, (out.endStation ?? "").isEmpty {
                        out.endStation = first.0
                    }
                } else if (out.startStation ?? "").isEmpty {
                    out.startStation = only
                }
            }
        }

        // 日期
        if let m = Rx("(\\d{4})\\s*年\\s*(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*日").first(t) {
            out.date = "\(m.g[1])-\(pad2(m.g[2]))-\(pad2(m.g[3]))"
        }
        if out.date == nil {
            if let m = Rx("(\\d{4})\\s*年\\s*(?:\\d{1,2}\\s*)?月\\s*(\\d{1,2})\\s*(\\d{1,2})\\s*日").first(t) {
                let month = Int(m.g[2]) ?? 0
                let day = Int(m.g[3]) ?? 0
                if (1...12).contains(month) && (1...31).contains(day) {
                    out.date = "\(m.g[1])-\(pad2(m.g[2]))-\(pad2(m.g[3]))"
                }
            }
            if out.date == nil, let gridLines {
                let tagRow = gridLines.firstIndex { Rx("\\d{4}\\s*年").contains($0) && $0.contains("月") } ?? -1
                if tagRow >= 0 {
                    let year = Rx("\\d{4}").first(gridLines[tagRow])?.g[0]
                    let cand = [gridLines[tagRow], tagRow + 1 < gridLines.count ? gridLines[tagRow + 1] : ""]
                    for ln in cand {
                        guard let mm = Rx("月\\s*(\\d{1,2})\\D{0,3}(\\d{1,2})\\s*日?").first(ln) else { continue }
                        let month = Int(mm.g[1]) ?? 0
                        let day = Int(mm.g[2]) ?? 0
                        if let year, (1...12).contains(month), (1...31).contains(day) {
                            out.date = "\(year)-\(pad2(month.description))-\(pad2(day.description))"
                            break
                        }
                    }
                }
            }
        }
        if out.date == nil {
            if let m = Rx("(\\d{4})\\s*年\\s*(\\d{1,2})\\s*月\\s*(\\d{1,2})").first(t) {
                let month = Int(m.g[2]) ?? 0
                let day = Int(m.g[3]) ?? 0
                if (1...12).contains(month) && (1...31).contains(day) {
                    out.date = "\(m.g[1])-\(pad2(m.g[2]))-\(pad2(m.g[3]))"
                }
            }
        }

        // 时间：开车时间标签同行 > 下方 1~3 行 > 折叠文本 > 全篇最后一个 HH:MM
        if let gridLines {
            let ckRow = gridLines.firstIndex { $0.contains("开车时间") } ?? -1
            if ckRow >= 0 {
                if let same = Rx("(\\d{1,2}):(\\d{2})(?=\\D|$)").first(gridLines[ckRow]) {
                    out.time = pad2(same.g[1]) + ":" + same.g[2]
                } else if ckRow + 1 <= gridLines.count - 1 {
                    for i in (ckRow + 1)...min(ckRow + 3, gridLines.count - 1) {
                        guard let hm = Rx("(\\d{1,2}):(\\d{2})(?=\\D|$)").first(gridLines[i]) else { continue }
                        out.time = pad2(hm.g[1]) + ":" + hm.g[2]
                        break
                    }
                }
            }
        }
        if out.time == nil {
            if let m = Rx("开车时间\\D{0,40}?(\\d{1,2}):(\\d{2})(?=\\D|$)").first(t) {
                out.time = pad2(m.g[1]) + ":" + m.g[2]
            }
        }
        if out.time == nil {
            let all = Rx("(\\d{1,2}):(\\d{2})(?=\\D|$)").allMatches(t)
            if let pick = all.last {
                out.time = pad2(pick.g[1]) + ":" + pick.g[2]
            }
        }

        // 车厢 / 座位
        if let m = Rx("(\\d{1,2})\\s*车\\s*(\\d{1,2}[A-Za-z0-9]?)").first(t) {
            out.carriageNo = m.g[1]
            out.seatNo = m.g[2]
        }
        if let m = Rx("(\\d{1,2}[A-Za-z0-9]?)\\s*号?\\s*(上铺|中铺|下铺|卧)").first(t) {
            out.seatPosition = m.g[2]
        }

        // 席别
        if let m = seatClassRe.first(t) {
            out.seatClass = m.g[1]
        }

        // 检票口
        var ck = Rx("([\\u4e00-\\u9fa5]{1,12}站?)\\s*(\\d{1,2}(?:[A-Za-z]\\d{0,2}[A-Za-z]?\\d{0,2}|号|室)?)\\s*检票口").first(t)
        if ck == nil {
            ck = Rx("检票口\\s*([\\u4e00-\\u9fa5]{1,12}站?)\\s*(\\d{1,2}(?:[A-Za-z]\\d{0,2}[A-Za-z]?\\d{0,2}|号|室)?)?").first(t)
        }
        if let ck, !ck.g[1].isEmpty || !ck.g[2].isEmpty {
            out.checkinRoom = ck.g[1].trimmingCharacters(in: .whitespaces)
                + (ck.g[2].isEmpty ? "" : " " + ck.g[2]) + "检票口"
        } else if let ck3 = Rx("检票口\\s*([A-Za-z]?\\d{1,2}[A-Za-z]?\\d{0,2}[A-Za-z]?\\d{0,2})(?![A-Za-z0-9])(?!车)").first(t) {
            out.checkinRoom = ck3.g[1] + "检票口"
        } else if let m = Rx("检票[:：]?\\s*([\\u4e00-\\u9fa50-9A-Za-z]{1,16})").first(t) {
            out.checkinRoom = "检票: " + m.g[1]
        }

        // 姓名 + 证件
        let idMatch = Rx("([\\u4e00-\\u9fa5]{1,6})\\s*(\\d{2,}\\*+\\d{2,}|\\d{17}[\\dXx])").first(t)
        if let idMatch {
            out.name = idMatch.g[1]
            out.identity = idMatch.g[2]
        }

        // 票号 / 取票机号：按语义识别（标签 > 数值特征），与票面版面顺序无关。
        if let m = Rx("(\\d{13,19}[A-Z]\\d{6})(?!\\d)", .caseInsensitive).first(t) {
            let long = m.g[0].uppercased()
            out.ticketMachineId = long
            if let tail = Rx("[A-Z]\\d{6}$").first(long) {
                out.ticketNo = tail.g[0]
            }
        }
        let labelRe = Rx("(取\\s*票\\s*机\\s*(?:编\\s*)?号|电子\\s*(?:客\\s*)?票\\s*号|票\\s*号|订\\s*单\\s*号)[:：]?\\s*([A-Za-z0-9\\-]{4,30})", .caseInsensitive)
        for m in labelRe.allMatches(t) {
            let label = m.g[1].replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
            let value = m.g[2]
            if label.hasPrefix("取票机") {
                out.ticketMachineId = value
            } else if label.hasPrefix("电子") {
                if (out.ticketMachineId ?? "").isEmpty { out.ticketMachineId = value }
            } else if label.hasPrefix("订单") {
                if (out.ticketNo ?? "").isEmpty { out.ticketNo = value }
            } else {
                out.ticketNo = value
            }
        }
        if (out.ticketMachineId ?? "").isEmpty {
            let idRange = idMatch?.range
            var candidates: [(String, NSRange)] = []
            for m in Rx("\\d{15,25}").allMatches(t) {
                if let idRange {
                    let last = m.range.location + m.range.length - 1
                    if !(last < idRange.location || m.range.location > idRange.location + idRange.length - 1) { continue }
                }
                candidates.append((m.g[0], m.range))
            }
            if let best = candidates.max(by: { $0.0.count < $1.0.count }) {
                out.ticketMachineId = best.0
            }
        }
        if (out.ticketNo ?? "").isEmpty {
            if let m = Rx("(?<![A-Za-z0-9])([A-Z]\\d{6})(?![0-9A-Za-z])", .caseInsensitive).first(t) {
                out.ticketNo = m.g[0].uppercased()
            }
        }

        // 电子客票二维码
        if let m = Rx("https?://e\\.12306\\.cn/orderId/([A-Za-z0-9]+)/?", .caseInsensitive).first(t) {
            out.qrcodeContent = m.g[0]
        } else if let m = Rx("https?://e\\.12306\\.cn/[A-Za-z0-9\\-]+", .caseInsensitive).first(t) {
            out.qrcodeContent = m.g[0]
        }

        // 票价
        if let m = Rx("票价[:：]?\\s*(\\d+(?:\\.\\d+)?)\\s*元").first(t) {
            out.price = m.g[1]
        }

        // 旗帜
        if let sc = out.seatClass, let idx = Rx(NSRegularExpression.escapedPattern(for: sc)).first(t)?.range.location {
            let ns = t as NSString
            let len = min(20, ns.length - idx)
            if len > 0 {
                let zone = ns.substring(with: NSRange(location: idx, length: len))
                out.flagStudent = zone.contains("学")
                out.flagDiscount = zone.contains("退") || zone.contains("改") || zone.contains("惠")
                out.flagOnline = zone.contains("网")
                out.flagChild = zone.contains("孩")
            }
        }
        out.infoLine1 = t.contains("限乘当日当次车") ? 2 : 0
        return out
    }

    // MARK: - 铁路电子发票解析

    static func parseInvoiceText(_ text: String) -> ParsedTicket {
        let t = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        var out = ParsedTicket(source: "invoice", infoLine1: 0)

        if let m = Rx("(^|\\D)([GCDTKZ]\\d{1,5})(?!\\d)").first(t) {
            out.trainNo = m.g[2]
        }
        if let m = Rx("([\\u4e00-\\u9fa5]{2,8})\\s*站?\\s+([GCDTKZ]\\d{1,5})\\s+([\\u4e00-\\u9fa5]{2,8})\\s*站?").first(t) {
            out.startStation = stripStationSuffix(m.g[1])
            out.endStation = stripStationSuffix(m.g[3])
            if (out.trainNo ?? "").isEmpty { out.trainNo = m.g[2] }
        }
        if (out.startStation ?? "").isEmpty || (out.endStation ?? "").isEmpty {
            if let tm = Rx("([GCDTKZ]\\d{1,5})").first(t) {
                let ns = t as NSString
                let leftPart = ns.substring(to: min(tm.range.location, ns.length))
                let left = Rx("([\\u4e00-\\u9fa5]{2,8})\\s*站(?!\\s*[\\u4e00-\\u9fa5])").allMatches(leftPart)
                if let last = left.last, (out.startStation ?? "").isEmpty {
                    out.startStation = last.g[1]
                        .replacingOccurrences(of: "\\s*站.*$", with: "", options: .regularExpression)
                        .trimmingCharacters(in: .whitespaces)
                }
                let afterLoc = tm.range.location + tm.range.length
                if afterLoc < ns.length {
                    let rightPart = ns.substring(from: afterLoc)
                    if let right = Rx("^\\s*([\\u4e00-\\u9fa5]{2,8})\\s*站").first(rightPart), (out.endStation ?? "").isEmpty {
                        out.endStation = stripStationSuffix(right.g[1])
                    }
                }
            }
        }

        if let dt = Rx("(\\d{4})\\s*年\\s*(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*日\\s*(\\d{1,2}):(\\d{2})\\s*开").first(t) {
            let month = Int(dt.g[2]) ?? 0
            let day = Int(dt.g[3]) ?? 0
            if (1...12).contains(month) && (1...31).contains(day) {
                out.date = "\(dt.g[1])-\(pad2(dt.g[2]))-\(pad2(dt.g[3]))"
                out.time = pad2(dt.g[4]) + ":" + dt.g[5]
            }
        } else if let m = Rx("(\\d{1,2}):(\\d{2})\\s*开").first(t) {
            out.time = pad2(m.g[1]) + ":" + m.g[2]
        }

        let cm = Rx("(\\d{1,2})\\s*车\\s*([0-9]{1,2}[A-Za-z]?|无座|上铺|中铺|下铺)\\s*号?").first(t)
        if let cm {
            out.carriageNo = cm.g[1]
            out.seatNo = cm.g[2]
        }
        let ns = t as NSString
        var cls: [String]?
        if let cm, cm.range.location + cm.range.length < ns.length {
            let tail = ns.substring(from: cm.range.location + cm.range.length)
            cls = Rx("(特等座|一等座|二等座|商务座|软座|硬座|软卧|硬卧|动卧|无座)").first(tail)?.g
        }
        if let c = cls ?? Rx("(特等座|一等座|二等座|商务座|软座|硬座|软卧|硬卧|动卧|无座)").first(t)?.g {
            out.seatClass = c[1]
        }

        let idm = Rx("(^|[^\\d])(\\d{2,}[0-9]*\\*{2,}[0-9]{2,})").first(t)
            ?? Rx("(^|[^\\d])(\\d{17}[\\dXx])(?!\\d)").first(t)
        if let idm {
            out.identity = idm.g[2]
        }
        var nm = Rx("购买方名称[:：]\\s*([\\u4e00-\\u9fa5]{1,6})").first(t)
        if nm == nil, let idm, idm.range.location + idm.range.length < ns.length {
            let tail = ns.substring(from: idm.range.location + idm.range.length)
            nm = Rx("^\\s*([\\u4e00-\\u9fa5]{1,6})").first(tail)
        }
        if let nm { out.name = nm.g[1] }

        if let m = Rx("发票号码[:：]?\\s*([A-Za-z0-9]{8,30})").first(t) { out.ticketNo = m.g[1] }
        if let m = Rx("电子(?:客)?票\\s*号[:：]?\\s*([A-Za-z0-9]{8,30})").first(t) { out.ticketMachineId = m.g[1] }
        if let m = Rx("取\\s*票\\s*机\\s*(?:编\\s*)?号[:：]?\\s*([A-Za-z0-9\\-]{2,30})").first(t) { out.ticketMachineId = m.g[1] }
        if let m = Rx("(?:票价|退票费)[:：]?\\s*[￥¥]?\\s*(\\d+(?:\\.\\d+)?)").first(t) { out.price = m.g[1] }

        out.flagDiscount = Rx("改签|退票|差额退票").contains(t)
        out.flagStudent = t.contains("学生")
        out.flagChild = t.contains("儿童") || t.contains("孩")
        return out
    }

    // MARK: - 粘贴文本

    static func parsePasteText(_ text: String, nowYear: Int? = nil) -> ParsedTicket? {
        let t = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        let year = nowYear ?? Calendar.current.component(.year, from: Date())
        var out = parseTicketText(t)

        if out.date == nil {
            if let m = Rx("(?:(\\d{4})\\s*年\\s*)?(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*日").first(t) {
                let y = m.g[1].isEmpty ? String(year) : m.g[1]
                out.date = "\(y)-\(pad2(m.g[2]))-\(pad2(m.g[3]))"
            }
        }
        if out.price == nil {
            if let m = Rx("(?:票价|金额|实付|合计)[:：]?\\s*[￥¥]?\\s*(\\d+(?:\\.\\d+)?)").first(t) {
                out.price = m.g[1]
            }
        }
        if let s = out.startStation, !s.isEmpty, badStation.contains(s) { out.startStation = nil }
        if let e = out.endStation, !e.isEmpty, badStation.contains(e) { out.endStation = nil }
        if let m = Rx("([\\u4e00-\\u9fa5]{2,6})\\s*(?:-|—|–|~|～|至|到|→)\\s*([\\u4e00-\\u9fa5]{2,6})").first(t) {
            let a = stripStationSuffix(m.g[1])
            let b = stripStationSuffix(m.g[2])
            if !badStation.contains(a) && !badStation.contains(b) {
                out.startStation = a
                out.endStation = b
            }
        }
        if (out.checkinRoom ?? "").isEmpty {
            if let m = Rx("检票口[:：]?\\s*([A-Za-z0-9]{1,4})").first(t) {
                out.checkinRoom = m.g[1] + "检票口"
            }
        }
        return out
    }

    static func isInvoiceText(_ text: String) -> Bool {
        Rx("电子发票（铁路电子客票）|电子发票\\(铁路电子客票\\)|发票号码\\s*[:：]").contains(text)
    }

    static func parsePdf(_ text: String, lines: [String], ys: [Float]) -> ParsedTicket {
        isInvoiceText(text) ? parseInvoiceText(text) : parseTicketText(text, gridLines: lines, gridYs: ys)
    }

    /// pdf 文本项 → 坐标栅格（3pt 行高带、40pt 列宽）。
    static func gridFromItems(_ items: [Item]) -> ([String], [Float]) {
        var rows: [Int: [Int: String]] = [:]
        var yMax: [Int: Float] = [:]
        for item in items {
            if item.str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            let row = Int(floor(Double(item.y / 3)))
            let col = Int(floor(Double(item.x / 40)))
            var cells = rows[row] ?? [:]
            cells[col] = cells[col].map { "\($0) \(item.str)" } ?? item.str
            rows[row] = cells
            yMax[row] = max(yMax[row] ?? 0, item.y)
        }
        let ordered = rows.keys.sorted { (yMax[$0] ?? 0) > (yMax[$1] ?? 0) }
        var lines: [String] = []
        var ys: [Float] = []
        for row in ordered {
            let cells = rows[row] ?? [:]
            let keys = cells.keys.sorted()
            var sb = ""
            var prevKey: Int?
            for key in keys {
                if let prevKey, key > prevKey + 1 { sb += " " }
                sb += cells[key] ?? ""
                prevKey = key
            }
            lines.append(sb)
            ys.append(yMax[row] ?? 0)
        }
        return (lines, ys)
    }

    private static func stripStationSuffix(_ s: String) -> String {
        s.hasSuffix("站") ? String(s.dropLast()) : s
    }

    private static func indexOfFirstAny(_ text: String, _ needles: [String]) -> Int {
        let ns = text as NSString
        var best = -1
        for n in needles {
            let loc = ns.range(of: n).location
            if loc != NSNotFound && (best < 0 || loc < best) { best = loc }
        }
        return best
    }
}

// MARK: - 轻量正则封装

struct RxMatch {
    let g: [String]
    let range: NSRange
}

struct Rx {
    private let re: NSRegularExpression

    init(_ pattern: String, _ options: NSRegularExpression.Options = []) {
        self.re = try! NSRegularExpression(pattern: pattern, options: options)
    }

    private func groups(_ m: NSTextCheckingResult, _ ns: NSString) -> [String] {
        var out: [String] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return out
    }

    func allMatches(_ text: String) -> [RxMatch] {
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            RxMatch(g: groups($0, ns), range: $0.range)
        }
    }

    func first(_ text: String) -> RxMatch? {
        allMatches(text).first
    }

    func all(_ text: String) -> [[String]] {
        allMatches(text).map { $0.g }
    }

    func contains(_ text: String) -> Bool {
        first(text) != nil
    }

    func wholeMatch(_ text: String) -> Bool {
        guard let m = first(text) else { return false }
        return m.range.location == 0 && m.range.length == (text as NSString).length
    }
}
