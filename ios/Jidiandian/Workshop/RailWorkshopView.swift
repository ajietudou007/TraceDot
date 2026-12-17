import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import UIKit

private struct RailImportItem: Identifiable {
    let id = UUID()
    let label: String
    let parsed: TicketTextParse.ParsedTicket
    let text: String
}

/// S09-1 火车票工坊：01 行程信息 → 02 乘客与备注 → 03 车票详情。
/// 字段、席别候选、8 套票面模板与安卓 `RailWorkshopScreen.kt` 一一对应。
struct RailWorkshopView: View {

    var editing: TicketRecord?

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var values = WsValues()
    @State private var style = "blue"
    @State private var marks: Set<String> = []
    @State private var error: String?
    @State private var saving = false
    @State private var loaded = false

    // 04 从文件导入
    @State private var importPhotos: [PhotosPickerItem] = []
    @State private var showPdfImporter = false
    @State private var importing = false
    @State private var importStatus = ""
    @State private var importItems: [RailImportItem] = []
    @State private var showImportSheet = false
    @State private var note: String?

    private static let styles: [(String, String)] = [
        ("blue", "蓝票"), ("bluePaper", "蓝纸票"), ("blueMag", "蓝磁票"), ("blueEtch", "蓝雕票"),
        ("blueEtchMag", "蓝雕磁票"), ("red", "红票"), ("redPaper", "红纸票"), ("redMag", "红磁票"),
    ]

    private static let seatClasses = [
        "商务座", "特等座", "一等座", "二等座", "二等座（无座）", "软卧", "硬卧", "软座", "硬座", "无座",
    ]

    private static let note1Options = ["限乘当日当次车", "—", "退票费：按票面金额 20%"]

    private static let note2Options = [
        "报销凭证 遗失不补 / 退票改签时必须交回车站",
        "买票请到12306 / 发货请到12306",
        "欢度国庆 祝福祖国",
        "奋斗百年路 启航新征程 / 热烈庆祝中国共产党成立100周年",
    ]

    private static let markOptions = ["孩", "学", "网", "惠", "残", "专", "军", "现", "赠", "静", "宠", "兑", "铺", "敬"]

    private var sections: [WsSection] {
        [
            WsSection("01", en: "行程信息", fields: [
                WsField("ticketNo", "票号", placeholder: "E123456789", mono: true),
                WsField("gate", "检票信息", placeholder: "8A 检票口"),
                WsField("from", "始发站", placeholder: "北京南"),
                WsField("to", "到达站", placeholder: "上海虹桥"),
                WsField("train", "车次", placeholder: "G1001", mono: true),
                WsField("seatClass", "席别", placeholder: "二等座", kind: .options(Self.seatClasses)),
                WsField("date", "乘车日期", required: true, kind: .date),
                WsField("dep", "开车时间", placeholder: "08:00", kind: .time),
                WsField("arr", "到达时间", placeholder: "12:36", kind: .time),
                WsField("price", "票价（元）", placeholder: "553.00", mono: true, kind: .number),
                WsField("carriage", "车厢", placeholder: "08", mono: true),
                WsField("seat", "座位", placeholder: "12A", mono: true),
                WsField("berth", "铺位", placeholder: "—", kind: .options(["—", "上铺", "中铺", "下铺"])),
            ]),
            WsSection("02", en: "乘客与备注", fields: [
                WsField("name", "姓名", placeholder: "与票面一致"),
                WsField("idNo", "证件号", placeholder: "身份证号", mono: true),
                WsField("note1", "附加信息一", placeholder: "限乘当日当次车", full: true, kind: .options(Self.note1Options)),
                WsField("note", "附加信息二", placeholder: "可选，票面底部小字", full: true, kind: .options(Self.note2Options)),
            ]),
            WsSection("03", en: "车票详情", fields: [
                WsField("machineNo", "取票机编号", placeholder: "如 C0231", mono: true),
                WsField("km", "里程（km）", placeholder: "1318", mono: true, kind: .number),
                WsField("depPf", "出发站台", placeholder: "如 8"),
                WsField("arrPf", "到达站台", placeholder: "如 12"),
                WsField("punct", "正晚点", placeholder: "正点", kind: .options(["正点", "早点", "晚点", "—"])),
                WsField("dev", "偏差（分钟）", placeholder: "0", mono: true, kind: .number),
                WsField("bureau", "配属局", placeholder: "上海局"),
                WsField("fleet", "客运段", placeholder: "上海客运段"),
                WsField("emu", "车号", placeholder: "CR400BF-5033"),
                WsField("model", "车型", placeholder: "CR400BF"),
                WsField("acmfr", "制造厂商", placeholder: "中车长客"),
                WsField("owner", "车辆所属", placeholder: "上海动车段"),
            ]),
        ]
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        WorkshopScaffold(
            title: "火车票工坊",
            preview: draft,
            serial: serial,
            editing: editing != nil,
            error: error,
            onBack: { dismiss() },
            onSave: { Task { await save() } },
            onExport: nil,
            params: {
                WsStyleChips(title: "票面模板", options: Self.styles, selection: $style)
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
                        if section.title == "02" { marksRow(c) }
                        WsFieldGrid(fields: section.fields, values: $values)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
                    .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
                    .padding(.horizontal, 16)
                }

                importCard(c)
            }
        )
        .onAppear(perform: load)
        .onChange(of: importPhotos) { items in
            guard !items.isEmpty else { return }
            importPhotos = []
            Task { await handleImages(items) }
        }
        .fileImporter(isPresented: $showPdfImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                Task { await handlePdfs(urls) }
            case .failure(let e):
                showNote("导入失败：\(e.localizedDescription)")
            }
        }
        .sheet(isPresented: $showImportSheet) {
            RailImportSheet(
                items: importItems,
                onPick: { p in
                    showImportSheet = false
                    fillFromParsed(p)
                    let head = [p.trainNo, p.startStation, p.endStation].compactMap { $0 }.joined(separator: " ")
                    showNote(head.isEmpty ? "已识别并填入表单" : "已填入：\(head)")
                },
                onExportCSV: { exportCsv() },
                onClose: { showImportSheet = false }
            )
        }
        .overlay(alignment: .bottom) {
            if let note {
                JddToastBanner(text: note)
                    .padding(.bottom, 26)
            }
        }
    }

    // MARK: - 04 从文件导入

    @ViewBuilder
    private func importCard(_ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                JddSectionHead(title: "04")
                Text("从文件导入")
                    .font(JddFont.caption)
                    .kerning(1.2)
                    .foregroundColor(c.text3)
                Spacer(minLength: 0)
            }
            Text("支持 12306 行程信息提示 PDF、票面截图与剪贴板文本；离线识别，多张结果可逐张填入或导出 CSV。")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .lineSpacing(5)
            HStack(spacing: 8) {
                PhotosPicker(selection: $importPhotos, maxSelectionCount: 10, matching: .images) {
                    importActionLabel("图片识别", icon: "photo.on.rectangle")
                }
                .buttonStyle(.plain)
                Button {
                    showPdfImporter = true
                } label: {
                    importActionLabel("导入 PDF", icon: "doc.richtext")
                }
                .buttonStyle(.plain)
                Button {
                    pasteText()
                } label: {
                    importActionLabel("粘贴文本", icon: "doc.on.clipboard")
                }
                .buttonStyle(.plain)
            }
            if importing || !importStatus.isEmpty {
                HStack(spacing: 8) {
                    if importing { ProgressView() }
                    Text(importStatus.isEmpty ? "正在识别…" : importStatus)
                        .font(JddFont.caption)
                        .foregroundColor(c.text2)
                    Spacer(minLength: 0)
                }
            }
            if !importItems.isEmpty {
                HStack(spacing: 10) {
                    Text("已识别 \(importItems.count) 张")
                        .font(JddFont.caption)
                        .foregroundColor(c.blueDeep)
                    Spacer(minLength: 0)
                    Button("查看结果") { showImportSheet = true }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(c.blueDeep)
                    Button("导出 CSV") { exportCsv() }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(c.blueDeep)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
        .padding(.horizontal, 16)
    }

    private func importActionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundColor(JddPalette.of(scheme).blueDeep)
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 9).fill(JddPalette.of(scheme).bg))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(JddPalette.of(scheme).line, lineWidth: 1))
    }

    private func showNote(_ msg: String) {
        note = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if note == msg { note = nil }
        }
    }

    private func applyParsed(_ p: TicketTextParse.ParsedTicket, onlyBlank: Bool = false) {
        // 剪贴板补全时只填空字段；「—」这类占位不算已填
        func apply(_ current: String?, _ value: String?, _ assign: (String) -> Void) {
            guard let value else { return }
            let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if v.isEmpty { return }
            if onlyBlank, let current {
                let c = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !c.isEmpty && c != "—" { return }
            }
            assign(v)
        }
        apply(values["train"], p.trainNo?.uppercased()) { values["train"] = $0 }
        apply(values["from"], p.startStation.map { $0.hasSuffix("站") ? String($0.dropLast()) : $0 }) { values["from"] = $0 }
        apply(values["to"], p.endStation.map { $0.hasSuffix("站") ? String($0.dropLast()) : $0 }) { values["to"] = $0 }
        if let d = p.date, Rx("\\d{4}-\\d{2}-\\d{2}").wholeMatch(d) {
            apply(values["date"], d) { values["date"] = $0 }
        }
        apply(values["dep"], p.time) { values["dep"] = $0 }
        apply(values["carriage"], p.carriageNo?.filter { $0.isNumber }) { values["carriage"] = $0 }
        let parsedSeat = Self.splitSeat(p.seatNo)
        apply(values["seat"], p.seatNo) { _ in values["seat"] = parsedSeat.0 }
        let berth = !parsedSeat.1.isEmpty ? parsedSeat.1 : p.seatPosition
        apply(values["berth"], berth?.isEmpty == false ? berth : nil) { values["berth"] = $0 }
        if let sc = p.seatClass, Self.seatClasses.contains(sc) {
            apply(values["seatClass"], sc) { values["seatClass"] = $0 }
        }
        apply(values["price"], p.price) { values["price"] = $0 }
        apply(values["name"], p.name) { values["name"] = $0 }
        apply(values["idNo"], p.identity) { values["idNo"] = $0 }
        apply(values["gate"], p.checkinRoom) { values["gate"] = $0 }
        apply(values["ticketNo"], p.ticketNo) { values["ticketNo"] = $0 }
        apply(values["machineNo"], p.ticketMachineId) { values["machineNo"] = $0 }
        var nextMarks = marks
        if p.flagStudent { nextMarks.insert("学") }
        if p.flagChild { nextMarks.insert("孩") }
        if p.flagDiscount { nextMarks.insert("惠") }
        if p.flagOnline { nextMarks.insert("网") }
        if !nextMarks.isEmpty { marks = nextMarks }
    }

    private func fillFromParsed(_ p: TicketTextParse.ParsedTicket, onlyBlank: Bool = false) {
        applyParsed(p, onlyBlank: onlyBlank)
    }

    private func finishImport(found: [RailImportItem], failed: Int, error: String?) {
        importItems = found
        if found.isEmpty {
            let hint = (error?.isEmpty == false ? error : nil) ?? "没有识别到行程字段，请换一张更清晰的票面"
            showNote("导入失败：\(hint)")
        } else if found.count == 1 {
            let p = found[0].parsed
            fillFromParsed(p)
            let head = [p.trainNo, p.startStation, p.endStation].compactMap { $0 }.joined(separator: " ")
            showNote(head.isEmpty ? "已识别并填入表单" : "已填入：\(head)")
        } else {
            showImportSheet = true
        }
        if failed > 0 && !found.isEmpty {
            showNote("另有 \(failed) 张未识别出有效行程")
        }
    }

    private func handleImages(_ items: [PhotosPickerItem]) async {
        if importing { return }
        importing = true
        var found: [RailImportItem] = []
        var failed = 0
        var lastError: String?
        for (idx, item) in items.enumerated() {
            importStatus = "正在识别图片 \(idx + 1)/\(items.count)"
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    failed += 1
                    continue
                }
                let text = await TicketOcr.recognizeText(from: image)
                let parsed = TicketOcr.parseRail(text)
                if parsed.hasAnything {
                    found.append(RailImportItem(label: "图片 \(idx + 1)", parsed: parsed, text: text))
                } else {
                    failed += 1
                }
            } catch {
                failed += 1
                lastError = error.localizedDescription
            }
        }
        importing = false
        importStatus = ""
        finishImport(found: found, failed: failed, error: lastError)
    }

    private func handlePdfs(_ urls: [URL]) async {
        if urls.isEmpty || importing { return }
        importing = true
        var found: [RailImportItem] = []
        var failed = 0
        var lastError: String?
        for (idx, url) in urls.enumerated() {
            let name = url.lastPathComponent.isEmpty ? "PDF \(idx + 1)" : url.lastPathComponent
            importStatus = "正在解析 \(idx + 1)/\(urls.count)：\(name)"
            if let parsed = await TicketOcr.importPdf(url), parsed.hasAnything {
                found.append(RailImportItem(label: name, parsed: parsed, text: ""))
            } else {
                failed += 1
            }
        }
        importing = false
        importStatus = ""
        finishImport(found: found, failed: failed, error: lastError)
    }

    private func pasteText() {
        guard let text = UIPasteboard.general.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showNote("剪贴板里没有文本")
            return
        }
        guard let p = TicketTextParse.parsePasteText(text), p.hasAnything else {
            showNote("剪贴板里没有识别到车票信息")
            return
        }
        fillFromParsed(p, onlyBlank: true)
        showNote("已从剪贴板补全空白字段")
    }

    private func exportCsv() {
        let items = importItems
        if items.isEmpty { return }
        var sb = "\u{FEFF}"
        sb += "来源,车次,出发站,到达站,日期,开车时间,车厢,座位,席别,票价,姓名,证件号,检票口,票号,取票机号\n"
        func cell(_ v: String?) -> String {
            "\"" + (v ?? "").replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        for item in items {
            let p = item.parsed
            let row: [String?] = [item.label, p.trainNo, p.startStation, p.endStation, p.date, p.time,
                                  p.carriageNo, p.seatNo, p.seatClass, p.price, p.name, p.identity,
                                  p.checkinRoom, p.ticketNo, p.ticketMachineId]
            sb += row.map { cell($0) }.joined(separator: ",") + "\n"
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd_HHmmss"
        let stamp = f.string(from: Date())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("火车票识别结果_\(stamp).csv")
        do {
            try sb.write(to: url, atomically: true, encoding: .utf8)
            JddSystem.presentShare([url])
        } catch {
            showNote("CSV 导出失败")
        }
    }

    private func marksRow(_ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("优惠标识")
                .font(JddFont.caption)
                .kerning(0.8)
                .foregroundColor(c.text3)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 36, maximum: 60), spacing: 6, alignment: .leading)],
                alignment: .leading,
                spacing: 6
            ) {
                ForEach(Self.markOptions, id: \.self) { mark in
                    JddChip(text: mark, active: marks.contains(mark)) {
                        if marks.contains(mark) { marks.remove(mark) } else { marks.insert(mark) }
                    }
                }
            }
        }
    }

    // MARK: - 回填与提交

    private var serial: String {
        if let editing { return String(editing.id.prefix(13)) }
        return "新建 · 保存后生成"
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let r = editing else {
            values["date"] = WsDate.today()
            values["seatClass"] = "二等座"
            values["berth"] = "—"
            style = "blue"
            return
        }
        let seatParts = Self.splitSeat(r.seat)
        values.raw = [
            "ticketNo": r.ticketNo ?? "", "gate": r.gate ?? "",
            "from": r.from ?? "", "to": r.to ?? "",
            "train": r.train ?? "", "seatClass": r.seatClass ?? "二等座",
            "date": r.date ?? WsDate.today(), "dep": r.dep ?? "", "arr": r.arr ?? "",
            "price": Self.numberText(r.price), "carriage": r.carriage ?? "",
            "seat": seatParts.0, "berth": seatParts.1.isEmpty ? (r.seatPosition ?? "—") : seatParts.1,
            "name": r.name ?? "", "idNo": r.idNo ?? "",
            "note1": r.note1 ?? "", "note": r.note ?? "",
            "machineNo": r.machineNo ?? "", "km": Self.numberText(r.km),
            "depPf": r.depPlatform ?? "", "arrPf": r.arrPlatform ?? "",
            "punct": r.punctuality ?? "", "dev": Self.numberText(r.deviation),
            "bureau": r.bureau ?? "", "fleet": r.fleet ?? "", "emu": r.emu ?? "",
            "model": r.model ?? "", "acmfr": r.acmfr ?? "", "owner": r.owner ?? "",
        ]
        style = Self.styles.contains { $0.0 == r.faceStyle } ? (r.faceStyle ?? "blue") : "blue"
        marks = Set((r.marks ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }

    private var draft: TicketRecord {
        var r = TicketRecord()
        r.id = editing?.id ?? "preview"
        r.sv = 2
        r.kind = "火车"
        r.mode = "train"
        r.date = values.text("date")
        r.dep = values.text("dep")
        r.arr = values.text("arr")
        r.price = values.double("price")
        r.train = values.text("train")
        r.from = values.text("from")
        r.to = values.text("to")
        r.seatClass = values.text("seatClass")
        r.carriage = values.text("carriage")
        r.seat = values.text("seat")
        let berth = values.text("berth")
        r.seatPosition = (berth == nil || berth == "—") ? nil : berth
        r.name = values.text("name")
        r.idNo = values.text("idNo")
        r.ticketNo = values.text("ticketNo")
        r.gate = values.text("gate")
        r.note = values.text("note")
        r.note1 = values.text("note1")
        r.bureau = values.text("bureau")
        r.owner = values.text("owner")
        r.model = values.text("model")
        r.machineNo = values.text("machineNo")
        r.marks = marks.isEmpty ? nil : marks.sorted().joined(separator: ",")
        r.km = values.double("km")
        r.depPlatform = values.text("depPf")
        r.arrPlatform = values.text("arrPf")
        r.punctuality = values.text("punct")
        r.deviation = values.double("dev")
        r.emu = values.text("emu")
        r.acmfr = values.text("acmfr")
        r.fleet = values.text("fleet")
        r.faceStyle = style
        return r
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        error = nil
        // 保存不做阻塞校验（与 5.5 一致）
        _ = await WorkshopSave.commit(draft, original: editing, to: app)
        saving = false
        dismiss()
    }

    // MARK: - 工具

    private static func numberText(_ value: Double?) -> String {
        guard let value else { return "" }
        if value == value.rounded() { return String(Int(value)) }
        return String(value)
    }

    /// 5.5 的 splitSeat：「12A 上铺」拆成座位与铺位。
    private static func splitSeat(_ raw: String?) -> (String, String) {
        let text = (raw ?? "").trimmingCharacters(in: .whitespaces)
        for berth in ["上铺", "中铺", "下铺"] where text.hasSuffix(berth) {
            let seat = String(text.dropLast(berth.count)).trimmingCharacters(in: .whitespaces)
            return (seat, berth)
        }
        return (text, "")
    }
}

/// 多张识别结果列表：逐张填入或导出 CSV。
private struct RailImportSheet: View {
    let items: [RailImportItem]
    let onPick: (TicketTextParse.ParsedTicket) -> Void
    let onExportCSV: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 10) {
                    Text("共识别 \(items.count) 张，点击「填入」覆盖当前表单；可先导出 CSV 留存。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(items) { item in
                        let p = item.parsed
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Text(item.label)
                                    .font(JddFont.cardTitle)
                                    .foregroundColor(c.text)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                Button("填入") { onPick(p) }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 12)
                                    .frame(height: 30)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(c.blueDeep))
                            }
                            Text("\(p.trainNo ?? "—") · \(p.startStation ?? "—") → \(p.endStation ?? "—")")
                                .font(JddFont.bodySm)
                                .foregroundColor(c.text2)
                            HStack(spacing: 10) {
                                Text(p.date ?? "—")
                                Text(p.time ?? "—")
                                if let sc = p.seatClass { Text(sc) }
                                if let price = p.price { Text("¥\(price)") }
                            }
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
                        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))
                    }
                }
                .padding(16)
            }
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("识别结果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { onClose() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("导出 CSV") { onExportCSV() }
                }
            }
        }
    }
}
