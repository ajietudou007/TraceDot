import SwiftUI
import UIKit

// MARK: - 查询状态

@MainActor
class QueryTabState<T>: ObservableObject {
    @Published var loading = false
    @Published var data: T?
    @Published var title: String?
    @Published var error: String?
    private(set) var gen = 0

    @discardableResult
    func load() -> Int {
        loading = true
        error = nil
        title = nil
        gen += 1
        return gen
    }

    func ok(_ value: T, gen: Int) {
        if gen != self.gen { return }
        data = value
        loading = false
        error = nil
        title = nil
    }

    func fail(_ title: String, _ message: String, gen: Int) {
        if gen != self.gen { return }
        loading = false
        error = message
        self.title = title
    }

    func failNow(_ title: String, _ message: String) {
        gen += 1
        loading = false
        error = message
        self.title = title
    }
}

@MainActor
final class TrainQueryState: QueryTabState<RailGo.Train> {
    @Published var savedNo: String?
    @Published var queriedDate: String?

    func begin(_ date: String) -> Int {
        savedNo = nil
        queriedDate = date
        return load()
    }
}

@MainActor
final class StationQueryState: QueryTabState<RailGo.Station> {}

@MainActor
final class EmuQueryState: QueryTabState<[RailGo.EmuCar]> {
    @Published var info: RailGo.EmuInfo?
    @Published var infoLoading = false
    @Published var infoError: String?
    private var infoGen = 0

    override func load() -> Int {
        data = nil
        info = nil
        infoError = nil
        infoLoading = false
        return super.load()
    }

    func beginInfo() -> Int {
        infoLoading = true
        infoError = nil
        infoGen += 1
        return infoGen
    }

    func infoOk(_ value: RailGo.EmuInfo, gen: Int) {
        if gen != infoGen { return }
        info = value
        infoLoading = false
    }

    func infoFail(_ message: String, gen: Int) {
        if gen != infoGen { return }
        infoLoading = false
        infoError = message
    }
}

@MainActor
final class AtlasQueryState: QueryTabState<[RailGo.AtlasModel]> {
    @Published var open: RailGo.AtlasModel?

    override func load() -> Int {
        open = nil
        return super.load()
    }
}

@MainActor
final class QueryModel: ObservableObject {

    static let netPrefKey = "railgo.net_allowed"

    @Published var allowed: Bool
    @Published var tab = 0
    @Published var date: String
    @Published var code = ""
    @Published var stationName = ""
    @Published var emuKw = ""
    @Published var atlasKw = ""
    @Published var showDatePicker = false

    let trainState = TrainQueryState()
    let stationState = StationQueryState()
    let emuState = EmuQueryState()
    let atlasState = AtlasQueryState()

    init() {
        allowed = UserDefaults.standard.bool(forKey: Self.netPrefKey)
        date = Self.todayIso()
    }

    static func todayIso() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    func allowNet() {
        UserDefaults.standard.set(true, forKey: Self.netPrefKey)
        allowed = true
    }

    func queryTrain(_ raw: String) {
        let c = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        code = c
        if c.isEmpty {
            trainState.failNow("请输入车次号", "请输入车次号，如 G1、D2281、K404。")
            return
        }
        let d = date
        let token = trainState.begin(d)
        Task {
            do {
                let t = try await RailGo.train(c, date: d)
                trainState.ok(t, gen: token)
            } catch let e as RailGo.RailError {
                trainState.fail(e.title, e.message, gen: token)
            } catch {
                trainState.fail("查询失败", "查询失败，请稍后重试。", gen: token)
            }
        }
    }

    func queryStation() {
        let raw = stationName.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            stationState.failNow("请输入车站", "请输入车站名称，如 北京南、上海虹桥。")
            return
        }
        let token = stationState.load()
        Task {
            do {
                let s = try await RailGo.station(raw)
                stationState.ok(s, gen: token)
            } catch let e as RailGo.RailError {
                stationState.fail(e.title, e.message, gen: token)
            } catch {
                stationState.fail("查询失败", "查询失败，请稍后重试。", gen: token)
            }
        }
    }

    func queryEmu() {
        let raw = emuKw.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            emuState.failNow("请输入车型或车组号", "请输入车型（CR400AF / CR400BF）或车组号（如 0101）。")
            return
        }
        let token = emuState.load()
        Task {
            do {
                let list = try await RailGo.emu(raw)
                emuState.ok(list, gen: token)
            } catch let e as RailGo.RailError {
                emuState.fail(e.title, e.message, gen: token)
            } catch {
                emuState.fail("查询失败", "查询失败，请稍后重试。", gen: token)
            }
        }
    }

    func queryAtlas() {
        let raw = atlasKw.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            atlasState.failNow("请输入车型", "请输入车型编号或名称，如 CR400AF / CR400BF。")
            return
        }
        let token = atlasState.load()
        Task {
            do {
                let list = try await RailGo.atlas(raw)
                atlasState.ok(list, gen: token)
            } catch let e as RailGo.RailError {
                atlasState.fail(e.title, e.message, gen: token)
            } catch {
                atlasState.fail("查询失败", "查询失败，请稍后重试。", gen: token)
            }
        }
    }

    func openEmuInfo(_ id: String) {
        let token = emuState.beginInfo()
        Task {
            do {
                let info = try await RailGo.emuInfo(id)
                emuState.infoOk(info, gen: token)
            } catch let e as RailGo.RailError {
                emuState.infoFail(e.message, gen: token)
            } catch {
                emuState.infoFail("档案加载失败，请稍后重试。", gen: token)
            }
        }
    }
}

// MARK: - 页面

/// 铁路查询（S14）：车次 / 车站大屏 / 动车组 / 列车图鉴 四 tab。
struct RailQueryView: View {

    let onBack: () -> Void

    @Environment(\.colorScheme) private var scheme
    @StateObject private var model = QueryModel()

    private static let tabs: [(String, String)] = [
        ("车次", "train.side.front.car"),
        ("车站", "building.columns"),
        ("动车组", "tram.fill"),
        ("图鉴", "photo.on.rectangle"),
    ]

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            c.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                // 页头
                HStack(spacing: 10) {
                    JddIconButton(icon: JddIcon.chevronLeft, desc: "返回", tint: c.navy) { onBack() }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("铁路查询")
                            .font(JddFont.sectionTitle)
                            .foregroundColor(c.text)
                        Text("时刻表 · 车站大屏 · 动车组 · 列车图鉴")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)

                // tab 栏
                HStack(spacing: 0) {
                    ForEach(Self.tabs.indices, id: \.self) { i in
                        let on = model.tab == i
                        Button {
                            model.tab = i
                        } label: {
                            VStack(spacing: 4) {
                                HStack(spacing: 4) {
                                    Image(systemName: Self.tabs[i].1)
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(Self.tabs[i].0)
                                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                                }
                                .foregroundColor(on ? c.blueDeep : c.text2)
                                .frame(maxWidth: .infinity)
                                Capsule()
                                    .fill(on ? c.blueDeep : Color.clear)
                                    .frame(width: 26, height: 3)
                            }
                            .frame(height: 36)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(c.line2).frame(height: 1)
                }
                .padding(.bottom, 2)

                TabView(selection: $model.tab) {
                    TrainTab(model: model, state: model.trainState)
                        .tag(0)
                    StationTab(model: model, state: model.stationState)
                        .tag(1)
                    EmuTab(model: model, state: model.emuState)
                        .tag(2)
                    AtlasTab(model: model, state: model.atlasState)
                        .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }

            if !model.allowed {
                NetGate(onLater: onBack, onAgree: { model.allowNet() })
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $model.showDatePicker) {
            RailDatePicker(date: model.date) { picked in
                model.date = picked
                if !model.trainState.loading && model.trainState.data != nil && !model.code.isEmpty {
                    model.queryTrain(model.code)
                }
            }
        }
    }
}

// MARK: - 网络提示门禁（对应 NetGate.kt：首次联网前说明用途）

private struct NetGate: View {
    let onLater: () -> Void
    let onAgree: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            Color.black.opacity(0.42).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Text("RailGo 开放数据联网提示")
                    .font(JddFont.sectionTitle)
                    .foregroundColor(c.text)
                Spacer().frame(height: 8)
                Text("查询车次、车站大屏与车型图集，会把关键词发送给 RailGo 开放数据（rg-api / data / emu.railgo.zenglingkun.cn）及第三方公开图鉴服务（train.idcmoss.cn）；不会上传本机票根或其他资料。")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .lineSpacing(5)
                Spacer().frame(height: 16)
                JddButton(title: "同意并继续查询") { onAgree() }
                Spacer().frame(height: 9)
                JddButton(title: "返回", kind: .secondary) { onLater() }
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 18).fill(c.surface))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(c.line, lineWidth: 1))
            .padding(.horizontal, 26)
        }
    }
}

/// 日期选择（对应 DatePicker.kt：默认今天，可改任意日期；按新日期重查）。
private struct RailDatePicker: View {
    let date: String
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var selected: Date = Date()

    private static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    var body: some View {
        let c = JddPalette.of(scheme)
        NavigationStack {
            VStack(spacing: 12) {
                DatePicker("查询日期", selection: $selected, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(c.blue)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                JddButton(title: "按这一天重查") {
                    onPick(Self.fmt.string(from: selected))
                    dismiss()
                }
                .padding(.horizontal, 16)
                JddButton(title: "今天", kind: .secondary) {
                    onPick(Self.fmt.string(from: Date()))
                    dismiss()
                }
                .padding(.horizontal, 16)
            }
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("选择日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            if let d = Self.fmt.date(from: date) { selected = d }
        }
    }
}

// MARK: - 车次 tab

private struct TrainTab: View {
    @ObservedObject var model: QueryModel
    @ObservedObject var state: TrainQueryState
    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var saveNote: String?

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                QCard(title: "查车次时刻表", en: "TIMETABLE") {
                    Spacer().frame(height: 10)
                    QField(title: "车次号", placeholder: "如 G1 / D2281 / K404", text: Binding(
                        get: { model.code },
                        set: { model.code = $0.uppercased() }
                    ), keyboard: .asciiCapable) {
                        model.queryTrain(model.code)
                    }
                    Spacer().frame(height: 10)
                    QDateButton(date: model.date) { model.showDatePicker = true }
                    Spacer().frame(height: 11)
                    QPrimaryButton("查询时刻表", loading: state.loading) {
                        model.queryTrain(model.code)
                    }
                    Spacer().frame(height: 8)
                    QHint("时刻表来自 RailGo 开放数据，站点里程多数时候能取到；取不到的不显示。")
                }

                if state.loading {
                    QLoadingCard(model.code, "时刻表")
                } else if state.error != nil {
                    QErrorCard(title: state.title ?? "查询失败", message: state.error ?? "")
                } else if let train = state.data {
                    // 概览
                    QCard(title: "\(train.numberFull)", en: train.kind) {
                        Text("\(train.from) → \(train.to)")
                            .font(JddFont.detailTitle)
                            .foregroundColor(c.text)
                        Spacer().frame(height: 10)
                        RailLine(stops: train.stops, from: train.from, to: train.to)
                            .frame(height: 54)
                        Spacer().frame(height: 8)
                        HStack(spacing: 0) {
                            QInfoCell("全程耗时", fmtSpend(train.spendMin), c)
                            QInfoCell("担当", train.runner, c)
                            QInfoCell("配属", train.depot, c)
                        }
                        Spacer().frame(height: 8)
                        Text("车组 \(train.car) · 开行 \(train.rundays)")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                        if let d = state.queriedDate {
                            Text("查询日期 \(d) · 经停 \(train.stops.count) 站")
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                                .padding(.top, 3)
                        }
                    }
                    QCard(title: "时刻表", en: "STOPS") {
                        Spacer().frame(height: 6)
                        // 表头
                        HStack(spacing: 4) {
                            Text("#").frame(width: 22, alignment: .leading)
                            Text("站名").frame(maxWidth: .infinity, alignment: .leading)
                            Text("到达").frame(width: 42, alignment: .trailing)
                            Text("出发").frame(width: 42, alignment: .trailing)
                            Text("停").frame(width: 26, alignment: .trailing)
                            Text("里程").frame(width: 44, alignment: .trailing)
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(c.text3)
                        .padding(.vertical, 6)
                        Rectangle().fill(c.line).frame(height: 1)
                        ForEach(train.stops.indices, id: \.self) { i in
                            let s = train.stops[i]
                            let isFirst = i == 0
                            let isLast = i == train.stops.count - 1
                            VStack(spacing: 0) {
                                HStack(spacing: 4) {
                                    Text("\(i + 1)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(c.text3)
                                        .frame(width: 22, alignment: .leading)
                                    Text(s.station)
                                        .font(.system(size: 12, weight: isFirst || isLast ? .semibold : .regular))
                                        .foregroundColor(isFirst || isLast ? c.blueDeep : c.text)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(s.arrive == "----" ? "—" : s.arrive)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(c.text)
                                        .frame(width: 42, alignment: .trailing)
                                    Text(s.depart == "----" ? "—" : s.depart)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(c.text)
                                        .frame(width: 42, alignment: .trailing)
                                    Text(s.stopMin > 0 ? "\(s.stopMin)" : (isLast || isFirst ? "" : "—"))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(c.text2)
                                        .frame(width: 26, alignment: .trailing)
                                    Text(s.km.map { fmtKm($0) } ?? "—")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(c.text2)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                .padding(.vertical, 8)
                                if let day = s.day { Text(day).font(.system(size: 9, weight: .semibold)).foregroundColor(JddPalette.of(scheme).orangeDeep) }
                                if s.delay != "—" && s.delay != "正点" {
                                    Spacer().frame(height: 0)
                                }
                                if i < train.stops.count - 1 {
                                    Rectangle().fill(c.line2).frame(height: 1)
                                }
                            }
                        }
                    }
                    QCard(title: "存成票根", en: "SAVE") {
                        Spacer().frame(height: 10)
                        QPrimaryButton(state.savedNo == train.no ? "已存入珍藏册 ✓" : "存成票根", loading: false, enabled: state.savedNo != train.no) {
                            let record = toRecord(train)
                            app.tickets.save([record])
                            state.savedNo = train.no
                            showToast("已按时刻表快照存成票根", c)
                        }
                        Spacer().frame(height: 8)
                        QHint("按时刻表快照存成票根（status / note 标为查询快照）；票价留空，稍后可在珍藏册修改。")
                    }
                }
                Spacer().frame(height: 24)
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) {
            if let saveNote {
                JddToastBanner(text: saveNote).padding(.bottom, 20)
            }
        }
    }

    private func showToast(_ text: String, _ c: JddPalette) {
        saveNote = text
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if saveNote == text { saveNote = nil }
        }
    }

    private func toRecord(_ t: RailGo.Train) -> TicketRecord {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var r = TicketRecord()
        r.id = "rail-\(now)"
        r.kind = "火车"
        r.mode = "train"
        r.train = t.no
        r.from = t.from
        r.to = t.to
        r.fromCity = t.from
        r.toCity = t.to
        r.city = t.to
        r.title = "\(t.from) → \(t.to)"
        r.date = state.queriedDate ?? model.date
        if let first = t.stops.first, first.depart != "----" { r.dep = first.depart }
        if let last = t.stops.last, last.arrive != "----" { r.arr = last.arrive }
        if let km = t.stops.last?.km { r.km = km }
        r.status = "RailGo 时刻表快照"
        r.note = "\(t.no) · \(t.stops.count) 站 · 全程 \(fmtSpend(t.spendMin))"
        r.createdAt = now
        r.updatedAt = now
        r.addedAt = now
        return r
    }
}

// MARK: - 车站 tab

private struct StationTab: View {
    @ObservedObject var model: QueryModel
    @ObservedObject var state: StationQueryState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                QCard(title: "查车站资料 + 大屏", en: "STATION") {
                    Spacer().frame(height: 10)
                    QField(title: "车站名称", placeholder: "如 北京南 / 上海虹桥", text: $model.stationName, keyboard: .default) {
                        model.queryStation()
                    }
                    Spacer().frame(height: 11)
                    QPrimaryButton("查询车站", loading: state.loading) {
                        model.queryStation()
                    }
                    Spacer().frame(height: 8)
                    QHint("一次返回：三字码 / 拼音 / 电报码 / 所属铁路局 / 同城车站 / 车站大屏。")
                }

                if state.loading {
                    QLoadingCard(model.stationName, "车站资料")
                } else if state.error != nil {
                    QErrorCard(title: state.title ?? "车站详情失败", message: state.error ?? "")
                } else if let st = state.data {
                    QCard(title: st.name, en: "电报码 \(st.telecode)") {
                        Spacer().frame(height: 8)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                  alignment: .leading, spacing: 9) {
                            QKv("拼音", st.pinyin, c)
                            QKv("拼音三字码", st.triple, c)
                            QKv("所属铁路局", st.bureau, c)
                            QKv("所属车务段", st.belong, c)
                            QKv("所在城市", st.city, c)
                            QKv("所在省份", st.province, c)
                            QKv("车站等级", st.level, c)
                            QKv("同城车站", st.sameCity.isEmpty ? "—" : st.sameCity.joined(separator: "、"), c)
                        }
                    }
                    if !st.big.isEmpty || !st.bigNote.isEmpty {
                        QCard(title: "车站大屏", en: "\(st.big.count) 条") {
                            if st.big.isEmpty {
                                Text(st.bigNote.isEmpty ? "当前无列车候车信息" : st.bigNote)
                                    .font(JddFont.bodySm)
                                    .foregroundColor(c.text3)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                            } else {
                                Spacer().frame(height: 6)
                                HStack(spacing: 4) {
                                    Text("车次").frame(width: 66, alignment: .leading)
                                    Text("始发 → 终到").frame(maxWidth: .infinity, alignment: .leading)
                                    Text("状态").frame(width: 58, alignment: .trailing)
                                    Text("时间").frame(width: 40, alignment: .trailing)
                                }
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(c.text3)
                                .padding(.vertical, 6)
                                Rectangle().fill(c.line).frame(height: 1)
                                ForEach(st.big) { row in
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 4) {
                                            Text(row.no)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundColor(c.blueDeep)
                                                .frame(width: 66, alignment: .leading)
                                            Text(row.seg)
                                                .font(.system(size: 11))
                                                .foregroundColor(c.text)
                                                .lineLimit(1)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                            Text(row.status)
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundColor(c.text)
                                                .lineLimit(1)
                                                .frame(width: 58, alignment: .trailing)
                                            Text(row.time)
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundColor(c.text2)
                                                .frame(width: 40, alignment: .trailing)
                                        }
                                        if !row.port.isEmpty {
                                            Text("检票口：\(row.port)")
                                                .font(.system(size: 10))
                                                .foregroundColor(c.text3)
                                        }
                                    }
                                    .padding(.vertical, 8)
                                    Rectangle().fill(c.line2).frame(height: 1)
                                }
                                Spacer().frame(height: 6)
                                QHint("大屏为实时快照（最多 40 条），点车次可跳到时刻表查询。")
                            }
                        }
                    }
                    if !st.trains.isEmpty {
                        QCard(title: "经停车次", en: "\(st.trains.count) 趟") {
                            Spacer().frame(height: 10)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 7, alignment: .leading)],
                                      alignment: .leading, spacing: 7) {
                                ForEach(st.trains, id: \.self) { no in
                                    Button {
                                        model.tab = 0
                                        model.queryTrain(no)
                                    } label: {
                                        Text(no)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(c.text)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 28)
                                            .background(RoundedRectangle(cornerRadius: 8).fill(c.bg))
                                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(c.line, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Spacer().frame(height: 8)
                            QHint("点车次跳到「车次」并查询该车次在该站的开行时刻。")
                        }
                    }
                }
                Spacer().frame(height: 24)
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - 动车组 tab

private struct EmuTab: View {
    @ObservedObject var model: QueryModel
    @ObservedObject var state: EmuQueryState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                QCard(title: "查动车组", en: "EMU") {
                    Spacer().frame(height: 10)
                    QField(title: "车型或车组号", placeholder: "如 CR400AF / 0101", text: Binding(
                        get: { model.emuKw },
                        set: { model.emuKw = $0.uppercased() }
                    ), keyboard: .asciiCapable) {
                        model.queryEmu()
                    }
                    Spacer().frame(height: 11)
                    QPrimaryButton("查询车组", loading: state.loading) {
                        model.queryEmu()
                    }
                    Spacer().frame(height: 8)
                    QHint("纯数字按车组号查（如 0101），其它按车型查（如 CR400AF、CR400BF、CR200J）。")
                }

                if state.loading {
                    QLoadingCard(model.emuKw, "车组")
                } else if state.error != nil {
                    QErrorCard(title: state.title ?? "查询失败", message: state.error ?? "")
                } else if let list = state.data {
                    let groups = Dictionary(grouping: list, by: { $0.model })
                    let orderedModels = list.map { $0.model }.reduce(into: [String]()) { acc, m in if !acc.contains(m) { acc.append(m) } }
                    let listTitle = list.count == 1 ? list[0].model : "共 \(list.count) 组 · \(orderedModels.count) 个车型"
                    QCard(title: "车组列表", en: listTitle) {
                        Spacer().frame(height: 8)
                        ForEach(orderedModels, id: \.self) { m in
                            let children = groups[m] ?? []
                            Text("\(m)（\(children.count)）")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(c.text2)
                                .padding(.top, 6)
                                .padding(.bottom, 2)
                            ForEach(children) { item in
                                Button {
                                    model.openEmuInfo(item.id)
                                } label: {
                                    HStack(spacing: 6) {
                                        Text("车组 \(item.id)")
                                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                            .foregroundColor(c.text)
                                        Text("\(item.bureau) · \(item.depot)")
                                            .font(JddFont.caption)
                                            .foregroundColor(c.text3)
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                        Image(systemName: JddIcon.chevronRight)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(c.text3)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 9)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(c.bg))
                                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(c.line, lineWidth: 1))
                                    .padding(.vertical, 3)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if state.infoLoading {
                    QCard(title: "车组档案", en: "PROFILE") {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在加载车组档案…").font(JddFont.bodySm).foregroundColor(c.text3)
                        }
                        .padding(.vertical, 10)
                    }
                } else if let infoError = state.infoError, !infoError.isEmpty {
                    QCard(title: "车组档案", en: "PROFILE") {
                        Text(infoError).font(JddFont.bodySm).foregroundColor(c.danger).padding(.vertical, 6)
                    }
                } else if let info = state.info {
                    QCard(title: "车组档案 · \(info.id)", en: "PROFILE") {
                        Spacer().frame(height: 8)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                                  alignment: .leading, spacing: 9) {
                            QKv("车型", info.model, c)
                            QKv("车种", info.subModel.isEmpty ? "—" : info.subModel, c)
                            QKv("配属局", info.bureau, c)
                            QKv("动车所", info.depot, c)
                            QKv("制造厂商", info.mf, c)
                            QKv("出厂年月", info.month, c)
                            QKv("一等座电动腿靠", info.first, c)
                            QKv("商务座类型", info.biz, c)
                            QKv("卫生间状态", info.toilet, c)
                            QKv("插座位置", info.socket, c)
                            QKv("是否公网", info.publicGroup, c)
                        }
                        if !info.note.isEmpty {
                            Spacer().frame(height: 8)
                            QHint(info.note)
                        }
                    }
                }
                Spacer().frame(height: 24)
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - 通用组件

struct QCard<Content: View>: View {
    let title: String
    var en: String = ""
    let content: () -> Content
    @Environment(\.colorScheme) private var scheme

    init(title: String, en: String = "", @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.en = en
        self.content = content
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .kerning(0.6)
                    .foregroundColor(c.text)
                if !en.isEmpty {
                    Text(en)
                        .font(JddFont.eyebrow)
                        .kerning(1.2)
                        .foregroundColor(c.text3)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
    }
}

struct QField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    let onSubmit: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(JddFont.caption)
                .foregroundColor(c.text3)
            TextField(placeholder, text: $text)
                .font(JddFont.body)
                .foregroundColor(c.text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { onSubmit() }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 11).fill(c.bg))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(c.line2, lineWidth: 1))
        }
    }
}

struct QDateButton: View {
    let date: String
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(c.text3)
                Text("查询日期")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                Spacer(minLength: 0)
                Text(date)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundColor(c.text)
                Image(systemName: JddIcon.chevronRight)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(c.text3)
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 11).fill(c.bg))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(c.line2, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct QPrimaryButton: View {
    let title: String
    var loading: Bool = false
    var enabled: Bool = true
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    init(_ title: String, loading: Bool = false, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.loading = loading
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            HStack(spacing: 8) {
                if loading { ProgressView().tint(.white) }
                Text(title)
                    .font(JddFont.button)
                    .kerning(0.8)
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.blue))
            .opacity(enabled && !loading ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!enabled || loading)
    }
}

struct QHint: View {
    let text: String
    init(_ text: String) { self.text = text }
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .font(JddFont.caption)
            .foregroundColor(JddPalette.of(scheme).text3)
            .lineSpacing(4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct QLoadingCard: View {
    let keyword: String
    let what: String
    @Environment(\.colorScheme) private var scheme

    init(_ keyword: String, _ what: String) {
        self.keyword = keyword
        self.what = what
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 10) {
            ProgressView()
            Text("正在查询「\(keyword)」的\(what)…")
                .font(JddFont.bodySm)
                .foregroundColor(c.text2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
    }
}

struct QErrorCard: View {
    let title: String
    let message: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 13))
                    .foregroundColor(c.orange)
                Text(title)
                    .font(JddFont.sectionTitle)
                    .foregroundColor(c.text)
            }
            Text(message)
                .font(JddFont.bodySm)
                .foregroundColor(c.text2)
                .lineSpacing(5)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))
    }
}

struct QInfoCell: View {
    let label: String
    let value: String
    let c: JddPalette

    init(_ label: String, _ value: String, _ c: JddPalette) {
        self.label = label
        self.value = value
        self.c = c
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(JddFont.caption)
                .foregroundColor(c.text3)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(c.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct QKv: View {
    let key: String
    let value: String
    let c: JddPalette

    init(_ key: String, _ value: String, _ c: JddPalette) {
        self.key = key
        self.value = value
        self.c = c
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text(key)
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(c.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct RailLine: View {
    let stops: [RailGo.Stop]
    let from: String
    let to: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Canvas { ctx, size in
            guard stops.count >= 2 else { return }
            let pad: CGFloat = 18
            let left = pad
            let right = size.width - pad
            let y: CGFloat = size.height * 0.34
            func x(_ i: Int) -> CGFloat {
                left + CGFloat(i) * (right - left) / CGFloat(stops.count - 1)
            }
            var base = Path()
            base.move(to: CGPoint(x: x(0), y: y))
            base.addLine(to: CGPoint(x: x(stops.count - 1), y: y))
            ctx.stroke(base, with: .color(c.line), lineWidth: 2)
            var active = Path()
            active.move(to: CGPoint(x: x(0), y: y))
            active.addLine(to: CGPoint(x: x(stops.count - 1), y: y))
            ctx.stroke(active, with: .color(c.blueDeep), lineWidth: 2)
            for i in stops.indices {
                let px = x(i)
                let dot = CGRect(x: px - 2.5, y: y - 2.5, width: 5, height: 5)
                ctx.fill(Path(ellipseIn: dot), with: .color(.white))
                ctx.stroke(Path(ellipseIn: dot), with: .color(c.blueDeep), lineWidth: 1.2)
            }
            let fCircle = CGRect(x: x(0) - 4, y: y - 4, width: 8, height: 8)
            ctx.fill(Path(ellipseIn: fCircle), with: .color(c.blueDeep))
            let tCircle = CGRect(x: x(stops.count - 1) - 4, y: y - 4, width: 8, height: 8)
            ctx.fill(Path(ellipseIn: tCircle), with: .color(c.orangeDeep))
            ctx.draw(Text(from).font(.system(size: 9, weight: .semibold)).foregroundColor(c.blueDeep),
                     at: CGPoint(x: x(0), y: y + 15), anchor: .topLeading)
            ctx.draw(Text(to).font(.system(size: 9, weight: .semibold)).foregroundColor(c.orangeDeep),
                     at: CGPoint(x: x(stops.count - 1), y: y + 15), anchor: .topTrailing)
        }
    }
}

// MARK: - 格式化

func fmtKm(_ v: Double) -> String {
    v == v.rounded() ? fmtInt(v) : String(format: "%.1f", v)
}

func fmtSpend(_ minutes: Int) -> String {
    if minutes <= 0 { return "—" }
    let h = minutes / 60
    let m = minutes % 60
    if h == 0 { return "\(m)分钟" }
    return "\(h)小时\(m > 0 ? "\(m)分" : "")"
}
