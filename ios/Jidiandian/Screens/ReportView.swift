import SwiftUI
import UIKit

// MARK: - 数据口径（与安卓 `ReportScreen.kt / ReportData` 对齐）

struct ReportMoment: Identifiable {
    let id = UUID()
    let symbol: String
    let title: String
    let body: String
}

struct ReportData {
    let year: String
    let count: Int
    let km: Double
    let spend: Double
    let cities: Int
    let provinces: Int
    let bars: [Int]
    let spendM: [Double]
    let peakMonth: Int
    let spendPeakMonth: Int
    let moments: [ReportMoment]

    static func years(_ records: [TicketRecord]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for r in records {
            guard let y = DateText.year(r.date), !seen.contains(y) else { continue }
            seen.insert(y)
            out.append(y)
        }
        return out.sorted(by: >)
    }

    static func of(_ records: [TicketRecord], year: String) -> ReportData {
        let list = records.filter { DateText.year($0.date) == year }
        let km = list.reduce(0.0) { $0 + ($1.km ?? 0) }
        let spend = list.reduce(0.0) { $0 + ($1.price ?? 0) }

        // 与地图、珍藏册同一口径：交通票取到达城市，场馆票取城市/场馆。
        var seenCities = Set<String>()
        var cityList: [String] = []
        for r in list {
            guard let c = CityBook.shared.arrivalCityOf(r), !seenCities.contains(c) else { continue }
            seenCities.insert(c)
            cityList.append(c)
        }
        let provinces = CityBook.shared.provincesOfCities(cityList).count

        var bars = [Int](repeating: 0, count: 12)
        var spendM = [Double](repeating: 0, count: 12)
        for r in list {
            guard let m = monthOf(r.date) else { continue }
            bars[m - 1] += 1
            spendM[m - 1] += r.price ?? 0
        }
        let maxBar = max(1, bars.max() ?? 0)
        let peak: Int = {
            guard let idx = bars.firstIndex(of: maxBar) else { return 0 }
            let m = idx + 1
            return (m > 0 && bars[m - 1] > 0) ? m : 0
        }()
        let maxSpend = spendM.max() ?? 0
        let spendPeak: Int = {
            guard let idx = spendM.firstIndex(of: maxSpend) else { return 0 }
            let m = idx + 1
            return (m > 0 && maxSpend > 0) ? m : 0
        }()

        var moments: [ReportMoment] = []
        if let t = list.filter({ ($0.km ?? 0) > 0 }).max(by: { ($0.km ?? 0) < ($1.km ?? 0) }) {
            moments.append(ReportMoment(
                symbol: "train.side.front.car",
                title: "最远的一段",
                body: "\(AlbumModel.titleOf(t))，\(JddNumber.grouped(t.km ?? 0)) 公里。那是这一年最长的一次离开。"
            ))
        }
        if let t = list.max(by: { ($0.price ?? 0) < ($1.price ?? 0) }), (t.price ?? 0) > 0 {
            moments.append(ReportMoment(
                symbol: "sparkles",
                title: "最贵的一张",
                body: "\(AlbumModel.titleOf(t))，¥\(JddNumber.money(t.price ?? 0))。票面背后的那场现场，值回票价。"
            ))
        }

        // 最常坐班次：按出现顺序保留，再按次数稳定降序。
        var trainOrder: [String] = []
        var trainCounts: [String: Int] = [:]
        for r in list where r.kindValue == "火车" {
            var key = r.train?.trimmingCharacters(in: .whitespaces) ?? ""
            if key.isEmpty {
                let title = r.title ?? ""
                key = title.components(separatedBy: " · ").first?.trimmingCharacters(in: .whitespaces) ?? ""
            }
            if key.isEmpty { continue }
            if trainCounts[key] == nil { trainOrder.append(key) }
            trainCounts[key, default: 0] += 1
        }
        let topTrain = trainOrder.enumerated().sorted { a, b in
            let ca = trainCounts[a.element] ?? 0
            let cb = trainCounts[b.element] ?? 0
            return ca != cb ? ca > cb : a.offset < b.offset
        }.first

        var cityOrder: [String] = []
        var cityCounts: [String: Int] = [:]
        for r in list {
            guard let c = CityBook.shared.arrivalCityOf(r) else { continue }
            if cityCounts[c] == nil { cityOrder.append(c) }
            cityCounts[c, default: 0] += 1
        }
        let topCity = cityOrder.enumerated().sorted { a, b in
            let ca = cityCounts[a.element] ?? 0
            let cb = cityCounts[b.element] ?? 0
            return ca != cb ? ca > cb : a.offset < b.offset
        }.first

        if let topTrain {
            moments.append(ReportMoment(
                symbol: "mappin.and.ellipse",
                title: "最常坐班次",
                body: "\(topTrain.element)，全年 \(trainCounts[topTrain.element] ?? 0) 次。熟悉的时刻表，和总也赶得上的那班车。"
            ))
        } else if let topCity {
            moments.append(ReportMoment(
                symbol: "mappin.and.ellipse",
                title: "最常抵达",
                body: "\(topCity.element)，全年 \(cityCounts[topCity.element] ?? 0) 次。熟悉的站台，和总也吃不腻的一碗面。"
            ))
        }

        return ReportData(
            year: year, count: list.count, km: km, spend: spend,
            cities: cityList.count, provinces: provinces,
            bars: bars, spendM: spendM, peakMonth: peak, spendPeakMonth: spendPeak,
            moments: moments
        )
    }

    private static func monthOf(_ date: String?) -> Int? {
        guard let iso = DateText.isoDate(date), iso.count >= 7 else { return nil }
        let m = Int(iso.dropFirst(5).prefix(2)) ?? 0
        return (1...12).contains(m) ? m : nil
    }
}

// MARK: - 年度回顾

struct ReportView: View {

    let records: [TicketRecord]
    let onClose: () -> Void
    let onGoStudios: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var year: String = ""
    @State private var moreYear: String?
    @State private var note: String?

    private var years: [String] { ReportData.years(records) }

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            JddPageBackground(scheme: scheme)
            if let moreYear {
                AnnualDataPage(records: records, year: moreYear, onBack: { self.moreYear = nil })
            } else {
                ReportPage(
                    records: records, year: effectiveYear,
                    years: years, onPickYear: { year = $0 },
                    onBack: onClose,
                    onOpenMore: { moreYear = $0 },
                    onGoStudios: onGoStudios
                )
            }
            if let note {
                VStack {
                    Spacer()
                    JddToastBanner(text: note)
                        .padding(.bottom, 40)
                }
            }
        }
        .onAppear {
            if year.isEmpty { year = years.first ?? String(Calendar.current.component(.year, from: Date())) }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var effectiveYear: String {
        if !year.isEmpty && (years.isEmpty || years.contains(year)) { return year }
        return years.first ?? String(Calendar.current.component(.year, from: Date()))
    }
}

private struct ReportPage: View {

    let records: [TicketRecord]
    let year: String
    let years: [String]
    let onPickYear: (String) -> Void
    let onBack: () -> Void
    let onOpenMore: (String) -> Void
    let onGoStudios: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var exporting = false

    private var data: ReportData { ReportData.of(records, year: year) }

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DetailHead(title: nil, onBack: onBack, onExport: { Task { await export() } })
                if years.isEmpty {
                    emptyContent(c)
                } else {
                    content(c, data: data)
                }
                AlbumFoot()
            }
            .padding(.bottom, JddSpace.s5)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func emptyContent(_ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("YEAR IN REVIEW")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .kerning(1.4)
                .foregroundColor(c.blueDeep)
            Text("年度回顾")
                .font(JddFont.pageTitle)
                .foregroundColor(c.text)
            Text("还没有可以装订的抵达")
                .font(JddFont.bodySm)
                .foregroundColor(c.text2)
        }
        .padding(.horizontal, JddSpace.pageH)
        .padding(.vertical, JddSpace.s4)

        JddEmptyState(
            title: "年度回顾需要至少一张票根",
            subtitle: "去工坊做一张，或从备份文件恢复后再回来。",
            icon: JddIcon.chart
        )
        .padding(.horizontal, JddSpace.s5)
        .padding(.top, JddSpace.s4)

        JddButton(title: "去工坊做一张") { onGoStudios() }
            .padding(.horizontal, JddSpace.pageH)
            .padding(.top, JddSpace.s4)
    }

    @ViewBuilder
    private func content(_ c: JddPalette, data: ReportData) -> some View {
        if years.count > 1 {
            HStack(spacing: 8) {
                Text("年份")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(years, id: \.self) { y in
                            JddChip(text: y, active: y == year) { onPickYear(y) }
                        }
                    }
                }
            }
            .padding(.horizontal, JddSpace.pageH)
        }

        // 年份大字
        VStack(spacing: 4) {
            HStack(alignment: .top, spacing: 2) {
                Text(year)
                    .font(.system(size: 72, weight: .semibold))
                    .kerning(-1.4)
                    .foregroundColor(c.text)
                Text("年")
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .kerning(1.7)
                    .foregroundColor(c.blueDeep)
                    .padding(.top, 9)
            }
            Text("把这一年的抵达，装订成册")
                .font(JddFont.bodySm)
                .kerning(1)
                .foregroundColor(c.text2)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, JddSpace.s4)

        // 四项统计
        HStack(spacing: 0) {
            StatCell(value: "\(data.count)", unit: "张", label: "票根")
            StatDivider(c)
            StatCell(value: JddNumber.grouped(data.km), unit: "公里", label: "里程")
            StatDivider(c)
            StatCell(value: "\(data.cities)", unit: "城", label: "抵达")
            StatDivider(c)
            StatCell(value: "¥\(JddNumber.money(data.spend))", unit: nil, label: "票面合计")
        }
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))
        .padding(.horizontal, JddSpace.pageH)
        .padding(.top, 18)
        .padding(.bottom, JddSpace.s2)

        if data.cities > 0 {
            NoteLine(text: "抵达 \(data.cities) 座城市，覆盖 \(data.provinces) 个省级行政区。")
                .padding(.top, 11)
        }

        BarsCard(data: data)
            .padding(.horizontal, JddSpace.pageH)
            .padding(.top, 18)

        if data.peakMonth > 0 {
            NoteLine(text: "入册最多的月份是 \(data.peakMonth) 月，共 \(data.bars[data.peakMonth - 1]) 张。")
                .padding(.top, 11)
        }

        Button {
            onOpenMore(year)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(c.blueSoft)
                    Image(systemName: JddIcon.sparkles)
                        .font(.system(size: 15))
                        .foregroundColor(c.blueDeep)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("更多年度数据")
                        .font(JddFont.cardTitle)
                        .foregroundColor(c.text)
                    Text("花费趋势 · 年度之最 · 装订章")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }
                Spacer(minLength: 0)
                Image(systemName: JddIcon.chevronRight)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(c.text3)
            }
            .padding(JddSpace.s4)
            .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
            .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, JddSpace.pageH)
        .padding(.top, JddSpace.s4)
    }

    @MainActor
    private func export() async {
        guard !exporting else { return }
        exporting = true
        defer { exporting = false }
        let content = ReportPage(
            records: records, year: year, years: years, onPickYear: { _ in },
            onBack: {}, onOpenMore: { _ in }, onGoStudios: {}
        )
        .frame(width: 390)
        .background(JddPageBackground(scheme: scheme))
        .environment(\.colorScheme, scheme)
        if let url = ReportExport.renderToPNG(content: content, name: "年度回顾") {
            JddSystem.presentShare([url])
        }
    }
}

// MARK: - S18 年度数据

private struct AnnualDataPage: View {

    let records: [TicketRecord]
    let year: String
    let onBack: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var exporting = false

    private var data: ReportData { ReportData.of(records, year: year) }

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DetailHead(title: "\(year) 年度数据", onBack: onBack, onExport: { Task { await export() } })
                if data.count == 0 {
                    JddEmptyState(title: "还没有年度数据", subtitle: "先归档一张票根，再回来装订。", icon: JddIcon.chart)
                        .padding(.horizontal, JddSpace.pageH)
                        .padding(.top, JddSpace.s4)
                } else {
                    SpendChartCard(data: data)
                        .padding(.horizontal, JddSpace.pageH)
                        .padding(.top, 18)
                    if data.spendPeakMonth > 0 {
                        NoteLine(text: "花得最多的是 \(data.spendPeakMonth) 月，\(JddNumber.moneyShort(data.spendM[data.spendPeakMonth - 1]))。")
                            .padding(.top, 11)
                    }
                    ForEach(data.moments) { m in
                        MomentRow(m: m)
                            .padding(.horizontal, JddSpace.pageH)
                            .padding(.top, JddSpace.s4)
                    }
                    NoteLine(text: "准点率不纳入年度回顾：本机只保存票面，没有记录实际到发时刻。")
                        .padding(.top, 11)
                    Stamp(year: year)
                        .padding(.top, 22)
                        .padding(.bottom, 4)
                }
                AlbumFoot()
            }
            .padding(.bottom, JddSpace.s5)
        }
        .scrollIndicators(.hidden)
    }

    @MainActor
    private func export() async {
        guard !exporting else { return }
        exporting = true
        defer { exporting = false }
        let content = AnnualDataPage(records: records, year: year, onBack: {})
            .frame(width: 390)
            .background(JddPageBackground(scheme: scheme))
            .environment(\.colorScheme, scheme)
        if let url = ReportExport.renderToPNG(content: content, name: "\(year) 年度数据") {
            JddSystem.presentShare([url])
        }
    }
}

// MARK: - 组件

private struct DetailHead: View {
    let title: String?
    let onBack: () -> Void
    let onExport: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 12) {
            JddIconButton(icon: JddIcon.chevronLeft, desc: "返回", tint: c.navy) { onBack() }
            if let title {
                Text(title)
                    .font(JddFont.detailTitle)
                    .foregroundColor(c.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }
            JddIconButton(icon: "square.and.arrow.up", desc: "导出年度长图", tint: c.navy) { onExport() }
        }
        .padding(.horizontal, JddSpace.pageH)
        .padding(.top, JddSpace.s2)
        .padding(.bottom, JddSpace.s3)
    }
}

private struct StatDivider: View {
    let c: JddPalette
    init(_ c: JddPalette) { self.c = c }
    var body: some View {
        Rectangle()
            .fill(c.line2)
            .frame(width: 1, height: 38)
    }
}

private struct StatCell: View {
    let value: String
    let unit: String?
    let label: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 2) {
                Text(value)
                    .font(.system(size: 14, weight: .semibold))
                    .kerning(-0.28)
                    .foregroundColor(c.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let unit {
                    Text(unit)
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .padding(.bottom, 1)
                }
            }
            Text(label)
                .font(JddFont.caption)
                .kerning(0.6)
                .foregroundColor(c.text3)
        }
        .padding(.horizontal, JddSpace.s1)
        .padding(.vertical, JddSpace.s4)
        .frame(maxWidth: .infinity)
    }
}

private struct BarsCard: View {
    let data: ReportData
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        let maxCount = max(1, data.bars.max() ?? 0)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                Text("每月入册")
                    .font(JddFont.cardTitle)
                    .foregroundColor(c.text)
                Spacer(minLength: 0)
                Text("1 月 — 12 月")
                    .font(.system(size: 10, design: .monospaced))
                    .kerning(1.2)
                    .foregroundColor(c.text3)
            }
            .padding(.bottom, 14)

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<12, id: \.self) { i in
                    let v = data.bars[i]
                    let on = (i + 1 == data.peakMonth && v > 0)
                    let ratio = v > 0 ? Double(v) / Double(maxCount) : 0
                    let h = v > 0 ? max(3, CGFloat(ratio * 76)) : 2
                    RoundedRectangle(cornerRadius: 3)
                        .fill(
                            LinearGradient(
                                colors: v == 0
                                    ? [c.line, c.line]
                                    : (on ? [c.orange, c.orange.opacity(0.30)] : [c.blue, c.blue.opacity(0.30)]),
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: h)
                }
            }
            .frame(height: 76, alignment: .bottom)

            Spacer().frame(height: 5)
            HStack(spacing: 5) {
                ForEach(1...12, id: \.self) { i in
                    Text("\(i)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(c.text3)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 15)
        .padding(.bottom, 10)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))
    }
}

private struct NoteLine: View {
    let text: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .font(JddFont.caption)
            .foregroundColor(JddPalette.of(scheme).text3)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, JddSpace.pageH)
    }
}

private struct SpendChartCard: View {
    let data: ReportData
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                Text("花费随时间")
                    .font(JddFont.cardTitle)
                    .foregroundColor(c.text)
                Spacer(minLength: 0)
                Text("按月 · 元")
                    .font(.system(size: 10, design: .monospaced))
                    .kerning(1.2)
                    .foregroundColor(c.text3)
            }
            .padding(.bottom, 14)
            SpendChart(values: data.spendM)
                .frame(height: 104)
        }
        .padding(.horizontal, 14)
        .padding(.top, 15)
        .padding(.bottom, 10)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))
    }
}

/// 折线：左 38dp 给 ¥ 刻度，峰值橙点单独标出，其余为空心蓝点。
private struct SpendChart: View {
    let values: [Double]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        let maxV = max(1.0, values.max() ?? 0)
        let peak = (maxV > 0 ? values.firstIndex(of: maxV) : nil) ?? -1
        Canvas { ctx, size in
            let left: CGFloat = 38
            let right = size.width
            let top: CGFloat = 14
            let bottom: CGFloat = 74
            func x(_ i: Int) -> CGFloat { left + CGFloat(i) * (right - left) / 11 }
            func y(_ v: Double) -> CGFloat { bottom - CGFloat(v / maxV) * (bottom - top) }

            // 网格与刻度
            for v in [0.0, maxV / 2, maxV] {
                let yy = y(v)
                var line = Path()
                line.move(to: CGPoint(x: left, y: yy))
                line.addLine(to: CGPoint(x: right, y: yy))
                ctx.stroke(line, with: .color(c.line.opacity(v == 0 ? 0.28 : 0.10)), lineWidth: 1)
                let label = Text(JddNumber.moneyShort(v))
                    .font(.system(size: 9.5))
                    .foregroundColor(Color(hex: 0x66748A))
                ctx.draw(label, at: CGPoint(x: 0, y: yy), anchor: .leading)
            }

            // 面积
            var area = Path()
            area.move(to: CGPoint(x: x(0), y: y(values[0])))
            for i in 1..<12 { area.addLine(to: CGPoint(x: x(i), y: y(values[i]))) }
            area.addLine(to: CGPoint(x: right, y: bottom))
            area.addLine(to: CGPoint(x: left, y: bottom))
            area.closeSubpath()
            if #available(iOS 17.0, *) {
                ctx.fill(area, with: .linearGradient(
                    Gradient(colors: [c.blue.opacity(0.16), c.blue.opacity(0)]),
                    startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)
                ))
            } else {
                ctx.fill(area, with: .color(c.blue.opacity(0.08)))
            }

            // 折线
            var line = Path()
            line.move(to: CGPoint(x: x(0), y: y(values[0])))
            for i in 1..<12 { line.addLine(to: CGPoint(x: x(i), y: y(values[i]))) }
            ctx.stroke(line, with: .color(c.blue), lineWidth: 1.6)

            // 数据点
            for i in 0..<12 {
                if values[i] <= 0 { continue }
                let p = CGPoint(x: x(i), y: y(values[i]))
                if i == peak {
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(.white))
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(c.orange))
                } else {
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - 2.8, y: p.y - 2.8, width: 5.6, height: 5.6)), with: .color(.white))
                    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 2.8, y: p.y - 2.8, width: 5.6, height: 5.6)), with: .color(c.blue), lineWidth: 1.4)
                }
            }

            // 峰值标注
            if peak >= 0 {
                let pk = Text(JddNumber.moneyShort(maxV))
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(c.orangeDeep)
                ctx.draw(pk, at: CGPoint(x: x(peak), y: y(maxV) - 9), anchor: .center)
            }
            for i in 0..<12 {
                let label = Text("\(i + 1)")
                    .font(.system(size: 9.5))
                    .foregroundColor(i == peak ? c.orangeDeep : Color(hex: 0x66748A))
                ctx.draw(label, at: CGPoint(x: x(i), y: 94), anchor: .center)
            }
        }
    }
}

private struct MomentRow: View {
    let m: ReportMoment
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().stroke(c.orange.opacity(0.32), lineWidth: 1)
                Image(systemName: m.symbol)
                    .font(.system(size: 15))
                    .foregroundColor(c.orangeDeep)
            }
            .frame(width: 34, height: 34)
            .rotationEffect(.degrees(-6))
            VStack(alignment: .leading, spacing: 4) {
                Text(m.title)
                    .font(JddFont.cardTitle)
                    .foregroundColor(c.text)
                Text(m.body)
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .lineSpacing(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))
    }
}

private struct Stamp: View {
    let year: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            Circle().stroke(c.orange.opacity(0.46), lineWidth: 1.5)
            Circle().stroke(c.orange.opacity(0.46), lineWidth: 1).padding(4)
            VStack(spacing: 1) {
                Text("TraceDot · \(year)")
                    .font(.system(size: 6.5, design: .monospaced))
                    .kerning(1)
                Text("装订完成")
                    .font(.system(size: 12, weight: .semibold))
                Text("\(year).12.31")
                    .font(.system(size: 8, design: .monospaced))
            }
            .foregroundColor(c.orange.opacity(0.66))
        }
        .frame(width: 76, height: 76)
        .rotationEffect(.degrees(-8))
        .frame(maxWidth: .infinity)
    }
}

private struct AlbumFoot: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text("— 下一年，继续收集 —")
            .font(.system(size: 10, design: .monospaced))
            .kerning(1.4)
            .foregroundColor(JddPalette.of(scheme).text3)
            .frame(maxWidth: .infinity)
            .padding(.top, 26)
            .padding(.bottom, 6)
    }
}

// MARK: - 长图导出（对应安卓 GraphicsLayer 录制 + 分享）

enum ReportExport {

    @MainActor
    static func renderToPNG<V: View>(content: V, name: String) -> URL? {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(width: 390, height: nil)
        guard let image = renderer.uiImage, let data = image.pngData() else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("report", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("jidiandian-report-\(name)-\(Int(Date().timeIntervalSince1970)).png")
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
