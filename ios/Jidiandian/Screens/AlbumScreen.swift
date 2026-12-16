import SwiftUI

/// S10 珍藏册：账本 → 本月封面流 → 按类别翻阅 → 月份分组票根行。
struct AlbumScreen: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme

    @State private var filter = AlbumFilter()
    @State private var showClear = false
    @State private var coverIndex = 1
    @State private var kmInfo: KmInfo?
    @State private var showImages = false
    @State private var sampleNote: String?
    @State private var importProgress: (Int, Int)?
    @StateObject private var derived = AlbumDerived()

    private var records: [TicketRecord] { app.records }

    private var snapshot: AlbumDerived.Snapshot {
        derived.snapshot(records: records, filter: filter, rev: app.tickets.revision)
    }

    private var filtered: [TicketRecord] { snapshot.filtered }

    private var scoped: [TicketRecord] { snapshot.scoped }

    private var ledger: AlbumLedger { snapshot.ledger }

    private var month: [TicketRecord] { snapshot.month }

    private var groups: [MonthGroup] { snapshot.groups }

    private var yearLabel: String { snapshot.yearLabel }

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header
                ledgerCard.padding(.horizontal, 16).padding(.top, 2)
                coverSection
                categorySection
                monthSections
                if filtered.isEmpty { emptyState }
                footer
            }
            .padding(.bottom, JddSpace.contentBottom)
        }
        .scrollIndicators(.hidden)
        .background(JddPageBackground(scheme: scheme))
        .confirmationDialog("清除全部票根？", isPresented: $showClear, titleVisibility: .visible) {
            Button("清除 \(records.count) 张票根", role: .destructive) {
                app.tickets.clear()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("地图与年度报告会同步清空，计划不受影响。")
        }
        .sheet(item: $kmInfo) { info in
            KmSheetView(info: info)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showImages) {
            TicketImagesSheet()
        }
        .alert("导入示例票根", isPresented: Binding(
            get: { sampleNote != nil },
            set: { if !$0 { sampleNote = nil } }
        )) {
            Button("好", role: .cancel) { sampleNote = nil }
        } message: {
            Text(sampleNote ?? "")
        }
    }

    // MARK: - 页头

    private var header: some View {
        let c = JddPalette.of(scheme)
        return HStack(alignment: .top, spacing: 8) {
            JddPageHeader(
                title: "珍藏册",
                subtitle: "\(yearLabel) 年 · \(scoped.count) 张票根 · \(ledger.cities) 座城市"
            )
            HStack(spacing: 7) {
                JddIconButton(icon: JddIcon.download, desc: "一键导出全部票根图片", tint: c.blue) {
                    if !records.isEmpty { showImages = true }
                }
                JddIconButton(icon: JddIcon.distance, desc: "一键计算里程", tint: c.blue) {
                    let info = buildKm(records)
                    kmInfo = info.info
                    if !info.updates.isEmpty { app.applyEstimates(info.updates) }
                }
                JddIconButton(icon: JddIcon.trash, desc: "清除全部票根", tint: c.danger) {
                    if !records.isEmpty { showClear = true }
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    // MARK: - 账本

    private var ledgerCard: some View {
        let c = JddPalette.of(scheme)
        return VStack(spacing: 0) {
            LinearGradient(
                colors: [c.blueDeep, c.blue, c.orange],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 2)
            .opacity(0.6)

            HStack(spacing: 0) {
                ledgerCell("\(ledger.total)", unit: "张", label: "票根")
                ledgerCell("\(ledger.cities)", unit: "城", label: "抵达", divider: true)
                ledgerCell(fmtInt(ledger.km), unit: "公里", label: "里程", divider: true)
                ledgerCell("¥\(fmtInt(ledger.spend))", unit: "", label: "票面合计", divider: true)
            }
            .padding(.horizontal, 4)
            .padding(.top, 15)
            .padding(.bottom, 14)
        }
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.bg))
        // 顶部 2pt 彩色线要裁进圆角卡片内，不能溢出圆角矩形范围
        .clipShape(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line, lineWidth: 1)
        )
        .jddShadow(6, scheme: scheme)
    }

    private func ledgerCell(_ value: String, unit: String, label: String, divider: Bool = false) -> some View {
        let c = JddPalette.of(scheme)
        return HStack(spacing: 0) {
            if divider {
                Rectangle().fill(c.line2).frame(width: 1).padding(.vertical, 4)
            }
            VStack(spacing: 7) {
                HStack(alignment: .bottom, spacing: 2) {
                    Text(value)
                        .font(JddFont.value)
                        .kerning(-0.3)
                        .foregroundColor(c.text)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                            .padding(.bottom, 2)
                    }
                }
                Text(label)
                    .font(JddFont.eyebrow)
                    .kerning(1.6)
                    .foregroundColor(c.text3)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 本月新入册

    private var coverSection: some View {
        let c = JddPalette.of(scheme)
        let feat = filter.isActive ? [] : month
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                JddSectionHead(title: "本月新入册")
                Spacer()
                if feat.isEmpty {
                    JddChip(text: importProgress == nil ? "导入示例" : "导入中…") {
                        guard importProgress == nil else { return }
                        Task { @MainActor in
                            importProgress = (0, 1)
                            let added = await DataPort.importSamples(into: app.tickets) { done, total in
                                importProgress = (done, total)
                            }
                            importProgress = nil
                            sampleNote = added > 0
                                ? "已导入 \(added) 张示例票根，票面已生成。"
                                : "示例票根已经在珍藏册里了，未重复导入。"
                        }
                    }
                } else {
                    Text("全部 \(records.count) 张")
                        .font(JddFont.eyebrow)
                        .kerning(1.6)
                        .foregroundColor(c.text3)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 22)

            if feat.isEmpty {
                VStack(spacing: 7) {
                    if let importProgress {
                        ProgressView().tint(c.blue)
                        Text("正在生成票面 \(importProgress.0)/\(importProgress.1)…")
                            .font(JddFont.cardTitle)
                            .foregroundColor(c.text)
                    } else {
                        Text("本月还没有新票根入册")
                            .font(JddFont.cardTitle)
                            .kerning(0.5)
                            .foregroundColor(c.text)
                        Text("把最近的一张车票或登机牌归档进来，这里会像书架一样立起来。")
                            .font(JddFont.bodySm)
                            .multilineTextAlignment(.center)
                            .foregroundColor(c.text3)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 18)
                .padding(.vertical, 25)
                .background(RoundedRectangle(cornerRadius: 14).fill(c.card.opacity(0.8)))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(c.line3, lineWidth: 1))
                .padding(.horizontal, 22)
                .padding(.top, 12)
            } else {
                CoverFlow(
                    items: feat,
                    index: min(coverIndex, max(feat.count - 1, 0)),
                    onIndex: { coverIndex = $0 },
                    onOpen: { app.push(.ticketDetail($0)) }
                )
                .padding(.top, 12)
            }
        }
    }

    // MARK: - 按类别

    private var categorySection: some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                JddSectionHead(title: "按类别翻阅")
                Spacer()
                Text(filter.isActive ? "筛选 · \(filtered.count) 张" : "筛选")
                    .font(JddFont.eyebrow)
                    .kerning(1.6)
                    .foregroundColor(filter.isActive ? c.blueDeep : c.text3)
            }

            if filter.isActive {
                HStack {
                    Spacer()
                    Text(filterSummary(filter))
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                    JddChip(text: "重置") { filter = AlbumFilter() }
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
    }

    // MARK: - 月份分组

    @ViewBuilder
    private var monthSections: some View {
        let c = JddPalette.of(scheme)
        ForEach(groups) { group in
            HStack(spacing: 10) {
                Text(group.label)
                    .font(JddFont.groupTitle)
                    .kerning(1.4)
                    .foregroundColor(c.text2)
                Rectangle().fill(c.line).frame(height: 1)
                Text("\(group.items.count) 张")
                    .font(JddFont.eyebrow)
                    .kerning(1.6)
                    .foregroundColor(c.text3)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 9)

            ForEach(group.items.indices, id: \.self) { index in
                let r = group.items[index]
                TicketRow(record: r) { app.push(.ticketDetail(r.id)) }
                    .padding(.horizontal, 22)
                    .padding(.bottom, index == group.items.count - 1 ? 0 : 8)
            }
        }
    }

    // MARK: - 空态与页脚

    private var emptyState: some View {
        let c = JddPalette.of(scheme)
        return VStack(spacing: 6) {
            Text(records.isEmpty ? "珍藏册还是空的" : "这一类还没有票根")
                .font(JddFont.sectionTitle)
                .kerning(0.5)
                .foregroundColor(c.text2)
            Text(records.isEmpty ? "去工坊做一张，做好的票根会收进这里。" : "换一个筛选，或去工坊做一张。")
                .font(JddFont.bodySm)
                .multilineTextAlignment(.center)
                .foregroundColor(c.text3)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22)
        .padding(.vertical, 40)
    }

    private var footer: some View {
        let c = JddPalette.of(scheme)
        return Text("— 已抵达 \(ledger.cities) 座城市 · 继续收集 —")
            .font(JddFont.caption)
            .kerning(1.4)
            .foregroundColor(c.text3)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)
            .padding(.top, 26)
    }
}

// MARK: - 封面流

private struct CoverFlow: View {
    let items: [TicketRecord]
    let index: Int
    let onIndex: (Int) -> Void
    let onOpen: (String) -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var drag: CGFloat = 0

    var body: some View {
        let c = JddPalette.of(scheme)
        let cardW: CGFloat = 236
        let cardMaxH: CGFloat = 176

        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                ForEach(items.indices, id: \.self) { i in
                    let r = items[i]
                    let off = max(-3, min(3, i - index))
                    if abs(off) <= 2 {
                        CoverItem(
                            record: r,
                            off: off,
                            width: cardW,
                            maxHeight: cardMaxH,
                            onTap: {
                                if off == 0 { onOpen(r.id) } else { onIndex(i) }
                            }
                        )
                    }
                }
            }
            .frame(height: cardMaxH + 22)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) {
                if items.count > 1 {
                    arrow(JddIcon.chevronLeft) { onIndex((index - 1 + items.count) % items.count) }
                        .padding(.leading, 4)
                }
            }
            .overlay(alignment: .trailing) {
                if items.count > 1 {
                    arrow(JddIcon.chevronRight) { onIndex((index + 1) % items.count) }
                        .padding(.trailing, 4)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { drag = $0.translation.width }
                    .onEnded { _ in
                        guard items.count > 1 else { drag = 0; return }
                        if drag < -40 { onIndex((index + 1) % items.count) }
                        if drag > 40 { onIndex((index - 1 + items.count) % items.count) }
                        drag = 0
                    }
            )

            HStack(spacing: 6) {
                ForEach(0..<items.count, id: \.self) { i in
                    Capsule()
                        .fill(i == index ? JddPalette.of(scheme).orange : JddPalette.of(scheme).line)
                        .frame(width: i == index ? 16 : 5, height: 5)
                        .onTapGesture { onIndex(i) }
                }
            }
            .padding(.top, 6)
        }
    }

    private func arrow(_ system: String, action: @escaping () -> Void) -> some View {
        let c = JddPalette.of(scheme)
        return Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(c.text2)
                .frame(width: 28, height: 28)
                .background(Circle().fill(c.surface.opacity(0.94)))
                .overlay(Circle().stroke(c.line2, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .jddShadow(2, scheme: scheme)
    }
}

/// 单张封面卡：真实 5.5 票面（thumb 优先，未生成时实时渲染），
/// 位移 / 旋转 / 缩放连续动画，底边对齐并铺票面主色弥散投影（对齐安卓 CoverItem + TicketFace）。
private struct CoverItem: View {
    let record: TicketRecord
    let off: Int
    let width: CGFloat
    let maxHeight: CGFloat
    let onTap: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var image: UIImage?
    @State private var tint: Color?
    @State private var failed = false

    private var loadKey: String {
        "\(record.id)|\(record.updatedAt ?? 0)|\(record.thumb?.count ?? 0)"
    }

    var body: some View {
        let d = abs(off)
        let c = JddPalette.of(scheme)
        ZStack(alignment: .bottom) {
            if let img = image {
                let ratio = max(img.size.width, 1) / max(img.size.height, 1)
                let h = min(width / ratio, maxHeight)
                if let tint {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: tint.opacity(0.20), location: 0),
                                    .init(color: tint.opacity(0.10), location: 0.45),
                                    .init(color: tint.opacity(0), location: 1)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: width * 0.96, height: 18)
                        .offset(y: 7)
                }
                Image(uiImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: width, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                let ratio = CoverFaceMetrics.defaultAspect(record)
                let h = min(width / ratio, maxHeight)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(scheme == .dark ? c.surface2 : Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(c.line2, lineWidth: 1))
                    .overlay {
                        if failed {
                            Text("票面渲染失败")
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                        } else {
                            ProgressView().tint(c.blue).scaleEffect(0.8)
                        }
                    }
                    .frame(width: width, height: h)
            }
        }
        .frame(width: width, height: maxHeight, alignment: .bottom)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .rotation3DEffect(
            .degrees(Double(-off) * 33),
            axis: (x: 0, y: 1, z: 0),
            anchor: .bottom,
            anchorZ: 0,
            perspective: 0.5
        )
        .offset(x: CGFloat(off) * 70)
        .scaleEffect(1 - CGFloat(min(d, 3)) * 0.12, anchor: .bottom)
        .zIndex(Double(30 - d))
        .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.46), value: off)
        .task(id: loadKey) {
            await load()
        }
    }

    @MainActor
    private func load() async {
        failed = false
        if record.thumb != nil {
            let key = loadKey
            let thumb = record.thumb
            let prepared = await Task.detached(priority: .userInitiated) {
                CoverFaceMetrics.cachedThumb(thumb, key: key)
            }.value
            if let prepared {
                image = prepared.image
                tint = prepared.tint
                return
            }
        }
        // 没有 thumb 的旧记录 / 备份记录：走 5.5 渲染器（内存 + 磁盘缓存），首帧出图后同样裁掉透明底
        if let rendered = await TicketFaceRenderer.shared.image(for: record, mode: "thumb") {
            let prepared = await Task.detached(priority: .userInitiated) {
                CoverFaceMetrics.prepare(rendered)
            }.value
            image = prepared.image
            tint = prepared.tint
        } else {
            failed = true
        }
    }
}

/// 封面流派生数据缓存：一次 body 求值 / 每次切页都不重复筛选、分组与聚合。
@MainActor
private final class AlbumDerived: ObservableObject {

    struct Snapshot {
        let filtered: [TicketRecord]
        let scoped: [TicketRecord]
        let ledger: AlbumLedger
        let month: [TicketRecord]
        let groups: [MonthGroup]
        let yearLabel: String
    }

    private var key = ""
    private var cached: Snapshot?

    func snapshot(records: [TicketRecord], filter: AlbumFilter, rev: Int) -> Snapshot {
        let k = "\(rev)|\(filter.kind)|\(filter.year)|\(filter.city)"
        if k == key, let cached { return cached }
        let filtered = AlbumModel.filter(records, filter)
        let scoped = records.filter { r in
            (filter.year.isEmpty || AlbumModel.yearOf(r) == filter.year) &&
                (filter.city.isEmpty || AlbumModel.cityOf(r) == filter.city)
        }
        let ledger = AlbumModel.ledger(scoped)
        let month = AlbumModel.latestMonthRecords(records)
        let groups = AlbumModel.groupByMonth(filtered)
        let yearLabel: String
        if !filter.year.isEmpty {
            yearLabel = filter.year
        } else if let first = AlbumModel.years(records).first {
            yearLabel = first
        } else {
            yearLabel = String(Calendar.current.component(.year, from: Date()))
        }
        let snap = Snapshot(
            filtered: filtered,
            scoped: scoped,
            ledger: ledger,
            month: month,
            groups: groups,
            yearLabel: yearLabel
        )
        key = k
        cached = snap
        return snap
    }
}

/// 封面流票面工具：解码 dataURL、裁透明上下边、按票面主色做弥散光。
private enum CoverFaceMetrics {

    struct Prepared {
        let image: UIImage
        let tint: Color?
    }

    private final class PreparedBox: NSObject {
        let value: Prepared
        init(_ value: Prepared) {
            self.value = value
        }
    }

    private static let cache = NSCache<NSString, PreparedBox>()

    static func cachedThumb(_ url: String?, key: String) -> Prepared? {
        if let hit = cache.object(forKey: key as NSString) { return hit.value }
        guard let prepared = prepareThumb(url) else { return nil }
        cache.setObject(PreparedBox(prepared), forKey: key as NSString)
        return prepared
    }

    static func prepareThumb(_ url: String?) -> Prepared? {
        guard let url, !url.isEmpty else { return nil }
        let base64 = url.components(separatedBy: "base64,").last ?? url
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let raw = UIImage(data: data) else { return nil }
        return prepare(raw)
    }

    static func prepare(_ raw: UIImage) -> Prepared {
        let trimmed = trimTransparentRows(raw)
        return Prepared(image: trimmed, tint: dominantColor(trimmed))
    }

    /// 裁掉缩略图上下透明留白（对齐安卓 `trimTransparentRows`）。
    static func trimTransparentRows(_ src: UIImage) -> UIImage {
        guard let cg = src.cgImage else { return src }
        let w = cg.width
        let h = cg.height
        guard w > 0, h > 0 else { return src }
        let bytesPerPixel = 4
        let bytesPerRow = w * bytesPerPixel
        var buffer = [UInt8](repeating: 0, count: h * bytesPerRow)
        guard let ctx = CGContext(
            data: &buffer,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return src }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        func rowOpaque(_ y: Int) -> Bool {
            let start = y * bytesPerRow
            var x = 0
            while x < w {
                if buffer[start + x * bytesPerPixel + 3] > 8 { return true }
                x += 1
            }
            return false
        }
        var top = 0
        var bottom = h - 1
        while top < bottom && !rowOpaque(top) { top += 1 }
        while bottom > top && !rowOpaque(bottom) { bottom -= 1 }
        if top == 0 && bottom == h - 1 { return src }
        guard let cropped = cg.cropping(to: CGRect(x: 0, y: top, width: w, height: bottom - top + 1)) else {
            return src
        }
        return UIImage(cgImage: cropped, scale: src.scale, orientation: src.imageOrientation)
    }

    /// 跳过纯白/纯黑与低饱和灰，取票面真正的主色（对齐安卓 `dominantColor`）。
    static func dominantColor(_ bmp: UIImage) -> Color? {
        guard let cg = bmp.cgImage else { return nil }
        let w = cg.width
        let h = cg.height
        guard w > 0, h > 0 else { return nil }
        let sw = 40
        let sh = 30
        var buffer = [UInt8](repeating: 0, count: sw * sh * 4)
        guard let ctx = CGContext(
            data: &buffer,
            width: sw,
            height: sh,
            bitsPerComponent: 8,
            bytesPerRow: sw * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .low
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: sw, height: sh))
        var bestScore: Float = 0
        var bestR = 0, bestG = 0, bestB = 0
        for y in 0..<sh {
            for x in 0..<sw {
                let i = (y * sw + x) * 4
                let r = Int(buffer[i]), g = Int(buffer[i + 1]), b = Int(buffer[i + 2])
                let mx = max(r, g, b), mn = min(r, g, b)
                guard mx >= 40, mx <= 246 else { continue }
                let sat = Float(mx - mn) / Float(mx)
                let score = sat * sat * (Float(mx) / 255)
                if score > bestScore {
                    bestScore = score
                    bestR = r; bestG = g; bestB = b
                }
            }
        }
        guard bestScore >= 0.015 else { return nil }
        return Color(.sRGB, red: Double(bestR) / 255, green: Double(bestG) / 255, blue: Double(bestB) / 255)
    }

    /// 未渲染前按 5.5 模板宽高比占位（对齐安卓 `defaultAspect`）。
    static func defaultAspect(_ r: TicketRecord) -> CGFloat {
        switch r.kind ?? "" {
        case "火车": return 809.0 / 509.0
        case "航班": return 1120.0 / 470.0
        case "公交": return 760.0 / 620.0
        case "地铁": return 1080.0 / 430.0
        case "出租车": return 620.0 / 720.0
        case "客运": return 1040.0 / 460.0
        case "船", "船票": return 1040.0 / 520.0
        case "电影": return 620.0 / 372.0
        case "景区": return 620.0 / 352.0
        case "演唱会": return 620.0 / 372.0
        default: return 809.0 / 509.0
        }
    }
}

// MARK: - 票根行

/// 票根行：左侧存根 + 主体 + 票价联，撕口与票价联都是虚线。
struct TicketRow: View {
    let record: TicketRecord
    let onTap: () -> Void

    @Environment(\.colorScheme) private var scheme

    private var day: String {
        let d = (record.date ?? "").suffix(2)
        return d.isEmpty ? "—" : String(d)
    }

    private var monthText: String {
        let raw = String((record.date ?? "").prefix(7))
        return raw.count == 7 ? String(raw.suffix(2)) + " 月" : "日期未知"
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        let dark = scheme == .dark
        let skin = skinColor(record.kindValue)
        let rowBg = dark ? c.surface2 : Color.white
        let inkTitle = dark ? c.text : Color(hex: 0x132F58)
        let inkBody = dark ? c.text2 : Color(hex: 0x4E5F7A)
        let inkWeak = dark ? c.text3 : Color(hex: 0x66748A)
        let rowLine = dark ? c.line2 : Color(hex: 0x132F58, alpha: 0.08)
        let stubLine = dark ? Color.white.opacity(0.18) : Color(hex: 0x132F58, alpha: 0.18)
        let priceLine = dark ? Color.white.opacity(0.19) : Color(hex: 0x1C1913, alpha: 0.22)

        HStack(spacing: 0) {
            // 色条
            Rectangle()
                .fill(skin.opacity(0.9))
                .frame(width: 3)

            // 存根
            VStack(spacing: 3) {
                Text(day)
                    .font(JddFont.cardTitle)
                    .kerning(-0.3)
                    .foregroundColor(inkTitle)
                Text(monthText)
                    .font(JddFont.caption)
                    .kerning(1.6)
                    .foregroundColor(inkWeak)
            }
            .frame(width: 52)
            .padding(.leading, 4)

            // 撕口虚线
            DashedLine(color: stubLine, dash: [3, 3])
                .frame(width: 1)

            // 主体
            VStack(alignment: .leading, spacing: 4) {
                Text(AlbumModel.titleOf(record))
                    .font(JddFont.cardTitle)
                    .kerning(0.1)
                    .foregroundColor(inkTitle)
                    .lineLimit(1)
                Text(AlbumModel.subtitle(record))
                    .font(JddFont.caption)
                    .foregroundColor(inkBody)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Circle().fill(skin).frame(width: 5, height: 5)
                    Text(AlbumModel.kindLabel(record.kindValue))
                        .font(JddFont.caption)
                        .kerning(0.6)
                        .foregroundColor(inkWeak)
                    Spacer(minLength: 0)
                    Text("编号 " + String((record.ticketNo ?? record.id).prefix(10)))
                        .font(JddFont.caption)
                        .kerning(0.8)
                        .foregroundColor(inkWeak)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, alignment: .leading)

            // 票价联
            VStack(alignment: .trailing, spacing: 5) {
                HStack(alignment: .bottom, spacing: 1) {
                    Text("¥")
                        .font(JddFont.caption)
                        .foregroundColor(inkWeak)
                    Text(AlbumModel.priceText(record.price).replacingOccurrences(of: "¥", with: ""))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(inkTitle)
                        .lineLimit(1)
                }
                HStack(spacing: 4) {
                    Text(record.dep ?? "—")
                        .font(JddFont.caption)
                        .kerning(0.4)
                        .foregroundColor(inkWeak)
                    Image(systemName: JddIcon.chevronRight)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(inkWeak)
                }
            }
            .frame(width: 88, alignment: .trailing)
            .padding(.trailing, 10)
        }
        .frame(height: 78)
        .background(rowBg)
        .overlay(
            // 票价联撕线
            HStack(spacing: 0) {
                Spacer()
                DashedLine(color: priceLine, dash: [2.5, 2.5])
                    .frame(width: 1)
                Spacer().frame(width: 88)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(rowLine, lineWidth: 1)
        )
        .jddShadow(2, scheme: scheme)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

/// 竖虚线：撕口、票价联共用。
struct DashedLine: View {
    let color: Color
    let dash: [CGFloat]

    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: geo.size.width / 2, y: 0))
                p.addLine(to: CGPoint(x: geo.size.width / 2, y: geo.size.height))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1, dash: dash))
        }
    }
}

// MARK: - 工具

func skinColor(_ kind: String) -> Color {
    switch kind {
    case "火车": return Color(hex: 0x3E6CB3)
    case "航班": return Color(hex: 0x2E7FF2)
    case "公交": return Color(hex: 0x505A6A)
    case "地铁": return Color(hex: 0x1A4FA6)
    case "出租车": return Color(hex: 0xF0A63C)
    case "客运": return Color(hex: 0x5B8FD6)
    case "船": return Color(hex: 0x6FB0C4)
    case "电影": return Color(hex: 0xFE7030)
    case "景区": return Color(hex: 0x1F8A5B)
    case "演唱会": return Color(hex: 0xE8551C)
    default: return Color(hex: 0x3E6CB3)
    }
}

private func filterSummary(_ f: AlbumFilter) -> String {
    let year = f.year.isEmpty ? "全部年份" : "\(f.year) 年"
    let city = f.city.isEmpty ? "全部城市" : f.city
    let kind = f.kind == "全部" ? "全部类别" : AlbumModel.kindLabel(f.kind)
    return "\(year) · \(city) · \(kind)"
}

// MARK: - 一键计算里程

struct KmInfo: Identifiable {
    var id: String { "\(addedCount)-\(after)" }
    let routed: Int
    let missing: Int
    let addedCount: Int
    let before: Double
    let after: Double
    let rows: [(String, String, Int)]
}

private func buildKm(_ records: [TicketRecord]) -> (info: KmInfo, updates: [TicketRecord]) {
    let routed = records.filter { MapStatsBuilder.routeCities($0) != nil }
    let missing = routed.filter { ($0.km ?? 0) <= 0 }
    var updates: [TicketRecord] = []
    var rows: [(String, String, Int)] = []
    for r in missing {
        guard let km = MapStatsBuilder.estimateKm(r) else { continue }
        var copy = r
        copy.km = Double(km)
        updates.append(copy)
        let ends = MapStatsBuilder.routeCities(r)
        let route = ends.map { "\($0.0) → \($0.1)" } ?? (r.title ?? "")
        let date = String((r.date ?? "").suffix(5)).replacingOccurrences(of: "-", with: ".")
        rows.append((route, date, km))
    }
    let before = records.reduce(0) { $0 + ($1.km ?? 0) }
    let added = Double(updates.reduce(0) { $0 + Int($1.km ?? 0) })
    let info = KmInfo(
        routed: routed.count,
        missing: missing.count,
        addedCount: updates.count,
        before: before,
        after: before + added,
        rows: rows
    )
    return (info, updates)
}

private struct KmSheetView: View {
    let info: KmInfo
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private var lead: String {
        if info.routed == 0 { return "没有可估算的票根：票面上没有能识别的起点与终点。" }
        if info.addedCount > 0 {
            return "已补算 \(info.addedCount) 张票根的里程，总里程增加 \(fmtInt(info.after - info.before)) 公里。"
        }
        return "没有需要补算的记录：\(info.routed) 张跨城票根的里程都已登记。"
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("一键计算里程")
                    .font(JddFont.detailTitle)
                    .foregroundColor(c.text)
                Text(lead)
                    .font(JddFont.caption)
                    .foregroundColor(c.text2)

                VStack(spacing: 0) {
                    calcRow("跨城票根", "票面带起终点", "\(info.routed) 张")
                    calcRow("缺里程", "已登记 \(info.routed - info.missing) 张", "\(info.missing) 张")
                    calcRow("本次补算", "按起终点估算", "\(info.addedCount) 张")
                    calcRow("总里程",
                            info.addedCount > 0 ? "+\(fmtInt(info.after - info.before)) 公里" : "没有变化",
                            "\(fmtInt(info.before)) → \(fmtInt(info.after))")
                }
                .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.surface))
                .overlay(RoundedRectangle(cornerRadius: JddRadius.r3).stroke(c.line, lineWidth: 1))

                ForEach(info.rows.indices, id: \.self) { index in
                    let row = info.rows[index]
                    HStack {
                        Text(row.0)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(c.text)
                            .lineLimit(1)
                        Spacer()
                        Text(row.1)
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                        Text("\(fmtInt(Double(row.2))) km")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundColor(c.text)
                    }
                    .padding(.vertical, 6)
                }

                Text("估算依据：票面起点与终点的直线距离 × 线路系数（铁路 / 公路 1.2、航空 1.02），四舍五入到整公里。")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)

                JddButton(title: "知道了") { dismiss() }
                    .padding(.top, 6)
            }
            .padding(20)
        }
    }

    private func calcRow(_ title: String, _ sub: String, _ value: String) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(c.text)
                    Text(sub).font(JddFont.caption).foregroundColor(c.text3)
                }
                Spacer()
                Text(value)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundColor(c.text2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Rectangle().fill(c.line2).frame(height: 1)
        }
    }
}
