import SwiftUI

/// S09-3 交通票据工坊：票种（公交 / 地铁 / 出租 / 客运 / 船）决定 01 段字段，
/// 02 段为入册信息，03 段为票种细节。样式与字段照 `TransitWorkshopScreen.kt` 搬运。
struct TransitWorkshopView: View {

    var editing: TicketRecord?

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var values = WsValues()
    @State private var kindLabel = "公交"
    @State private var style = ""
    @State private var error: String?
    @State private var saving = false
    @State private var loaded = false

    private struct Mode {
        let label: String
        let mode: String
        let styles: [(String, String)]
        let fields: [WsField]
        let required: [String]
        let hint: String
    }

    private static let modes: [Mode] = [
        Mode(label: "公交", mode: "bus", styles: [
            ("", "经典"), ("b1", "热敏条"), ("b2", "打孔票"), ("b3", "通关卡"), ("b4", "扫码票"),
        ], fields: [
            WsField("city", "城市", placeholder: "如 杭州", required: true),
            WsField("line", "线路号", placeholder: "如 12路 / BRT1 / 夜3", required: true),
            WsField("from", "起点站", placeholder: "如 火车站东广场", required: true),
            WsField("to", "终点站", placeholder: "如 汽车南站", required: true),
            WsField("date", "乘车日期", kind: .date),
            WsField("time", "乘车时间", placeholder: "08:12", kind: .time),
            WsField("price", "票价（元）", placeholder: "2", mono: true, kind: .number),
        ], required: ["city", "line", "from", "to"],
           hint: "城市 + 线路 + 起点与终点四项齐全才能入册，缺一项会在提交时被拦下。"),

        Mode(label: "地铁", mode: "metro", styles: [
            ("", "经典"), ("m1", "单程票"), ("m2", "闸机证"), ("m3", "通卡"), ("m4", "通票"),
        ], fields: [
            WsField("city", "城市", placeholder: "如 上海", required: true),
            WsField("line", "线路", placeholder: "如 1号线", required: true),
            WsField("from", "进站车站", placeholder: "如 人民广场", required: true),
            WsField("to", "出站车站", placeholder: "如 陆家嘴", required: true),
            WsField("date", "乘车日期", kind: .date),
            WsField("time", "乘车时间", placeholder: "08:12", kind: .time),
            WsField("price", "票价（元）", placeholder: "4", mono: true, kind: .number),
        ], required: ["city", "line", "from", "to"],
           hint: "城市 + 线路 + 起点与终点四项齐全才能入册，缺一项会在提交时被拦下。"),

        Mode(label: "出租车", mode: "taxi", styles: [
            ("", "经典"), ("t1", "发票条"), ("t2", "行程单"), ("t3", "灯牌"), ("t4", "小票"),
        ], fields: [
            WsField("city", "城市", placeholder: "如 上海"),
            WsField("from", "上车地点", placeholder: "如 虹桥机场 T2", required: true),
            WsField("to", "下车地点", placeholder: "如 南京西路 88 号", required: true),
            WsField("date", "乘车日期", kind: .date),
            WsField("time", "上车时间", placeholder: "09:05", kind: .time),
            WsField("price", "金额（元）", placeholder: "48.5", mono: true, kind: .number),
            WsField("receipt", "发票号", placeholder: "选填"),
        ], required: ["from", "to"],
           hint: "出租车只需上车地点与下车地点，发票号选填。"),

        Mode(label: "客运", mode: "coach", styles: [
            ("", "经典"), ("c1", "班车票"), ("c2", "极简卡"), ("c3", "复写票"), ("c4", "快巴票"),
        ], fields: [
            WsField("city", "城市", placeholder: "如 南京", required: true),
            WsField("line", "班次", placeholder: "如 K102"),
            WsField("from", "起点站", placeholder: "如 南京汽车客运站", required: true),
            WsField("to", "终点站", placeholder: "如 杭州汽车东站", required: true),
            WsField("date", "乘车日期", kind: .date),
            WsField("time", "发车时间", placeholder: "07:30", kind: .time),
            WsField("price", "票价（元）", placeholder: "88", mono: true, kind: .number),
            WsField("seat", "座位号", placeholder: "如 12号座（选填）"),
        ], required: ["city", "line", "from", "to"],
           hint: "城市 + 线路 + 起点与终点四项齐全才能入册，缺一项会在提交时被拦下。"),

        Mode(label: "船", mode: "ferry", styles: [
            ("", "经典"), ("s1", "横版票"), ("s2", "红头票"), ("s3", "房卡"), ("s4", "线稿票"),
        ], fields: [
            WsField("ship", "船名", placeholder: "如 渤海明珠", required: true),
            WsField("line", "航次", placeholder: "如 0327 航次"),
            WsField("from", "出发港", placeholder: "如 大连港客运站", required: true),
            WsField("to", "到达港", placeholder: "如 烟台港客运站", required: true),
            WsField("date", "乘船日期", kind: .date),
            WsField("time", "开船时间", placeholder: "20:30", kind: .time),
            WsField("price", "票价（元）", placeholder: "180", mono: true, kind: .number),
            WsField("seat", "舱位 / 铺位", placeholder: "如 二等B · 12 号铺"),
        ], required: ["ship", "from", "to"],
           hint: "船票需填船名与出发 / 到达港；舱位铺位印在票面右下。"),
    ]

    private static let detailFields: [WsField] = [
        WsField("arrTime", "到达时间", placeholder: "08:30", kind: .time),
        WsField("km", "里程（km）", mono: true, kind: .number),
        WsField("plate", "车牌号", placeholder: "如 京A·12345"),
        WsField("vehicleNo", "车辆编号", placeholder: "如 客二-0837"),
        WsField("model", "车型 / 品牌", placeholder: "如 比亚迪 K8"),
        WsField("arrival", "到站情况", kind: .options(["准点", "早到", "晚到"])),
        WsField("dev", "偏差（分钟）", placeholder: "+2 / -1", mono: true),
        WsField("via", "经由线路", placeholder: "如 经停 复兴门"),
        WsField("note", "备注补充", placeholder: "如 与同事同行", full: true),
    ]

    private var mode: Mode {
        Self.modes.first { $0.label == kindLabel } ?? Self.modes[0]
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        WorkshopScaffold(
            title: "交通票据工坊",
            preview: draft,
            serial: editing?.ticketNo ?? "待生成",
            editing: editing != nil,
            error: error,
            onBack: { dismiss() },
            onSave: { Task { await save() } },
            params: {
                WsStyleChips(title: "票面模板", options: mode.styles, selection: $style)
            },
            form: {
                WsSegmented(labels: Self.modes.map { $0.label }, selected: $kindLabel)
                    .padding(.horizontal, 16)
                    .onChange(of: kindLabel) { _ in
                        style = mode.styles[0].0
                        error = nil
                    }

                sectionCard("01", "票面内容", fields: mode.fields, c: c) {
                    Text(mode.hint)
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }

                sectionCard("02", "票种细节", fields: Self.detailFields, c: c) {
                    Text("里程与到站情况进账本统计；车牌、车辆编号只上票面细节。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }
            }
        )
        .onAppear(perform: load)
    }

    private func sectionCard<Footer: View>(
        _ index: String,
        _ title: String,
        fields: [WsField],
        c: JddPalette,
        @ViewBuilder footer: () -> Footer
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                JddSectionHead(title: index)
                Text(title)
                    .font(JddFont.caption)
                    .kerning(1.2)
                    .foregroundColor(c.text3)
                Spacer(minLength: 0)
            }
            WsFieldGrid(fields: fields, values: $values)
            footer()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
        .padding(.horizontal, 16)
    }

    // MARK: - 回填 / 提交

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let r = editing else {
            values["date"] = WsDate.today()
            // 公交 / 地铁 / 客运默认给个常见城市，减少空表单
            return
        }
        kindLabel = Self.modes.first { $0.label == r.kind }?.label
            ?? Self.modes.first { $0.mode == r.mode }?.label
            ?? "公交"
        values.raw = [
            "city": r.city ?? "", "line": Self.stripKindPrefix(r.train, ship: r.ship),
            "ship": r.ship ?? "", "from": r.from ?? "", "to": r.to ?? "",
            "date": r.date ?? WsDate.today(), "time": r.dep ?? "",
            "price": Self.numberText(r.price), "seat": r.seat ?? "",
            "receipt": r.invoiceNo ?? "", "ticketNo": r.ticketNo ?? "",
            "arrTime": r.arr ?? "", "km": Self.numberText(r.km), "plate": r.plate ?? "",
            "vehicleNo": r.vehicleNo ?? "", "model": r.model ?? "",
            "arrival": r.status ?? "", "dev": Self.numberText(r.deviation),
            "via": r.via ?? "", "note": r.note ?? "",
        ]
        style = mode.styles.contains { $0.0 == r.faceStyle } ? (r.faceStyle ?? "") : mode.styles[0].0
    }

    private var draft: TicketRecord {
        var r = TicketRecord()
        r.id = editing?.id ?? "preview"
        r.sv = 2
        r.kind = mode.label
        r.mode = mode.mode
        // 只提交当前票种适用的字段（切走再切回时输入仍在共用状态里）
        let allowed = Set(mode.fields.map { $0.key })
        func text(_ key: String) -> String? { allowed.contains(key) ? values.text(key) : nil }
        r.train = text("line")
        r.ship = text("ship")
        r.city = text("city")
        r.from = text("from")
        r.to = text("to")
        r.date = text("date")
        r.dep = text("time")
        r.price = allowed.contains("price") ? values.double("price") : nil
        r.seat = text("seat")
        r.invoiceNo = text("receipt")
        r.ticketNo = values.text("ticketNo")
        r.arr = values.text("arrTime")
        r.km = values.double("km")
        r.model = values.text("model")
        r.status = values.text("arrival")
        r.deviation = values.double("dev")
        r.via = values.text("via")
        r.note = values.text("note")
        r.plate = values.text("plate")
        r.vehicleNo = values.text("vehicleNo")
        r.faceStyle = style
        return r
    }

    private func save() async {
        guard !saving else { return }
        for key in mode.required where values.text(key) == nil {
            error = "\(mode.fields.first { $0.key == key }?.label ?? key) 未填"
            return
        }
        error = nil
        saving = true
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

    /// 5.5 回填时去掉「公交 / 地铁 / 客运…」前缀，以及船名重复的段。
    private static func stripKindPrefix(_ train: String?, ship: String?) -> String {
        var v = train ?? ""
        for prefix in ["公交", "地铁", "客运", "出租车", "长途"] {
            if v.hasPrefix(prefix + " ") { v = String(v.dropFirst(prefix.count + 1)) }
            if v.hasPrefix(prefix) { v = String(v.dropFirst(prefix.count)) }
        }
        let name = (ship ?? "").trimmingCharacters(in: .whitespaces)
        if !name.isEmpty && v.hasPrefix(name + " ") { v = String(v.dropFirst(name.count + 1)) }
        return v.trimmingCharacters(in: .whitespaces)
    }
}
