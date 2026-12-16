import SwiftUI

/// S01 行程地图。
///
/// 自上而下：页头 → 时间范围 → 地图（无卡片、直接铺在页面底色上）→ 三个数字
/// → 月度热力（12 格柱状）→ 最近行程（时间轴）→ 票种构成 → 更多数据。
/// 整页只做普通滚动，不做滚动吸顶 / 地图缩放。
struct MapScreen: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme

    @State private var range: MapRange = .all
    @State private var selected: String = ""
    @State private var moreOpen = false

    enum MapRange: String, CaseIterable {
        case all = "全部", year = "今年", quarter = "近三月"
    }

    private var scoped: [TicketRecord] {
        scopeByRange(app.records, range)
    }

    private var stats: MapStats {
        let records = scoped
        return app.cachedStats(key: "map-\(range.rawValue)") { MapStatsBuilder.build(records) }
    }

    private var recent: [RecentLeg] {
        recentLegs(scoped, limit: 3)
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        let s = stats
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(s)
                        .padding(.horizontal, 22)
                        .padding(.top, 10)

                    rangeSwitcher
                        .padding(.horizontal, 22)
                        .padding(.top, 12)

                    mapBlock(s)
                        .padding(.top, 12)

                    statCards(s)
                        .padding(.horizontal, 22)
                        .padding(.top, 14)

                    heatBlock(s)
                        .padding(.horizontal, 22)
                        .padding(.top, 18)

                    recentHeader
                        .padding(.horizontal, 22)
                        .padding(.top, 20)
                        .padding(.bottom, 4)

                    recentList

                    kindBlock(s)
                        .padding(.horizontal, 22)
                        .padding(.top, 16)

                    moreButton
                        .padding(.horizontal, 22)
                        .padding(.top, 16)

                    if moreOpen {
                        morePanel(s)
                            .padding(.top, 14)
                            .id("map-more")
                    }
                }
                .padding(.bottom, JddSpace.contentBottom)
            }
            .background(JddPageBackground(scheme: scheme))
            .scrollIndicators(.hidden)
            .onChange(of: moreOpen) { open in
                // 展开时把「首程 / 最近 / 平均间隔」这一行滚到页面顶部
                guard open else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    withAnimation(.easeOut(duration: JddMotion.move)) {
                        proxy.scrollTo("map-more", anchor: .top)
                    }
                }
            }
            .onAppear {
                if selected.isEmpty {
                    selected = s.pins.max(by: { $0.count < $1.count })?.name ?? ""
                }
            }
        }
    }

    // MARK: - 页头

    private func header(_ s: MapStats) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 5) {
            Text("行程地图")
                .font(JddFont.pageTitle)
                .foregroundColor(c.text)
            Text(s.hasAny ? "\(s.range) · \(s.total) 张票根" : "还没有票根")
                .font(JddFont.bodySm)
                .foregroundColor(c.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 时间范围

    private var rangeSwitcher: some View {
        let c = JddPalette.of(scheme)
        return HStack(spacing: 0) {
            ForEach(MapRange.allCases.indices, id: \.self) { index in
                let r = MapRange.allCases[index]
                let on = r == range
                Button {
                    withAnimation(.easeOut(duration: JddMotion.state)) { range = r }
                } label: {
                    Text(r.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(on ? Color(hex: 0xF4F7FC) : c.text2)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 28)
                        .background(Capsule().fill(on ? c.blue : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(c.surface.opacity(0.6)))
        .overlay(Capsule().stroke(c.line2, lineWidth: 1))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 地图

    private func mapBlock(_ s: MapStats) -> some View {
        let c = JddPalette.of(scheme)
        return ZStack(alignment: .topLeading) {
            ChinaMapView(stats: s, selected: $selected)

            // 左上：到访城市数
            HStack(spacing: 6) {
                Circle().fill(c.blueDeep).frame(width: 5, height: 5)
                Text("\(s.visited) 座城市 · 已点亮")
                    .font(.system(size: 10, weight: .bold))
                    .kerning(0.4)
                    .foregroundColor(c.blueDeep)
            }
            .padding(.horizontal, 11)
            .frame(minHeight: 26)
            .background(Capsule().fill(c.blueSoft))
            .padding(.leading, 22)

            // 右上：全屏
            HStack {
                Spacer()
                Button {
                    app.push(.mapFull)
                } label: {
                    Image(systemName: JddIcon.expand)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(c.blue)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(c.surface.opacity(0.8)))
                        .overlay(Circle().stroke(c.line2, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("全屏地图")
                .padding(.trailing, 22)
            }

            // 左下：选中城市胶囊
            if s.hasAny, let pin = s.pins.first(where: { $0.name == selected }), pin.count > 0 {
                VStack {
                    Spacer()
                    HStack(spacing: 5) {
                        Circle().fill(Color(hex: 0xF0C48A)).frame(width: 5, height: 5)
                        Text(pin.name)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(scheme == .dark ? c.blue : Color(hex: 0xF4F7FC))
                        Text("\(pin.count) 张 · \(levelName(pin.level))")
                            .font(.system(size: 10))
                            .foregroundColor(scheme == .dark ? c.blue.opacity(0.72) : Color(hex: 0xF4F7FC).opacity(0.70))
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 26)
                    .background(Capsule().fill(scheme == .dark ? c.blueSoft : c.blue.opacity(0.92)))
                    .padding(.leading, 22)
                    .padding(.bottom, 10)
                }
            }

            // 右下：南海诸岛附图
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    NanhaiInset(width: 40)
                        .padding(.trailing, 22)
                        .padding(.bottom, 6)
                }
            }

            if !s.hasAny {
                VStack(spacing: 6) {
                    Text("还没有跨城行程")
                        .font(JddFont.cardTitle)
                        .foregroundColor(c.text)
                    Text("存入第一张车票或机票，城市就会在这里亮起。")
                        .font(JddFont.caption)
                        .multilineTextAlignment(.center)
                        .foregroundColor(c.text3)
                }
                .frame(width: 210)
                .padding(.vertical, 14)
                .padding(.horizontal, 14)
                .background(RoundedRectangle(cornerRadius: 14).fill(c.surface.opacity(0.94)))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(c.line, lineWidth: 1))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
    }

    // MARK: - 三个数字

    private func statCards(_ s: MapStats) -> some View {
        HStack(spacing: 8) {
            statCard("总里程", fmtInt(s.km), "km")
            statCard("到访城市", "\(s.visited)", "座")
            statCard("票根", "\(s.total)", "张")
        }
    }

    private func statCard(_ label: String, _ value: String, _ unit: String) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(c.text3)
            HStack(alignment: .bottom, spacing: 2) {
                Text(value)
                    .font(.system(size: 19, weight: .semibold).monospacedDigit())
                    .foregroundColor(c.text)
                Text(unit)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(c.text3)
                    .padding(.bottom, 1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(c.line2, lineWidth: 1))
        .jddShadow(2, scheme: scheme)
    }

    // MARK: - 月度热力（柱状）

    private func heatBlock(_ s: MapStats) -> some View {
        let c = JddPalette.of(scheme)
        let maxMonth = max(s.months.max() ?? 0, 1)
        let currentMonth = Calendar.current.component(.month, from: Date())
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                Text("出行热力")
                    .font(.system(size: 12, weight: .bold))
                    .kerning(1)
                    .foregroundColor(c.blueDeep)
                Spacer()
                Text("每月票根数")
                    .font(.system(size: 10))
                    .foregroundColor(c.text3)
            }
            .padding(.bottom, 9)

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<12, id: \.self) { i in
                    let n = s.months[i]
                    let h: CGFloat = n <= 0 ? 4 : 4 + 30 * CGFloat(n) / CGFloat(maxMonth)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(i + 1 == currentMonth ? c.orange : c.blue.opacity(scheme == .dark ? 0.42 : 0.82))
                        .frame(height: h)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 36, alignment: .bottom)
            .padding(.bottom, 6)

            HStack(spacing: 5) {
                ForEach(0..<12, id: \.self) { i in
                    Text("\(i + 1)")
                        .font(.system(size: 8.5))
                        .foregroundColor(i + 1 == currentMonth ? c.orange : c.text3)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: - 最近行程

    private var recentHeader: some View {
        let c = JddPalette.of(scheme)
        return HStack(alignment: .bottom) {
            Text("最近行程")
                .font(.system(size: 12, weight: .bold))
                .kerning(1)
                .foregroundColor(c.blueDeep)
            Spacer()
            Button {
                app.select(.album)
            } label: {
                Text("全部票根 →")
                    .font(.system(size: 10))
                    .foregroundColor(c.blueDeep)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 2)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var recentList: some View {
        let c = JddPalette.of(scheme)
        let list = recent
        if list.isEmpty {
            Text("这个时间范围内还没有行程")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
        } else {
            VStack(spacing: 0) {
                ForEach(list.indices, id: \.self) { index in
                    let leg = list[index]
                    let last = index == list.count - 1
                    HStack(alignment: .top, spacing: 0) {
                        Text(shortDate(leg.date))
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundColor(c.text3)
                            .frame(width: 44, alignment: .leading)
                            .padding(.top, 15)

                        // 时间轴：竖线一条连到底，节点只在第一行为橙
                        ZStack(alignment: .top) {
                            GeometryReader { geo in
                                let cx = geo.size.width / 2
                                let dotY: CGFloat = 18 + 3.5
                                let top: CGFloat = index == 0 ? dotY : 0
                                let bottom: CGFloat = last ? dotY : geo.size.height
                                if bottom > top {
                                    Path { p in
                                        p.move(to: CGPoint(x: cx, y: top))
                                        p.addLine(to: CGPoint(x: cx, y: bottom))
                                    }
                                    .stroke(c.line2, lineWidth: 1)
                                }
                            }
                            .frame(width: 14)

                            Circle()
                                .fill(index == 0 ? c.orange : (scheme == .dark ? c.card : c.paper))
                                .overlay(Circle().stroke(index == 0 ? c.orange : c.blueDeep, lineWidth: 1.6))
                                .frame(width: 7, height: 7)
                                .padding(.top, 18)
                        }
                        .frame(width: 14)

                        HStack(spacing: 0) {
                            Text(legKindGlyph(leg.kind))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 22, height: 22)
                                .background(RoundedRectangle(cornerRadius: 8).fill(legColor(leg.kind)))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(leg.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(c.text)
                                    .lineLimit(1)
                                Text(leg.sub)
                                    .font(.system(size: 10))
                                    .foregroundColor(c.text3)
                                    .lineLimit(1)
                            }
                            .padding(.leading, 10)

                            Spacer(minLength: 6)

                            Text(fmtInt(leg.km))
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundColor(c.text2)
                            Text(" km")
                                .font(.system(size: 10))
                                .foregroundColor(c.text3)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.card))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(c.line2, lineWidth: 1))
                        .jddShadow(2, scheme: scheme)
                        .padding(.vertical, 8)
                    }
                    .padding(.horizontal, 22)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - 票种构成

    private func kindBlock(_ s: MapStats) -> some View {
        let c = JddPalette.of(scheme)
        let total = max(s.kinds.reduce(0) { $0 + $1.count }, 1)
        return VStack(alignment: .leading, spacing: 9) {
            GeometryReader { geo in
                HStack(spacing: 1) {
                    ForEach(s.kinds.prefix(4)) { k in
                        Rectangle()
                            .fill(Color(hex: k.color))
                            .frame(width: max(geo.size.width * CGFloat(k.count) / CGFloat(total), 0.5))
                    }
                }
            }
            .frame(height: 8)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .background(RoundedRectangle(cornerRadius: 4).fill(c.heat0))

            HStack(spacing: 14) {
                ForEach(s.kinds.prefix(3)) { k in
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(hex: k.color))
                            .frame(width: 6, height: 6)
                        Text("\(k.name) \(k.count)")
                            .font(.system(size: 10))
                            .foregroundColor(c.text2)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - 更多数据

    private var moreButton: some View {
        let c = JddPalette.of(scheme)
        return Button {
            withAnimation(.easeOut(duration: JddMotion.move)) { moreOpen.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(moreOpen ? "收起" : "更多数据")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(c.blueDeep)
                Image(systemName: JddIcon.chevronDown)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(c.text3)
                    .rotationEffect(.degrees(moreOpen ? 180 : 0))
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 42)
            .background(RoundedRectangle(cornerRadius: 14).fill(c.surface.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(c.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func morePanel(_ s: MapStats) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 0) {
                spanCell("首程", shortDate(s.firstDate), weight: 1)
                spanCell("最近", shortDate(s.lastDate), weight: 1, divider: true)
                spanCell("平均间隔", s.avgGap > 0 ? "\(s.avgGap) 天" : "—", weight: 1, divider: true)
            }
            .padding(.horizontal, 22)

            // 单段画像
            HStack(spacing: 8) {
                miniStat("平均单段", "\(fmtInt(Double(s.avgLegKm)))", "km")
                miniStat("平均单程", "¥\(fmtInt(Double(s.avgTicket)))", "")
                miniStat("每公里", "¥\(s.perKm)", "")
                miniStat("出行天数", "\(s.travelDays)", "天")
            }
            .padding(.horizontal, 22)

            if !s.cityRank.isEmpty {
                section("到访城市排行") {
                    ForEach(s.cityRank.indices, id: \.self) { i in
                        let pair = s.cityRank[i]
                        rankRow(index: i + 1, name: pair.0, value: "\(pair.1) 张",
                                ratio: Double(pair.1) / Double(s.cityRank.first?.1 ?? 1))
                    }
                }
            }

            if !s.modes.isEmpty {
                section("出行方式") {
                    ForEach(s.modes) { m in
                        HStack {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color(hex: m.color))
                                .frame(width: 6, height: 6)
                            Text(m.name).font(.system(size: 12)).foregroundColor(c.text2)
                            Spacer()
                            Text("\(fmtInt(m.km)) km")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundColor(c.text)
                        }
                        .padding(.vertical, 7)
                    }
                }
            }

            if !s.pairs.isEmpty {
                section("常走区间") {
                    ForEach(s.pairs) { p in
                        HStack {
                            Text("\(p.a) ⇄ \(p.b)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(c.text)
                            Spacer()
                            Text("\(p.count) 次 · \(fmtInt(p.km)) km")
                                .font(.system(size: 10))
                                .foregroundColor(c.text3)
                        }
                        .padding(.vertical, 7)
                    }
                }
            }

            if !s.legs.isEmpty {
                section("最长单段") {
                    ForEach(s.legs) { leg in
                        HStack {
                            Text(leg.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(c.text)
                                .lineLimit(1)
                            Spacer()
                            Text("\(fmtInt(leg.km)) km")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundColor(c.text2)
                        }
                        .padding(.vertical, 7)
                    }
                }
            }
        }
        .transition(.opacity)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .kerning(0.72)
                .foregroundColor(c.text2)
                .padding(.bottom, 4)
            content()
        }
        .padding(.horizontal, 22)
    }

    private func rankRow(index: Int, name: String, value: String, ratio: Double) -> some View {
        let c = JddPalette.of(scheme)
        return HStack(spacing: 10) {
            Text("\(index)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(c.text3)
                .frame(width: 12, alignment: .leading)
            Text(name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(c.text)
                .frame(width: 56, alignment: .leading)
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 2)
                    .fill(c.blue.opacity(0.75))
                    .frame(width: max(2, geo.size.width * CGFloat(min(max(ratio, 0), 1))))
            }
            .frame(height: 6)
            Text(value)
                .font(.system(size: 10))
                .foregroundColor(c.text3)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.vertical, 6)
    }

    private func spanCell(_ label: String, _ value: String, weight: Int, divider: Bool = false) -> some View {
        let c = JddPalette.of(scheme)
        return HStack(spacing: 0) {
            if divider {
                Rectangle().fill(c.line2).frame(width: 1, height: 26)
                Spacer().frame(width: 16)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(label)
                    .font(.system(size: 10))
                    .foregroundColor(c.text3)
                Text(value)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundColor(c.text)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func miniStat(_ label: String, _ value: String, _ unit: String) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(c.text3)
            HStack(alignment: .bottom, spacing: 2) {
                Text(value)
                    .font(.system(size: 15, weight: .semibold).monospacedDigit())
                    .foregroundColor(c.text)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 9))
                        .foregroundColor(c.text3)
                        .padding(.bottom, 1)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(c.line2, lineWidth: 1))
    }
}

// MARK: - 纯函数

private func levelName(_ level: Int) -> String {
    switch level {
    case 1: return "到过"
    case 2: return "常来"
    case 3: return "主场"
    default: return "未到访"
    }
}

private func legColor(_ kind: String) -> Color {
    switch kind {
    case "火车", "客运": return Color(hex: 0x2E7FF2)
    case "航班": return Color(hex: 0xF26A21)
    default: return Color(hex: 0x93A3B8)
    }
}

private func legKindGlyph(_ kind: String) -> String {
    switch kind {
    case "航班": return "飞"
    case "火车", "客运": return "车"
    default: return "行"
    }
}

func shortDate(_ date: String) -> String {
    guard date.count >= 10 else { return "—" }
    let s = Array(date)
    return "\(s[5])\(s[6]).\(s[8])\(s[9])"
}

private struct RecentLeg: Identifiable {
    var id: String { "\(date)-\(title)" }
    let date: String
    let title: String
    let sub: String
    let km: Double
    let kind: String
}

/// 最近 3 段：按日期倒序，标题走「A → B」，副标题是车次/座别。
private func recentLegs(_ records: [TicketRecord], limit: Int) -> [RecentLeg] {
    records
        .filter { DateText.isoDate($0.date) != nil }
        .sorted { (DateText.isoDate($0.date) ?? "") > (DateText.isoDate($1.date) ?? "") }
        .prefix(limit)
        .map { r in
            let route = MapStatsBuilder.routeCities(r)
            let km = r.km ?? Double(MapStatsBuilder.estimateKm(r) ?? 0)
            let detail = [r.train, r.seat]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            let title: String
            if let route {
                title = "\(route.0) → \(route.1)"
            } else {
                let t = (r.title ?? "").trimmingCharacters(in: .whitespaces)
                title = t.isEmpty ? "未命名行程" : t
            }
            let kindText = r.kindValue.isEmpty ? "行程" : r.kindValue
            return RecentLeg(
                date: DateText.isoDate(r.date) ?? "",
                title: title,
                sub: detail.isEmpty ? kindText : detail,
                km: km,
                kind: r.kindValue
            )
        }
}

/// 按时间范围过滤票根；解析不出日期的记录只在「全部」里保留。
private func scopeByRange(_ records: [TicketRecord], _ range: MapScreen.MapRange) -> [TicketRecord] {
    switch range {
    case .all:
        return records
    case .year, .quarter:
        let cal = Calendar.current
        let today = Date()
        let from: Date
        if range == .year {
            from = cal.date(from: DateComponents(year: cal.component(.year, from: today), month: 1, day: 1)) ?? today
        } else {
            from = cal.date(byAdding: .month, value: -3, to: today) ?? today
        }
        return records.filter { r in
            guard let d = DateText.date(r.date) else { return false }
            return d >= from
        }
    }
}
