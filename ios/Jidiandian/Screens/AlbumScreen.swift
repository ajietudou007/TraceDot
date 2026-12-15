import SwiftUI

/// S10 珍藏册：账本 → 本月封面流 → 按类别翻阅 → 月份分组票根行。
struct AlbumScreen: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme

    @State private var filter = AlbumFilter()
    @State private var showClear = false
    @State private var coverIndex = 1
    @State private var kmInfo: KmInfo?
    @State private var exportingNote = false

    private var records: [TicketRecord] { app.records }

    private var filtered: [TicketRecord] { AlbumModel.filter(records, filter) }

    private var scoped: [TicketRecord] {
        records.filter { r in
            (filter.year.isEmpty || AlbumModel.yearOf(r) == filter.year) &&
                (filter.city.isEmpty || AlbumModel.cityOf(r) == filter.city)
        }
    }

    private var ledger: AlbumLedger { AlbumModel.ledger(scoped) }

    private var month: [TicketRecord] { AlbumModel.latestMonthRecords(records) }

    private var groups: [MonthGroup] { AlbumModel.groupByMonth(filtered) }

    private var yearLabel: String {
        if !filter.year.isEmpty { return filter.year }
        if let first = AlbumModel.years(records).first { return first }
        return String(Calendar.current.component(.year, from: Date()))
    }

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
        .alert("一键导出全部票面", isPresented: $exportingNote) {
            Button("好", role: .cancel) {}
        } message: {
            Text("票面由 5.5 的 canvas 渲染器出图，将在工坊批次用 WKWebView 接入后开放。")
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
                    exportingNote = true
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
                    Text("导入示例")
                        .font(JddFont.eyebrow)
                        .kerning(1.6)
                        .foregroundColor(c.text3)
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
                    Text("本月还没有新票根入册")
                        .font(JddFont.cardTitle)
                        .kerning(0.5)
                        .foregroundColor(c.text)
                    Text("把最近的一张车票或登机牌归档进来，这里会像书架一样立起来。")
                        .font(JddFont.bodySm)
                        .multilineTextAlignment(.center)
                        .foregroundColor(c.text3)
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

            ForEach(Array(group.items.enumerated()), id: \.element.id) { index, r in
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
                ForEach(Array(items.enumerated()), id: \.element.id) { i, r in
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

/// 单张封面卡：位移 / 旋转 / 缩放连续动画，形成层叠推进的纵深。
/// 票面本身（5.5 canvas 渲染器）在工坊批次接入，这里先用纸面摘要占位。
private struct CoverItem: View {
    let record: TicketRecord
    let off: Int
    let width: CGFloat
    let maxHeight: CGFloat
    let onTap: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let d = abs(off)
        let dark = scheme == .dark
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(AlbumModel.kindLabel(record.kindValue))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(dark ? schemePalette.text3 : Color(hex: 0x4E5F7A))
                Spacer()
                Text(record.date ?? "—")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundColor(dark ? schemePalette.text3 : Color(hex: 0x66748A))
            }
            .padding(.bottom, 10)

            Text(AlbumModel.titleOf(record))
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(dark ? schemePalette.text : Color(hex: 0x132F58))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)

            HStack(alignment: .bottom) {
                Text(AlbumModel.priceText(record.price))
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .foregroundColor(dark ? schemePalette.text : Color(hex: 0x132F58))
                Spacer()
                Text(AlbumModel.subtitle(record))
                    .font(.system(size: 9))
                    .foregroundColor(dark ? schemePalette.text3 : Color(hex: 0x66748A))
                    .lineLimit(1)
            }
        }
        .padding(16)
        .frame(width: width, height: maxHeight, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(dark ? schemePalette.surface2 : .white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(dark ? schemePalette.line2 : Color(hex: 0x132F58, alpha: 0.16), lineWidth: 1)
        )
        .jddShadow(16, scheme: scheme)
        .rotation3DEffect(.degrees(Double(-off) * 33), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .offset(x: CGFloat(off) * 70)
        .scaleEffect(1 - CGFloat(min(d, 3)) * 0.12, anchor: .bottom)
        .zIndex(Double(30 - d))
        .onTapGesture(perform: onTap)
    }

    private var schemePalette: JddPalette { JddPalette.of(scheme) }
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

                ForEach(Array(info.rows.enumerated()), id: \.offset) { _, row in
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
