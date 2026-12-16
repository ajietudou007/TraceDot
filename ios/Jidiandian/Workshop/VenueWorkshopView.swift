import PhotosUI
import SwiftUI
import UIKit

/// S09-4 影演票据工坊：电影 / 景区 / 演唱会三种票面。
/// 字段、必填规则、模板候选与海报匹配（OMDb + AI 译名）照 `VenueWorkshopScreen.kt` 搬运。
struct VenueWorkshopView: View {

    var editing: TicketRecord?

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var values = WsValues()
    @State private var kindLabel = "电影"
    @State private var style = "s1"
    @State private var error: String?
    @State private var saving = false
    @State private var loaded = false
    @State private var posterUrl: String?
    @State private var poster: UIImage?
    @State private var posterBusy = false
    @State private var posterNote: String?
    @State private var posterGen = 0
    @State private var posterItem: PhotosPickerItem?

    private struct Kind {
        let label: String
        let mode: String
        let defaultStyle: String
        let styles: [(String, String)]
        let fields: [WsField]
        let details: [WsField]
        let required: [String]
    }

    private static let kinds: [Kind] = [
        Kind(label: "电影", mode: "movie", defaultStyle: "s1", styles: [
            ("", "经典"), ("f1", "票根"), ("f2", "数字票"), ("f3", "邀请函"), ("f4", "场记票"),
            ("s1", "幸福蓝海"), ("s2", "猫眼·CGV"), ("s3", "中影"), ("s4", "万达"), ("s5", "淘票票"),
        ], fields: [
            WsField("title", "影片名", placeholder: "如 长安三万里", required: true, full: true),
            WsField("cinema", "影院", placeholder: "如 万达影城（五角场店）", required: true, full: true),
            WsField("city", "观影城市", placeholder: "如 上海", required: true),
            WsField("hall", "影厅", placeholder: "如 IMAX 3号厅"),
            WsField("date", "观影日期", kind: .date),
            WsField("time", "开场时间", placeholder: "19:30", kind: .time),
            WsField("seat", "座位", placeholder: "如 8排12座"),
            WsField("price", "票价（元）", placeholder: "如 45", mono: true, kind: .number),
        ], details: [
            WsField("ticketCode", "取票码 / 换票码", placeholder: "如 88564321"),
            WsField("format", "放映版本", kind: .options(["2D", "3D", "IMAX", "杜比影院", "CINITY"])),
            WsField("language", "语言版本", placeholder: "如 国语 / 中文字幕"),
            WsField("ticketNo", "票号 · 信息码", placeholder: "如 0213 8876 4512", mono: true),
            WsField("serviceFee", "服务费（元）", mono: true, kind: .number),
            WsField("venueFee", "影厅服务费（元）", mono: true, kind: .number),
            WsField("saleTime", "售票时间", placeholder: "如 2026-11-08 14:28"),
            WsField("staffNo", "工号", placeholder: "如 0427", mono: true),
            WsField("channel", "购票渠道", placeholder: "如 猫眼 / 淘票票 / 影院会员"),
            WsField("orderNo", "订单号", placeholder: "如 202610160088", mono: true),
            WsField("note", "备注补充", placeholder: "追加到记录备注", full: true),
        ], required: ["title", "cinema", "city"]),

        Kind(label: "景区", mode: "scenic", defaultStyle: "j1", styles: [
            ("", "经典"), ("j1", "雅笺"), ("j2", "卡票"), ("j3", "长卷"), ("j4", "明信片"),
        ], fields: [
            WsField("title", "景区名称", placeholder: "如 西湖、故宫", required: true, full: true),
            WsField("city", "所在城市", placeholder: "如 杭州", required: true),
            WsField("district", "所在区县", placeholder: "如 西湖区", required: true),
            WsField("entrance", "入口 / 游客中心", placeholder: "如 南门"),
            WsField("date", "游览日期", kind: .date),
            WsField("price", "票价（元）", placeholder: "如 418", mono: true, kind: .number),
            WsField("count", "人数", placeholder: "如 2", kind: .number),
        ], details: [
            WsField("ticketType", "票种", kind: .options(["成人票", "学生票", "老人票", "儿童票", "优待票"])),
            WsField("entrySlot", "入园时段", placeholder: "如 09:00-11:00 入园"),
            WsField("entryCode", "入园凭证", placeholder: "如 入园码 7721 / 刷身份证"),
            WsField("validity", "有效期", placeholder: "如 使用日起 3 天内有效"),
            WsField("refundRule", "退改规则", kind: .options(["随时退", "条件退", "不可退"])),
            WsField("inclusions", "联票含项", placeholder: "如 含观光车、索道"),
            WsField("orderNo", "订单号", placeholder: "如 202610160088", mono: true),
            WsField("note", "备注补充", placeholder: "追加到记录备注", full: true),
        ], required: ["title", "city", "district"]),

        Kind(label: "演唱会", mode: "concert", defaultStyle: "g1", styles: [
            ("", "经典"), ("g1", "星河"), ("g2", "海报"), ("g3", "腕带"), ("g4", "后台证"),
        ], fields: [
            WsField("title", "演出名称", placeholder: "如 嘉年华世界巡回演唱会", required: true, full: true),
            WsField("venue", "场馆", placeholder: "如 国家体育场（鸟巢）", required: true, full: true),
            WsField("city", "演出城市", placeholder: "如 北京", required: true),
            WsField("date", "演出日期", kind: .date),
            WsField("time", "开场时间", placeholder: "19:30", kind: .time),
            WsField("zone", "区域", placeholder: "如 内场 A区"),
            WsField("seat", "座位", placeholder: "如 12排36座（选填）"),
            WsField("price", "票价（元）", placeholder: "如 1280", mono: true, kind: .number),
        ], details: [
            WsField("tier", "票档", placeholder: "如 内场 VIP / 看台 A 区"),
            WsField("ticketFormat", "票品形式", kind: .options(["电子票", "纸质票", "电子票转纸质"])),
            WsField("ticketCode", "检票码", placeholder: "如 8842-1190"),
            WsField("attendee", "实名观演人", placeholder: "如 张三 · 3101**********1234"),
            WsField("gate", "入场口", placeholder: "如 A 口 / 16 号闸机"),
            WsField("session", "巡演场次", placeholder: "如 巡演第 3 站 · 第 2 场"),
            WsField("orderNo", "订单号", placeholder: "如 202610160088", mono: true),
            WsField("note", "备注补充", placeholder: "追加到记录备注", full: true),
        ], required: ["title", "venue", "city"]),
    ]

    private var kind: Kind {
        Self.kinds.first { $0.label == kindLabel } ?? Self.kinds[0]
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        WorkshopScaffold(
            title: "影演票据工坊",
            preview: draft,
            serial: editing?.ticketNo ?? "待生成",
            editing: editing != nil,
            error: error,
            onBack: { dismiss() },
            onSave: { Task { await save() } },
            params: {
                WsStyleChips(title: "票面模板", options: kind.styles, selection: $style)
            },
            form: {
                WsSegmented(labels: Self.kinds.map { $0.label }, selected: $kindLabel)
                    .padding(.horizontal, 16)
                    .onChange(of: kindLabel) { _ in
                        style = kind.defaultStyle
                        error = nil
                    }

                card("01", "票面内容", fields: kind.fields, c: c) {
                    Text("电影要填影片名 / 影院 / 城市；景区要填名称 / 城市 / 区县；演出要填名称 / 场馆 / 城市。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }

                card("02", "票据细节", fields: kind.details, c: c) {
                    Text("这些字段只上票面细节，不参与筛选；备注会追加到记录备注。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }

                posterBox(c)
            }
        )
        .onAppear(perform: load)
        .onChange(of: posterItem) { item in
            guard let item else { return }
            posterItem = nil
            loadLocalPoster(item)
        }
        .onChange(of: kindLabel) { _ in
            // 切到非电影票类时保留海报但不自动匹配
        }
    }

    // MARK: - 票面海报

    @ViewBuilder
    private func posterBox(_ c: JddPalette) -> some View {
        let isMovie = kindLabel == "电影"
        let hasTitle = values.text("title") != nil
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.line2.opacity(0.45))
                    if let poster {
                        Image(uiImage: poster)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 62, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: JddRadius.r3))
                    } else if posterBusy {
                        ProgressView()
                            .tint(c.blue)
                    } else {
                        Text("暂无图片")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }
                }
                .frame(width: 62, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: JddRadius.r3))

                VStack(alignment: .leading, spacing: 4) {
                    Text("票面海报")
                        .font(JddFont.cardTitle)
                        .foregroundColor(c.text)
                    Text(posterNote ?? (isMovie
                         ? "填写影片名后联网匹配海报（OMDb，中文片名会先转英文），也可上传本地图片。"
                         : "暂不支持联网获取，请上传本地图片。"))
                        .font(JddFont.bodySm)
                        .foregroundColor(posterNote != nil ? c.blue : c.text3)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                if isMovie && hasTitle {
                    posterButton(posterBusy ? "匹配中…" : "自动填充海报", primary: true, c: c) {
                        if !posterBusy { fetchPoster() }
                    }
                }
                PhotosPicker(selection: $posterItem, matching: .images) {
                    posterLabel("上传本地图片", primary: false, c: c)
                }
                .buttonStyle(.plain)
                posterButton("清除", primary: false, c: c) {
                    posterGen += 1
                    posterBusy = false
                    poster = nil
                    posterUrl = nil
                    posterNote = "已清除海报"
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
        .padding(.horizontal, 16)
    }

    private func posterLabel(_ title: String, primary: Bool, c: JddPalette) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(primary ? .white : c.text)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 9).fill(primary ? c.blueDeep : c.bg))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(primary ? c.blue : c.line, lineWidth: 1))
    }

    private func posterButton(_ title: String, primary: Bool, c: JddPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            posterLabel(title, primary: primary, c: c)
        }
        .buttonStyle(.plain)
    }

    private func fetchPoster() {
        guard let raw = values.text("title") else {
            posterNote = "先填写影片名，再自动匹配海报"
            return
        }
        posterGen += 1
        let gen = posterGen
        posterBusy = true
        posterNote = "正在联网匹配…"
        poster = nil
        posterUrl = nil
        let title = raw
        Task {
            let data = await MoviePoster.fetchPosterData(raw: title) { query in
                await AiClient.titleKeyword(query)
            }
            if gen != posterGen { return }
            posterBusy = false
            if let data, let image = UIImage(data: data) {
                poster = image
                posterUrl = MoviePoster.toDataUrl(image)
                posterNote = "已匹配到电影海报，可继续手动覆盖"
            } else {
                posterNote = "未匹配到海报，可手动上传或检查网络"
            }
        }
    }

    private func loadLocalPoster(_ item: PhotosPickerItem) {
        posterGen += 1
        let gen = posterGen
        posterBusy = true
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            if gen != posterGen { return }
            posterBusy = false
            guard let data, let image = UIImage(data: data) else {
                posterNote = "无法读取这张图片"
                return
            }
            // 后台按目标长边 900 降采样，避免整幅原图占内存
            let scaled = Self.downscale(image, maxSide: 900)
            poster = scaled
            posterUrl = MoviePoster.toDataUrl(scaled)
            posterNote = "已载入本地图片"
        }
    }

    private static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let w = image.size.width
        let h = image.size.height
        let longest = max(w, h)
        guard longest > maxSide, longest > 0 else { return image }
        let scale = maxSide / longest
        let target = CGSize(width: max(1, w * scale), height: max(1, h * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    private func card<Footer: View>(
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
            kindLabel = "电影"
            style = "s1"
            values["date"] = WsDate.today()
            posterUrl = nil
            poster = nil
            posterNote = nil
            return
        }
        posterUrl = r.poster
        poster = MoviePoster.decode(r.poster)
        kindLabel = Self.kinds.first { $0.label == r.kind }?.label
            ?? Self.kinds.first { $0.mode == r.mode }?.label
            ?? "电影"
        values.raw = [
            "title": r.title ?? "", "cinema": r.cinema ?? "", "venue": r.venue ?? "",
            "city": r.city ?? "", "district": r.district ?? "", "hall": r.hall ?? "",
            "zone": r.zone ?? "", "entrance": r.entrance ?? "", "date": r.date ?? WsDate.today(),
            "time": r.dep ?? "", "seat": r.seat ?? "", "count": r.count.map { String($0) } ?? "",
            "price": Self.numberText(r.price), "ticketCode": r.ticketCode ?? "",
            "format": r.format ?? "", "language": r.language ?? "", "ticketNo": r.ticketNo ?? "",
            "serviceFee": Self.numberText(r.serviceFee), "venueFee": Self.numberText(r.venueFee),
            "saleTime": r.saleTime ?? "", "staffNo": r.staffNo ?? "", "channel": r.channel ?? "",
            "orderNo": r.orderNo ?? "", "note": r.note ?? "", "ticketType": r.ticketType ?? "",
            "entrySlot": r.entrySlot ?? "", "entryCode": r.entryCode ?? "",
            "validity": r.validity ?? "", "refundRule": r.refundRule ?? "",
            "inclusions": r.inclusions ?? "", "tier": r.tier ?? "",
            "ticketFormat": r.ticketFormat ?? "", "attendee": r.attendee ?? "",
            "gate": r.gate ?? "", "session": r.session ?? "",
        ]
        style = kind.styles.contains { $0.0 == r.faceStyle } ? (r.faceStyle ?? kind.defaultStyle) : kind.defaultStyle
    }

    private var draft: TicketRecord {
        var r = TicketRecord()
        r.id = editing?.id ?? "preview"
        r.sv = 2
        r.kind = kind.label
        r.mode = kind.mode
        // 只提交当前票类适用的字段
        let allowed = Set((kind.fields + kind.details).map { $0.key })
        func s(_ key: String) -> String? { allowed.contains(key) ? values.text(key) : nil }
        func d(_ key: String) -> Double? { allowed.contains(key) ? values.double(key) : nil }
        func n(_ key: String) -> Int? { allowed.contains(key) ? values.int(key) : nil }
        r.title = s("title")
        r.cinema = s("cinema")
        r.venue = s("venue")
        r.city = s("city")
        r.district = s("district")
        r.hall = s("hall")
        r.zone = s("zone")
        r.entrance = s("entrance")
        r.date = s("date")
        r.dep = s("time")
        r.seat = s("seat")
        r.count = n("count")
        r.price = d("price")
        r.ticketCode = s("ticketCode")
        r.format = s("format")
        r.language = s("language")
        r.ticketNo = s("ticketNo")
        r.serviceFee = d("serviceFee")
        r.venueFee = d("venueFee")
        r.saleTime = s("saleTime")
        r.staffNo = s("staffNo")
        r.channel = s("channel")
        r.orderNo = s("orderNo")
        r.note = s("note")
        r.ticketType = s("ticketType")
        r.entrySlot = s("entrySlot")
        r.entryCode = s("entryCode")
        r.validity = s("validity")
        r.refundRule = s("refundRule")
        r.inclusions = s("inclusions")
        r.tier = s("tier")
        r.ticketFormat = s("ticketFormat")
        r.attendee = s("attendee")
        r.gate = s("gate")
        r.session = s("session")
        if let url = posterUrl, url.count <= 800_000 { r.poster = url }
        r.faceStyle = style
        return r
    }

    private func save() async {
        guard !saving else { return }
        for key in kind.required where values.text(key) == nil {
            error = "\(kind.fields.first { $0.key == key }?.label ?? key) 未填"
            return
        }
        error = nil
        saving = true
        _ = await WorkshopSave.commit(draft, original: editing, to: app)
        saving = false
        dismiss()
    }

    private static func numberText(_ value: Double?) -> String {
        guard let value else { return "" }
        if value == value.rounded() { return String(Int(value)) }
        return String(value)
    }
}
