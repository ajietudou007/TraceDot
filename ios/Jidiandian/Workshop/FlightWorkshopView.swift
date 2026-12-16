import PhotosUI
import SwiftUI
import UIKit

/// S09-2 登机牌工坊：外观 / 航段 / 乘客 / 详情四段，票面样式 6 套、头部布局 4 种、Logo 方案 3 种。
/// 字段与候选值照 5.5 的 `FlightWorkshopScreen.kt` 原样搬运。
struct FlightWorkshopView: View {

    var editing: TicketRecord?

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var values = WsValues()
    @State private var style = "classic"
    @State private var tone = ""
    @State private var showQr = true
    @State private var showBar = true
    @State private var error: String?
    @State private var saving = false
    @State private var loaded = false
    @State private var photoItem: PhotosPickerItem?
    @State private var recognizing = false
    @State private var recognizeGen = 0
    @State private var note: String?

    private static let styles: [(String, String)] = [
        ("classic", "经典"), ("p1", "P1 极简"), ("p2", "P2 夜航"),
        ("p3", "P3 复古"), ("p4", "P4 渐变"), ("p5", "P5 存根"),
    ]

    private static let layouts: [(String, String)] = [
        ("classic", "标准"), ("p1", "竖联"), ("p2", "双联"),
        ("p3", "紧凑"), ("p4", "大字"), ("p5", "极简"),
    ]

    private static let logos: [(String, String)] = [
        ("bordered", "模式一 · 圆角底框"), ("plain", "模式二 · 纯图"), ("circle", "模式三 · 圆形"),
    ]

    private static let heads: [(String, String)] = [
        ("v-left", "纵向排列 · 居左"), ("v-center", "纵向排列 · 居中"),
        ("h-left", "横向排列 · 居左"), ("h-center", "横向排列 · 居中"),
    ]

    private static let cabins = [
        "F 头等舱", "A 头等舱", "C 公务舱", "J 公务舱", "W 超级经济舱",
        "Y 经济舱", "B 经济舱", "M 经济舱", "Q 经济舱", "T 经济舱", "K 经济舱", "L 经济舱", "自定义",
    ]

    private static let puncts = ["准点", "早点", "晚点"]

    private static let tones: [(String, String)] = [
        ("#ff6a00", "川航橙"), ("#c8102e", "国航红"), ("#005baa", "东航蓝"), ("#e60012", "南航红"),
        ("#003b7a", "厦航蓝"), ("#1b3a6b", "夜航蓝"), ("#00843d", "深航绿"), ("#f2a900", "金穗黄"),
        ("#7a1f5c", "紫罗兰"), ("#111111", "墨黑"), ("#5a6270", "石墨灰"), ("#0f9b8e", "青碧"),
    ]

    private static let airlines: [(String, String)] = [
        ("3U", "四川航空"), ("CA", "中国国际航空"), ("MU", "中国东方航空"), ("CZ", "中国南方航空"),
        ("HU", "海南航空"), ("MF", "厦门航空"), ("ZH", "深圳航空"), ("SC", "山东航空"),
        ("PN", "西部航空"), ("EU", "成都航空"), ("HO", "吉祥航空"), ("9C", "春秋航空"),
        ("GJ", "长龙航空"), ("GS", "天津航空"), ("KN", "中国联合航空"), ("KY", "昆明航空"),
        ("TV", "西藏航空"), ("JD", "首都航空"),
    ]

    /// 城市 → 三字码（原型表单不采集三字码，这里按城市自动补）。
    private static let cityIata: [(String, String)] = [
        ("北京", "PEK"), ("上海", "SHA"), ("广州", "CAN"), ("深圳", "SZX"), ("成都", "CTU"),
        ("重庆", "CKG"), ("杭州", "HGH"), ("南京", "NKG"), ("西安", "XIY"), ("厦门", "XMN"),
        ("昆明", "KMG"), ("青岛", "TAO"), ("武汉", "WUH"), ("长沙", "CSX"), ("天津", "TSN"),
        ("郑州", "CGO"), ("三亚", "SYX"), ("海口", "HAK"), ("大连", "DLC"), ("沈阳", "SHE"),
        ("哈尔滨", "HRB"), ("济南", "TNA"), ("福州", "FOC"), ("南宁", "NNG"), ("贵阳", "KWE"),
        ("乌鲁木齐", "URC"), ("拉萨", "LXA"), ("兰州", "LHW"), ("香港", "HKG"), ("澳门", "MFM"),
        ("台北", "TPE"), ("东京", "TYO"), ("大阪", "OSA"), ("首尔", "SEL"), ("曼谷", "BKK"),
        ("新加坡", "SIN"), ("伦敦", "LON"), ("巴黎", "PAR"), ("纽约", "NYC"), ("洛杉矶", "LAX"),
    ]

    private var sections: [WsSection] {
        [
            WsSection("A", en: "票面外观", fields: [
                WsField("airline", "航空公司", placeholder: "中国东方航空", full: true,
                        kind: .options(Self.airlines.map { $0.1 })),
                WsField("headLayout", "头部布局", kind: .options(Self.heads.map { $0.1 })),
                WsField("logoMode", "Logo 展示方案", kind: .options(Self.logos.map { $0.1 })),
                WsField("memo", "纪念文案", placeholder: "纪念票根，不具备登机效力", full: true),
            ]),
            WsSection("B", en: "航段 · 航班", fields: [
                WsField("cityFrom", "出发城市", placeholder: "北京", required: true),
                WsField("cityTo", "到达城市", placeholder: "上海", required: true),
                WsField("airportFrom", "出发机场", placeholder: "如 首都国际机场"),
                WsField("airportTo", "到达机场", placeholder: "如 虹桥国际机场"),
                WsField("termFrom", "出发航站楼", placeholder: "如 T2"),
                WsField("termTo", "到达航站楼", placeholder: "如 T3"),
                WsField("train", "航班号", placeholder: "MU5101", mono: true),
                WsField("gate", "登机口", placeholder: "如 C12"),
                WsField("board", "登机时间", placeholder: "07:20", kind: .time),
                WsField("takeoff", "起飞时间", placeholder: "08:05", kind: .time),
                WsField("date", "日期", required: true, full: true, kind: .date),
            ]),
            WsSection("C", en: "乘客 · 座位", fields: [
                WsField("name", "姓名（中文）", placeholder: "阿杰", required: true),
                WsField("nameEn", "姓名（拼音）", placeholder: "A JIE"),
                WsField("seat", "座位号", placeholder: "12A", mono: true),
                WsField("seatClass", "舱位", placeholder: "请选择舱位", kind: .options(Self.cabins)),
                WsField("ci", "序号", placeholder: "018", mono: true, kind: .number),
                WsField("ticketNo", "电子客票号", placeholder: "781-2345678901", mono: true),
            ]),
            WsSection("E", en: "登机牌详情", fields: [
                WsField("arr", "到达时间", placeholder: "10:20", kind: .time),
                WsField("km", "里程（km）", placeholder: "1080", mono: true, kind: .number),
                WsField("price", "票价（元）", placeholder: "990.00", mono: true, kind: .number),
                WsField("tail", "机尾号", placeholder: "如 B-306F", mono: true),
                WsField("actype", "机型", placeholder: "如 A330-300"),
                WsField("acmfr", "制造商", placeholder: "空客 / 波音"),
                WsField("fleet", "机队", placeholder: "如 东航 A330 机队"),
                WsField("punctuality", "正晚点", placeholder: "请选择", kind: .options(Self.puncts)),
                WsField("deviation", "偏差（分钟）", placeholder: "+2 / -1", mono: true),
            ]),
        ]
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        WorkshopScaffold(
            title: "登机牌工坊",
            preview: draft,
            serial: editing?.ticketNo ?? "待生成",
            editing: editing != nil,
            error: error,
            onBack: { dismiss() },
            onSave: { Task { await save() } },
            params: {
                WsStyleChips(title: "票面样式", options: Self.styles, selection: $style)
                WsStyleChips(title: "主题色", options: Self.tones, selection: $tone)
                HStack(spacing: 8) {
                    JddChip(text: "二维码", active: showQr) { showQr.toggle() }
                    JddChip(text: "条形码", active: showBar) { showBar.toggle() }
                    Spacer(minLength: 0)
                    if !tone.isEmpty {
                        Text("已指定主题色")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    } else {
                        Text("跟随航司配色")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }
                }
            },
            form: {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            JddSectionHead(title: section.title)
                            Text(section.en)
                                .font(JddFont.caption)
                                .kerning(1.2)
                                .foregroundColor(c.text3)
                            Spacer(minLength: 0)
                        }
                        WsFieldGrid(fields: section.fields, values: $values)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
                    .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
                    .padding(.horizontal, 16)
                }

                ocrCard(c)
            }
        )
        .onAppear(perform: load)
        .onChange(of: photoItem) { item in
            guard let item else { return }
            photoItem = nil
            recognizePhoto(item)
        }
        .overlay(alignment: .bottom) {
            if let note {
                JddToastBanner(text: note)
                    .padding(.bottom, 26)
            }
        }
    }

    // MARK: - 登机牌照片识别（Vision 离线 OCR）

    @ViewBuilder
    private func ocrCard(_ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                JddSectionHead(title: "F")
                Text("登机牌照片识别")
                    .font(JddFont.caption)
                    .kerning(1.2)
                    .foregroundColor(c.text3)
                Spacer(minLength: 0)
            }
            Text("上传登机牌照片，离线识别航班号、机场、航站楼、登机口、座位与姓名，结果填入上方表单。")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .lineSpacing(5)
            HStack(spacing: 8) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    HStack(spacing: 5) {
                        if recognizing { ProgressView().scaleEffect(0.7) }
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 11, weight: .semibold))
                        Text(recognizing ? "正在识别…" : "上传登机牌照片")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(recognizing ? c.text3 : c.blueDeep)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 9).fill(c.bg))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(c.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(recognizing)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
        .padding(.horizontal, 16)
    }

    private func showNote(_ msg: String) {
        note = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if note == msg { note = nil }
        }
    }

    private func recognizePhoto(_ item: PhotosPickerItem) {
        if recognizing { return }
        recognizeGen += 1
        let gen = recognizeGen
        recognizing = true
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    if gen == recognizeGen {
                        recognizing = false
                        showNote("无法读取这张图片，请换一张照片")
                    }
                    return
                }
                let text = await TicketOcr.recognizeText(from: image)
                let parsed = TicketOcr.parseFlight(text)
                if gen != recognizeGen { return }
                recognizing = false
                if !parsed.hasAnything {
                    showNote("没有识别出航班 / 机场，请换一张更清晰的登机牌")
                } else {
                    fillFlight(parsed)
                    let head = [parsed.flightNo, parsed.cityFrom, parsed.cityTo].compactMap { $0 }.joined(separator: " ")
                    showNote(head.isEmpty ? "已识别并填入表单" : "已识别：\(head)")
                }
            } catch {
                if gen == recognizeGen {
                    recognizing = false
                    showNote("识别失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func fillFlight(_ p: TicketOcr.ParsedFlight) {
        if let v = p.flightNo?.trimmingCharacters(in: .whitespaces), !v.isEmpty {
            values["train"] = v.uppercased()
        }
        if let code = p.airlineCode, let hit = Self.airlines.first(where: { $0.0 == code }) {
            values["airline"] = hit.1
        }
        if let v = p.cityFrom, !v.isEmpty { values["cityFrom"] = v }
        if let v = p.cityTo, !v.isEmpty { values["cityTo"] = v }
        if let v = p.airportFrom, !v.isEmpty { values["airportFrom"] = v }
        if let v = p.airportTo, !v.isEmpty { values["airportTo"] = v }
        if let v = p.termFrom, !v.isEmpty { values["termFrom"] = v.uppercased() }
        if let v = p.termTo, !v.isEmpty { values["termTo"] = v.uppercased() }
        if let d = p.date, Rx("\\d{4}-\\d{2}-\\d{2}").wholeMatch(d) { values["date"] = d }
        if let v = p.boarding, !v.isEmpty { values["board"] = v }
        if let v = p.takeoff, !v.isEmpty { values["takeoff"] = v }
        if let v = p.gate, !v.isEmpty { values["gate"] = v.uppercased() }
        if let v = p.seat, !v.isEmpty { values["seat"] = v.uppercased() }
        if let letter = p.cabin, let hit = Self.cabins.first(where: { $0.count > 1 && $0.hasPrefix(letter.uppercased()) }) {
            values["seatClass"] = hit
        }
        if let v = p.seq, !v.isEmpty { values["ci"] = v }
        if let v = p.etkt, !v.isEmpty { values["ticketNo"] = v }
        if let v = p.nameCn, !v.isEmpty { values["name"] = v }
        if let v = p.pinyin, !v.isEmpty { values["nameEn"] = v }
    }

    // MARK: - 回填 / 提交

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let r = editing else {
            values["date"] = WsDate.today()
            values["punctuality"] = "准点"
            values["logoMode"] = "模式一 · 圆角底框"
            values["headLayout"] = "纵向排列 · 居左"
            return
        }
        values.raw = [
            "airline": r.airline ?? "", "headLayout": Self.label(Self.heads, r.headLayout ?? "v-left"),
            "logoMode": Self.label(Self.logos, r.logoMode ?? "bordered"), "memo": r.note ?? "",
            "cityFrom": r.fromCity ?? r.from ?? "", "cityTo": r.toCity ?? r.to ?? "",
            "airportFrom": r.from ?? "", "airportTo": r.to ?? "",
            "termFrom": r.depPlatform ?? "", "termTo": r.arrPlatform ?? "",
            "train": r.train ?? "", "gate": r.gate ?? "",
            "board": r.dep ?? "", "takeoff": r.depTime ?? "", "date": r.date ?? WsDate.today(),
            "name": r.name ?? "", "nameEn": r.nameEn ?? "",
            "seat": r.seat ?? "", "seatClass": r.seatClass ?? "",
            "ci": r.ci.map { String($0) } ?? "", "ticketNo": r.ticketNo ?? "",
            "arr": r.arr ?? "", "km": Self.numberText(r.km), "price": Self.numberText(r.price),
            "tail": r.tail ?? "", "actype": r.actype ?? "", "acmfr": r.acmfr ?? "",
            "fleet": r.fleet ?? "", "punctuality": r.punctuality ?? "", "deviation": Self.numberText(r.deviation),
        ]
        style = Self.styles.contains { $0.0 == r.faceStyle } ? (r.faceStyle ?? "classic") : "classic"
        tone = r.faceColor ?? ""
        showQr = r.showQr ?? true
        showBar = r.showBar ?? true
    }

    private var draft: TicketRecord {
        var r = TicketRecord()
        r.id = editing?.id ?? "preview"
        r.sv = 2
        r.kind = "航班"
        r.mode = "flight"
        r.train = values.text("train")
        r.from = values.text("cityFrom")
        r.to = values.text("cityTo")
        r.fromCity = values.text("cityFrom")
        r.toCity = values.text("cityTo")
        r.fromCode = Self.iata(values.text("cityFrom"))
        r.toCode = Self.iata(values.text("cityTo"))
        r.depPlatform = values.text("termFrom")
        r.arrPlatform = values.text("termTo")
        r.date = values.text("date")
        r.dep = values.text("board")
        r.depTime = values.text("takeoff")
        r.arr = values.text("arr")
        r.gate = values.text("gate")
        r.seat = values.text("seat")
        r.seatClass = values.text("seatClass")
        r.ticketNo = values.text("ticketNo")
        r.ci = values.int("ci")
        r.name = values.text("name")
        r.nameEn = values.text("nameEn")
        let airlineName = values.text("airline")
        r.airline = airlineName
        r.airlineCode = Self.airlineCode(airlineName, values.text("train"))
        r.price = values.double("price")
        r.km = values.double("km")
        r.tail = values.text("tail")
        r.actype = values.text("actype")
        r.acmfr = values.text("acmfr")
        r.fleet = values.text("fleet")
        r.punctuality = values.text("punctuality")
        r.deviation = values.double("deviation")
        r.note = values.text("memo")
        r.faceStyle = style
        r.faceColor = tone.isEmpty ? nil : tone
        r.logoMode = Self.id(Self.logos, values["logoMode"])
        r.headLayout = Self.id(Self.heads, values["headLayout"])
        r.showQr = showQr
        r.showBar = showBar
        return r
    }

    private func save() async {
        guard !saving else { return }
        if values.text("cityFrom") == nil { error = "请填写出发城市"; return }
        if values.text("cityTo") == nil { error = "请填写到达城市"; return }
        if values.text("name") == nil { error = "请填写中文姓名"; return }
        error = nil
        saving = true
        _ = await WorkshopSave.commit(draft, original: editing, to: app)
        saving = false
        dismiss()
    }

    // MARK: - 工具

    private static func label(_ options: [(String, String)], _ id: String) -> String {
        options.first { $0.0 == id }?.1 ?? ""
    }

    private static func id(_ options: [(String, String)], _ label: String) -> String? {
        guard !label.isEmpty else { return nil }
        return options.first { $0.1 == label }?.0
    }

    private static func numberText(_ value: Double?) -> String {
        guard let value else { return "" }
        if value == value.rounded() { return String(Int(value)) }
        return String(value)
    }

    private static func iata(_ city: String?) -> String? {
        guard let city = city?.trimmingCharacters(in: .whitespaces), !city.isEmpty else { return nil }
        return cityIata.first { city.hasPrefix($0.0) }?.1
    }

    /// 航空公司 → 二字码：先按名称精确匹配，再用航班号前缀兜底。
    private static func airlineCode(_ name: String?, _ flight: String?) -> String? {
        if let n = name?.trimmingCharacters(in: .whitespaces), !n.isEmpty {
            if let hit = airlines.first(where: { $0.1 == n }) { return hit.0 }
            if let hit = airlines.first(where: { $0.1.hasPrefix(n) || n.hasPrefix($0.1) }) { return hit.0 }
        }
        guard let f = flight?.trimmingCharacters(in: .whitespaces).uppercased(), f.count >= 2 else { return nil }
        let prefix = String(f.prefix(2))
        return airlines.first { $0.0 == prefix }?.0
    }
}
