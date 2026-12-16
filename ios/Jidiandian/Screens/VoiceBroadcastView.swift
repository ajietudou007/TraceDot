import Combine
import SwiftUI

struct VbTemplatePair: Codable {
    var zh: String
    var en: String
}

/// 语音广播状态机：车站 / 车次 / 场景 / 模板 / 设置，行为照安卓 `VoiceBroadcastScreen.kt`。
@MainActor
final class VoiceBroadcastModel: ObservableObject {

    private static let prefs = "jdd_voice_broadcast"

    let engine = VoiceBroadcastEngine()

    @Published var tab = "board"
    @Published var stationName: String { didSet { save() } }
    @Published var stationCode: String { didSet { save() } }
    @Published var trains: [VoiceBroadcastData.Train] = []
    @Published var loading = false
    @Published var boardMsg = "先选择一个车站，自动拉取当日待发车次"
    @Published var selectedNum = ""
    @Published var trainKw = ""
    @Published var stationPicker = false
    @Published var stationKw = ""
    @Published var stationSugg: [VoiceBroadcastData.Station] = []
    @Published var searching = false
    @Published var autoRefresh: Bool { didSet { save() } }

    @Published var sceneId: String { didSet { save() } }
    @Published var platform: String { didSet { save() } }
    @Published var reason: String { didSet { save() } }
    @Published var extra = ""
    @Published var playEn: Bool { didSet { save() } }
    @Published var autoText = true
    @Published var scriptZh = ""
    @Published var scriptEn = ""

    @Published var templates: [String: VbTemplatePair] = [:]
    @Published var editingId = "boarding"
    @Published var editingZh = ""
    @Published var editingEn = ""

    @Published var voice: String { didSet { save() } }
    @Published var rate: Float { didSet { save() } }
    @Published var volume: Float { didSet { save() } }
    @Published var relayBase: String { didSet { save() } }
    @Published var bakerBase: String { didSet { save() } }
    @Published var reasonSetting: String = "设备故障"
    @Published var emerType: String { didSet { save() } }
    @Published var chimeStart: String { didSet { save() } }
    @Published var chimeEnd: String { didSet { save() } }

    @Published var toast: String?
    @Published var playing = false
    @Published var tip = ""

    private var stationSeq = 0
    private var boardSeq = 0
    private var toastTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    var selected: VoiceBroadcastData.Train? {
        trains.first { $0.num == selectedNum }
    }

    init() {
        let d = UserDefaults.standard
        stationName = d.string(forKey: "stationName") ?? ""
        stationCode = d.string(forKey: "stationCode") ?? ""
        autoRefresh = d.object(forKey: "autoRefresh") as? Bool ?? true
        sceneId = d.string(forKey: "scene") ?? "boarding"
        platform = d.string(forKey: "platform") ?? ""
        reason = d.string(forKey: "reason") ?? "设备故障"
        reasonSetting = d.string(forKey: "reason") ?? "设备故障"
        playEn = d.object(forKey: "playEn") as? Bool ?? true
        voice = d.string(forKey: "voice") ?? "local_auto"
        rate = d.object(forKey: "rate") as? Float ?? 0.95
        volume = d.object(forKey: "volume") as? Float ?? 0.85
        relayBase = d.string(forKey: "relayBase") ?? VoiceBroadcastData.defaultRelay
        bakerBase = d.string(forKey: "bakerBase") ?? ""
        emerType = d.string(forKey: "emerType") ?? "火情"
        chimeStart = d.string(forKey: "chimeStart") ?? "toa"
        chimeEnd = d.string(forKey: "chimeEnd") ?? "none"
        templates = Self.loadTemplates()

        engine.onToast = { [weak self] msg in
            Task { @MainActor in self?.showToast(msg) }
        }
        engine.$playing
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.playing = value }
            .store(in: &cancellables)
        engine.$tip
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.tip = value }
            .store(in: &cancellables)

        regen()
        Task { @MainActor in
            if !self.stationCode.isEmpty { await self.loadBoard() }
        }
    }

    // MARK: - 持久化

    private func save() {
        let d = UserDefaults.standard
        d.set(stationName, forKey: "stationName")
        d.set(stationCode, forKey: "stationCode")
        d.set(autoRefresh, forKey: "autoRefresh")
        d.set(sceneId, forKey: "scene")
        d.set(platform, forKey: "platform")
        d.set(reason, forKey: "reason")
        d.set(playEn, forKey: "playEn")
        d.set(voice, forKey: "voice")
        d.set(rate, forKey: "rate")
        d.set(volume, forKey: "volume")
        d.set(relayBase, forKey: "relayBase")
        d.set(bakerBase, forKey: "bakerBase")
        d.set(emerType, forKey: "emerType")
        d.set(chimeStart, forKey: "chimeStart")
        d.set(chimeEnd, forKey: "chimeEnd")
    }

    private static func loadTemplates() -> [String: VbTemplatePair] {
        guard let raw = UserDefaults.standard.string(forKey: "templates"), !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: VbTemplatePair].self, from: data) else {
            return [:]
        }
        return map
    }

    private func saveTemplates() {
        if let data = try? JSONEncoder().encode(templates),
           let text = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(text, forKey: "templates")
        }
    }

    func showToast(_ msg: String) {
        toast = msg
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled { toast = nil }
        }
    }

    // MARK: - 文案

    func tplOf(_ id: String) -> VbTemplatePair {
        if let t = templates[id] { return t }
        let s = VoiceBroadcastData.scene(id)
        return VbTemplatePair(zh: s.zh, en: s.en)
    }

    func values() -> [String: String] {
        let t = selected
        let from = t?.from ?? "—"
        let to = t?.to ?? "—"
        let gate = t?.gate ?? ""
        return [
            "train": t?.num ?? "G1234",
            "station": stationName,
            "stationEN": VoiceBroadcastData.enName(stationName),
            "from": from,
            "to": to,
            "fromEN": VoiceBroadcastData.enName(from),
            "toEN": VoiceBroadcastData.enName(to),
            "time": t?.time ?? "",
            "timeZh": VoiceBroadcastData.timeZh(t?.time ?? ""),
            "gate": gate.isEmpty ? "检票口" : gate,
            "gateEN": {
                let cleaned = gate.replacingOccurrences(of: "[^0-9A-Za-z]", with: "", options: .regularExpression)
                return cleaned.isEmpty ? "the ticket gate" : cleaned
            }(),
            "platform": platform.isEmpty ? "站台" : platform,
            "platformEN": "the platform",
            "delay": "\(((t?.delay ?? 0) > 0 ? (t?.delay ?? 0) : 15))",
            "reason": reason,
            "reasonEN": "technical reasons",
            "emerType": emerType,
            "emerTypeEn": "emergency",
            "emerArea": "候车厅",
        ]
    }

    func regen() {
        if !autoText { return }
        let v = values()
        let tpl = tplOf(sceneId)
        scriptZh = VoiceBroadcastData.fill(tpl.zh, v)
        scriptEn = VoiceBroadcastData.fill(tpl.en, v)
    }

    // MARK: - 车次看板

    func loadBoard() async {
        let code = stationCode
        if code.isEmpty { return }
        boardSeq += 1
        let seq = boardSeq
        loading = true
        boardMsg = "正在拉取 \(stationName) 的当日车次…"
        do {
            let list = try await VoiceBroadcastData.fetchBoard(code)
            if seq != boardSeq { return }
            trains = list
            if list.isEmpty {
                boardMsg = "该车站暂无待发车次"
            } else {
                let f = DateFormatter()
                f.locale = Locale(identifier: "zh_CN")
                f.dateFormat = "HH:mm"
                boardMsg = "已同步 \(list.count) 趟车次 · \(f.string(from: Date()))"
                if !list.contains(where: { $0.num == selectedNum }) {
                    selectedNum = list.first?.num ?? ""
                }
            }
        } catch {
            if seq != boardSeq { return }
            boardMsg = "车次拉取失败：\(error.localizedDescription)"
        }
        if seq == boardSeq { loading = false }
        regen()
    }

    func pickStation(_ s: VoiceBroadcastData.Station) {
        stationSeq += 1
        let seq = stationSeq
        stationName = s.name
        stationPicker = false
        stationKw = ""
        stationSugg = []
        selectedNum = ""
        trains = []
        engine.stop()
        if !s.telecode.isEmpty {
            stationCode = s.telecode
            Task { await loadBoard() }
        } else {
            stationCode = ""
            boardMsg = "正在解析 \(s.name) 车站代码…"
            Task {
                let list = await VoiceBroadcastData.searchStations(s.name)
                if seq != stationSeq { return }
                let hit = list.first { $0.name == s.name } ?? list.first
                if let hit {
                    stationName = hit.name
                    stationCode = hit.telecode
                    await loadBoard()
                } else {
                    boardMsg = "未找到车站「\(s.name)」"
                    showToast("未找到车站「\(s.name)」")
                }
            }
        }
    }

    func pickHotStation(_ name: String) async {
        stationSeq += 1
        let seq = stationSeq
        let list = await VoiceBroadcastData.searchStations(name)
        if seq != stationSeq { return }
        if let first = list.first {
            pickStation(first)
        } else {
            showToast("未找到车站「\(name)」")
        }
    }

    func searchStationsNow(_ kw: String) async {
        let q = kw.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            stationSugg = []
            searching = false
            return
        }
        try? await Task.sleep(nanoseconds: 280_000_000)
        if Task.isCancelled { return }
        if stationKw != kw { return }
        searching = true
        stationSugg = await VoiceBroadcastData.searchStations(q)
        searching = false
    }

    // MARK: - 播报

    func configureEngine() {
        engine.voice = voice
        engine.rate = rate
        engine.volume = volume
        engine.relayBase = relayBase
        engine.bakerBase = bakerBase
    }

    func broadcast(preview: Bool) {
        if !preview && selected == nil && autoText {
            showToast("请先在上方选择车次，再播放正式广播")
            return
        }
        configureEngine()
        let zhAll = [scriptZh, extra]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "。")
        let enAll = playEn ? scriptEn.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        engine.broadcast(preview: preview, zh: zhAll, en: enAll, playEn: playEn,
                         chimeStart: chimeStart, chimeEnd: chimeEnd)
    }

    func stopPlayback() {
        engine.stop()
        playing = false
        tip = ""
    }

    func previewChime(_ key: String) {
        configureEngine()
        stopPlayback()
        engine.previewChime(key)
    }

    func saveEditingTemplate() {
        templates[editingId] = VbTemplatePair(zh: editingZh, en: editingEn)
        saveTemplates()
        showToast("已保存")
        regen()
    }
}

// MARK: - 页面

struct VoiceBroadcastView: View {

    let onBack: () -> Void

    @StateObject private var model = VoiceBroadcastModel()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack(alignment: .bottom) {
            c.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                // 页头
                HStack(spacing: 10) {
                    JddIconButton(icon: JddIcon.chevronLeft, desc: "返回", tint: c.navy) { onBack() }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("语音广播")
                            .font(JddFont.sectionTitle)
                            .foregroundColor(c.text)
                        Text("车站播报 · 车次 · 模板 · 音色")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)

                VbTabs(current: model.tab) { model.tab = $0 }
                    .padding(.horizontal, 22)
                    .padding(.top, 4)
                    .padding(.bottom, 8)

                ScrollView {
                    LazyVStack(spacing: 12) {
                        if model.tab == "board" { boardTab(c) }
                        if model.tab == "templates" { templatesTab(c) }
                        if model.tab == "settings" { settingsTab(c) }

                        VStack(spacing: 4) {
                            Text("TraceDot · 车站语音广播")
                                .font(JddFont.caption)
                                .kerning(1.2)
                                .foregroundColor(c.text3)
                            Text("RailGo 车次 · 本机播报")
                                .font(JddFont.eyebrow)
                                .kerning(1.6)
                                .foregroundColor(c.text3.opacity(0.8))
                        }
                        .padding(.top, 18)
                        .padding(.bottom, 30)
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
            }

            if let toast = model.toast {
                JddToastBanner(text: toast)
                    .padding(.bottom, 28)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { model.regen() }
        .onChange(of: model.selectedNum) { _ in model.regen() }
        .onChange(of: model.sceneId) { _ in model.regen() }
        .onChange(of: model.platform) { _ in model.regen() }
        .onChange(of: model.reason) { _ in model.regen() }
        .onChange(of: model.extra) { _ in model.regen() }
        .onChange(of: model.autoText) { _ in model.regen() }
        .onChange(of: model.emerType) { _ in model.regen() }
        .task(id: model.stationCode) {
            if !model.stationCode.isEmpty { await model.loadBoard() }
        }
        .task(id: "auto-\(model.autoRefresh)-\(model.stationCode)") {
            guard model.autoRefresh, !model.stationCode.isEmpty else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if Task.isCancelled { break }
                if !model.stationCode.isEmpty && !model.loading { await model.loadBoard() }
            }
        }
        .task(id: "st-\(model.stationPicker)-\(model.stationKw)") {
            if !model.stationPicker { return }
            await model.searchStationsNow(model.stationKw)
        }
        .onChange(of: model.tab) { tab in
            if tab == "templates" && model.editingZh.isEmpty && model.editingEn.isEmpty {
                let tpl = model.tplOf(model.editingId)
                model.editingZh = tpl.zh
                model.editingEn = tpl.en
            }
        }
        .onDisappear { model.stopPlayback() }
        .sheet(isPresented: $model.stationPicker) {
            VbStationPicker(model: model)
        }
    }

    // MARK: - 看板

    @ViewBuilder
    private func boardTab(_ c: JddPalette) -> some View {
        // 播报车站
        VbCard(title: "播报车站", en: "STATION") {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.stationName.isEmpty ? "未选择车站" : model.stationName)
                        .font(JddFont.value)
                        .foregroundColor(model.stationName.isEmpty ? c.text3 : c.text)
                    Text(model.stationCode.isEmpty
                         ? "选择后自动拉取 RailGo 当日车次"
                         : "\(model.stationCode) · \(model.boardMsg)")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    VbMiniButton(title: "刷新") { Task { await model.loadBoard() } }
                    VbMiniButton(title: "选择车站", primary: true) { model.stationPicker = true }
                }
            }
            if model.stationName.isEmpty {
                Spacer().frame(height: 10)
                HStack(spacing: 8) {
                    ForEach(VoiceBroadcastData.hotStations.prefix(4), id: \.self) { n in
                        VbMiniButton(title: n) { Task { await model.pickHotStation(n) } }
                    }
                }
            }
        }

        // 当日待发车次
        VbCard(title: "当日待发车次", en: model.loading ? "SYNC" : "\(model.trains.count) 趟") {
            if model.trains.isEmpty {
                Text(model.loading ? "正在同步…" : "选择车站后，这里显示当日待发车次与检票口信息")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text3)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 12)
            } else {
                let kw = model.trainKw.trimmingCharacters(in: .whitespaces)
                let shown = kw.isEmpty ? model.trains : model.trains.filter { t in
                    t.num.localizedCaseInsensitiveContains(kw)
                        || t.from.localizedCaseInsensitiveContains(kw)
                        || t.to.localizedCaseInsensitiveContains(kw)
                        || t.gate.localizedCaseInsensitiveContains(kw)
                }
                TextField("车次 / 站名 / 检票口", text: $model.trainKw)
                    .jddInput()
                Spacer().frame(height: 8)
                if shown.isEmpty {
                    Text("没有匹配的车次")
                        .font(JddFont.bodySm)
                        .foregroundColor(c.text3)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(shown) { t in
                                VbTrainRow(train: t, selected: t.num == model.selectedNum) {
                                    model.selectedNum = t.num
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 290)
                    Spacer().frame(height: 6)
                    Text(shown.count > 5 ? "共 \(shown.count) 趟，最多显示 5 条，可在框内上下滑动" : "共 \(shown.count) 趟")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }
            }
        }

        // 广播场景
        let scene = VoiceBroadcastData.scene(model.sceneId)
        VbCard(title: "广播场景", en: "\(scene.no) \(scene.name)") {
            let count = VoiceBroadcastData.scenes.count
            ForEach(0..<((count + 1) / 2), id: \.self) { row in
                HStack(spacing: 8) {
                    VbSceneChip(scene: VoiceBroadcastData.scenes[row * 2], active: model.sceneId == VoiceBroadcastData.scenes[row * 2].id) {
                        model.sceneId = VoiceBroadcastData.scenes[row * 2].id
                        model.autoText = true
                        model.extra = ""
                    }
                    if row * 2 + 1 < count {
                        VbSceneChip(scene: VoiceBroadcastData.scenes[row * 2 + 1], active: model.sceneId == VoiceBroadcastData.scenes[row * 2 + 1].id) {
                            model.sceneId = VoiceBroadcastData.scenes[row * 2 + 1].id
                            model.autoText = true
                            model.extra = ""
                        }
                    } else {
                        Spacer(minLength: 0).frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 3)
            }
        }

        // 播报参数
        if let selected = model.selected {
            VbCard(title: "播报参数", en: selected.num) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("站台（可编辑）")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                        TextField("如 3", text: $model.platform).jddInput()
                    }
                    .frame(maxWidth: .infinity)
                    if model.sceneId == "delay" {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("晚点原因")
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                            TextField("晚点原因", text: Binding(
                                get: { model.reason },
                                set: { model.reason = $0; model.reasonSetting = $0 }
                            )).jddInput()
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("检票口（大屏）")
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                            Text(selected.gate.isEmpty ? "待定" : selected.gate)
                                .font(JddFont.body)
                                .foregroundColor(c.text2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .frame(height: 42)
                                .padding(.horizontal, 10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(c.surface2))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(c.line, lineWidth: 1))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                if model.sceneId == "emergency" {
                    Spacer().frame(height: 10)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("突发情况")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                        TextField("如 火情 / 停电", text: $model.emerType).jddInput()
                    }
                }
                Spacer().frame(height: 10)
                VStack(alignment: .leading, spacing: 4) {
                    Text("补充提示（可选，自动追加到广播稿）")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                    TextField("如 车厢调整", text: Binding(
                        get: { model.extra },
                        set: { model.extra = $0; model.autoText = true }
                    )).jddInput()
                }
            }
        }

        // 播报文本
        VbCard(title: "播报文本", en: model.autoText ? "自动生成" : "已手动编辑") {
            HStack(alignment: .center, spacing: 8) {
                Text(model.autoText ? "随车次与场景自动更新" : "已手动编辑，不再自动覆盖")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                Spacer(minLength: 0)
                VbMiniButton(title: "恢复模板") {
                    model.autoText = true
                    model.regen()
                }
            }
            Spacer().frame(height: 9)
            HStack {
                Text("中文广播")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(c.text2)
                Spacer()
                Text("\(model.scriptZh.count) 字")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
            }
            Spacer().frame(height: 5)
            VbTextArea(text: Binding(
                get: { model.scriptZh },
                set: { model.scriptZh = $0; model.autoText = false }
            ), height: 132)
            Spacer().frame(height: 9)
            HStack {
                Text("英文广播")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(c.text2)
                Spacer()
                Text("\(model.scriptEn.count) 字符")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
            }
            Spacer().frame(height: 5)
            VbTextArea(text: Binding(
                get: { model.scriptEn },
                set: { model.scriptEn = $0; model.autoText = false }
            ), height: 96)
        }

        // 控制区
        VStack(spacing: 8) {
            HStack(spacing: 9) {
                JddButton(title: "试听", kind: .secondary) { model.broadcast(preview: true) }
                    .frame(maxWidth: .infinity)
                JddButton(title: "播放广播") { model.broadcast(preview: false) }
                    .frame(maxWidth: .infinity)
                JddButton(title: "停止", kind: .secondary) { model.stopPlayback() }
                    .frame(maxWidth: .infinity)
            }
            HStack(spacing: 4) {
                Button {
                    model.playEn.toggle()
                } label: {
                    Image(systemName: model.playEn ? "checkmark.square.fill" : "square")
                        .font(.system(size: 17))
                        .foregroundColor(model.playEn ? c.blueDeep : c.text3)
                }
                .buttonStyle(.plain)
                Text("播放英文（先中文后英文）")
                    .font(JddFont.caption)
                    .foregroundColor(c.text2)
                Spacer(minLength: 0)
            }
            VbSlider(title: "音量", valueText: "\(Int(model.volume * 100))%", value: Binding(
                get: { Double(model.volume) },
                set: { model.volume = Float($0) }
            ), range: 0...1, step: 0.1)
            VbSlider(title: "语速", valueText: String(format: "%.2f×", model.rate), value: Binding(
                get: { Double(model.rate) },
                set: { model.rate = Float($0) }
            ), range: 0.6...1.4, step: 0.05)
            Spacer().frame(height: 6)
            Text(model.tip.isEmpty
                 ? (model.playing ? "正在播报…" : "开始/结束提示音、中英双语均按设置执行")
                 : model.tip)
                .font(JddFont.bodySm)
                .foregroundColor(model.tip.isEmpty ? c.text3 : c.blueDeep)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
    }

    // MARK: - 模板

    @ViewBuilder
    private func templatesTab(_ c: JddPalette) -> some View {
        VbCard(title: "模板选择", en: "TEMPLATE") {
            let count = VoiceBroadcastData.scenes.count
            ForEach(0..<((count + 1) / 2), id: \.self) { row in
                HStack(spacing: 8) {
                    VbSceneChip(scene: VoiceBroadcastData.scenes[row * 2], active: model.editingId == VoiceBroadcastData.scenes[row * 2].id) {
                        model.editingId = VoiceBroadcastData.scenes[row * 2].id
                        let tpl = model.tplOf(model.editingId)
                        model.editingZh = tpl.zh
                        model.editingEn = tpl.en
                    }
                    if row * 2 + 1 < count {
                        VbSceneChip(scene: VoiceBroadcastData.scenes[row * 2 + 1], active: model.editingId == VoiceBroadcastData.scenes[row * 2 + 1].id) {
                            model.editingId = VoiceBroadcastData.scenes[row * 2 + 1].id
                            let tpl = model.tplOf(model.editingId)
                            model.editingZh = tpl.zh
                            model.editingEn = tpl.en
                        }
                    } else {
                        Spacer(minLength: 0).frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 3)
            }
        }

        let editingScene = VoiceBroadcastData.scene(model.editingId)
        VbCard(title: "编辑模板 · \(editingScene.name)", en: "EDIT") {
            Text("可用占位符：{train} {station} {from} {to} {time} {timeZh} {gate} {platform} {delay} {reason}")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .lineSpacing(5)
            Spacer().frame(height: 9)
            Text("中文模板").font(JddFont.caption).foregroundColor(c.text3)
            Spacer().frame(height: 5)
            VbTextArea(text: $model.editingZh, height: 150)
            Spacer().frame(height: 9)
            Text("英文模板").font(JddFont.caption).foregroundColor(c.text3)
            Spacer().frame(height: 5)
            VbTextArea(text: $model.editingEn, height: 110)
            Spacer().frame(height: 11)
            HStack(spacing: 9) {
                JddButton(title: "恢复默认", kind: .secondary) {
                    let s = VoiceBroadcastData.scene(model.editingId)
                    model.editingZh = s.zh
                    model.editingEn = s.en
                }
                JddButton(title: "保存模板") { model.saveEditingTemplate() }
            }
        }
    }

    // MARK: - 设置

    @ViewBuilder
    private func settingsTab(_ c: JddPalette) -> some View {
        VbCard(title: "语音引擎", en: "VOICE") {
            let voices: [(String, String, String)] = [
                ("local_auto", "1", "端侧离线"), ("light", "2", "轻量离线"), ("baker", "3", "标贝女声"),
                ("relay_xiaoxiao", "4", "晓晓"), ("relay_yunxi", "5", "云希"), ("relay_xiaoyi", "6", "晓伊"),
                ("en_aria", "7", "英文 Aria"),
            ]
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { col in
                        let idx = row * 3 + col
                        if idx < voices.count {
                            let v = voices[idx]
                            let active = v.0 == model.voice || (v.0 == "light" && model.voice == "piper")
                            VbEngineChip(no: v.1, label: v.2, active: active) { model.voice = v.0 }
                        } else {
                            Spacer(minLength: 0).frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            Spacer().frame(height: 6)
            Text("iOS 端由系统 AVSpeechSynthesizer（zh-CN）合成离线语音；在线音色走 \(VoiceBroadcastData.defaultRelay) 中继，失败回退系统语音。")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .lineSpacing(5)
            Spacer().frame(height: 14)
            VbSlider(title: "音量", valueText: "\(Int(model.volume * 100))%", value: Binding(
                get: { Double(model.volume) },
                set: { model.volume = Float($0) }
            ), range: 0...1, step: 0.1)
            VbSlider(title: "语速", valueText: String(format: "%.2f×", model.rate), value: Binding(
                get: { Double(model.rate) },
                set: { model.rate = Float($0) }
            ), range: 0.6...1.4, step: 0.05)
        }

        VbCard(title: "广播提示音", en: "CHIME") {
            Text("开始提示音").font(JddFont.caption).foregroundColor(c.text3)
            Spacer().frame(height: 6)
            chimeGrid(VoiceBroadcastData.startChimes, selected: model.chimeStart, c: c) { key in
                model.chimeStart = key
                model.previewChime(key)
            }
            Spacer().frame(height: 12)
            Text("结束提示音").font(JddFont.caption).foregroundColor(c.text3)
            Spacer().frame(height: 6)
            chimeGrid(VoiceBroadcastData.endChimes, selected: model.chimeEnd, c: c) { key in
                model.chimeEnd = key
                model.previewChime(key)
            }
            Spacer().frame(height: 6)
            Text("四音提示音为现场合成（G#4→C#5→D#5→G#5）；其余车站提示音资源未随 iOS 包投递，选择后仅提示不播放。")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .lineSpacing(5)
        }

        VbCard(title: "服务地址", en: "SERVICE") {
            VStack(alignment: .leading, spacing: 4) {
                Text("在线中继").font(JddFont.caption).foregroundColor(c.text3)
                TextField(VoiceBroadcastData.defaultRelay, text: $model.relayBase).jddInput()
            }
            if model.voice == "baker" {
                Spacer().frame(height: 10)
                VStack(alignment: .leading, spacing: 4) {
                    Text("标贝离线服务（电脑局域网）").font(JddFont.caption).foregroundColor(c.text3)
                    TextField("http://192.168.1.10:5003", text: $model.bakerBase).jddInput()
                }
            }
        }

        VbCard(title: "数据与默认值", en: "DATA") {
            HStack {
                Text("自动刷新车次（60 秒）")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                Spacer()
                Toggle("", isOn: $model.autoRefresh)
                    .labelsHidden()
                    .tint(c.blueDeep)
            }
            Spacer().frame(height: 10)
            VStack(alignment: .leading, spacing: 4) {
                Text("默认晚点原因").font(JddFont.caption).foregroundColor(c.text3)
                TextField("设备故障", text: Binding(
                    get: { model.reasonSetting },
                    set: { model.reasonSetting = $0; model.reason = $0 }
                )).jddInput()
            }
            Spacer().frame(height: 10)
            VStack(alignment: .leading, spacing: 4) {
                Text("默认突发情况").font(JddFont.caption).foregroundColor(c.text3)
                TextField("火情", text: $model.emerType).jddInput()
            }
        }
    }

    @ViewBuilder
    private func chimeGrid(_ list: [VoiceBroadcastData.Chime], selected: String, c: JddPalette,
                           onPick: @escaping (String) -> Void) -> some View {
        let rows = (list.count + 1) / 2
        ForEach(0..<rows, id: \.self) { row in
            HStack(spacing: 8) {
                VbPill(label: list[row * 2].label, active: selected == list[row * 2].key) {
                    onPick(list[row * 2].key)
                }
                if row * 2 + 1 < list.count {
                    VbPill(label: list[row * 2 + 1].label, active: selected == list[row * 2 + 1].key) {
                        onPick(list[row * 2 + 1].key)
                    }
                } else {
                    Spacer(minLength: 0).frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 3)
        }
    }
}

// MARK: - 组件

private struct VbTabs: View {
    let current: String
    let onPick: (String) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        let tabs: [(String, String)] = [("board", "看板"), ("templates", "模板"), ("settings", "设置")]
        HStack(spacing: 4) {
            ForEach(tabs.indices, id: \.self) { i in
                let t = tabs[i]
                let on = t.0 == current
                Button { onPick(t.0) } label: {
                    Text(t.1)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(on ? .white : c.text)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 9).fill(on ? c.blue : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 13).fill(c.bg))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(c.line, lineWidth: 1))
    }
}

private struct VbCard<Content: View>: View {
    let title: String
    let en: String
    let content: () -> Content
    @Environment(\.colorScheme) private var scheme

    init(title: String, en: String = "", @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.en = en
        self.content = content
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                JddSectionHead(title: title)
                if !en.isEmpty {
                    Text(en)
                        .font(JddFont.eyebrow)
                        .kerning(1.2)
                        .foregroundColor(c.text3)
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

private struct VbMiniButton: View {
    let title: String
    var primary: Bool = false
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(primary ? .white : c.text)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9).fill(primary ? c.blue : c.surface2))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(primary ? Color.clear : c.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct VbSceneChip: View {
    let scene: VoiceBroadcastData.Scene
    let active: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            HStack(spacing: 6) {
                Text(scene.no)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(active ? .white.opacity(0.8) : c.text3)
                Text(scene.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(active ? .white : c.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 10).fill(active ? c.blue : c.surface2))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? Color.clear : c.line2, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct VbEngineChip: View {
    let no: String
    let label: String
    let active: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            HStack(spacing: 4) {
                Text(no)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(active ? .white.opacity(0.8) : c.text3)
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(active ? .white : c.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 10).fill(active ? c.blue : c.surface2))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? Color.clear : c.line2, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct VbPill: View {
    let label: String
    let active: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(active ? .white : c.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 10).fill(active ? c.blue : c.surface2))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? Color.clear : c.line2, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct VbTrainRow: View {
    let train: VoiceBroadcastData.Train
    let selected: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var statusColor: (JddPalette) -> Color {
        { c in
            switch train.statusClass {
            case "stop": return c.danger
            case "check": return c.blueDeep
            case "late": return c.orangeDeep
            case "arrive": return c.ok
            default: return c.text3
            }
        }
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(train.time.isEmpty ? "--:--" : train.time)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundColor(c.text)
                        .frame(width: 44, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(train.num)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(c.text)
                            if train.delay > 0 {
                                Text("晚\(train.delay)分")
                                    .font(JddFont.caption)
                                    .foregroundColor(c.orangeDeep)
                            }
                        }
                        Text("\(train.from) → \(train.to)")
                            .font(JddFont.caption)
                            .foregroundColor(c.text2)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(train.statusText)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(statusColor(c))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(statusColor(c).opacity(0.12)))
                        if !train.gate.isEmpty {
                            Text(train.gate)
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12).fill(selected ? c.blueSoft : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? c.blue.opacity(0.5) : c.line2, lineWidth: 1))
                .padding(.vertical, 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct VbTextArea: View {
    @Binding var text: String
    let height: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        TextEditor(text: $text)
            .font(JddFont.bodySm)
            .foregroundColor(c.text)
            .scrollContentBackground(.hidden)
            .padding(6)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 10).fill(c.surface))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(c.line, lineWidth: 1))
    }
}

private struct VbSlider: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(spacing: 2) {
            HStack {
                Text(title)
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                Spacer()
                Text(valueText)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundColor(c.blueDeep)
            }
            Slider(value: $value, in: range, step: step)
                .tint(c.blueDeep)
        }
    }
}

// MARK: - 车站选择

private struct VbStationPicker: View {
    @ObservedObject var model: VoiceBroadcastModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        NavigationStack {
            VStack(spacing: 10) {
                TextField("输入车站名，如 北京南", text: $model.stationKw)
                    .jddInput()
                    .padding(.horizontal, 16)
                if model.searching {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在搜索…").font(JddFont.caption).foregroundColor(c.text3)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                }
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.stationSugg) { s in
                            Button {
                                model.pickStation(s)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(s.name)
                                            .font(JddFont.cardTitle)
                                            .foregroundColor(c.text)
                                        if !s.pinyin.isEmpty || !s.telecode.isEmpty {
                                            Text([s.pinyin, s.telecode].filter { !$0.isEmpty }.joined(separator: " · "))
                                                .font(JddFont.caption)
                                                .foregroundColor(c.text3)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: JddIcon.chevronRight)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(c.text3)
                                }
                                .padding(.horizontal, 16)
                                .frame(minHeight: 52)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Rectangle().fill(c.line2).frame(height: 1).padding(.leading, 16)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(.top, 10)
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("选择车站")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") {
                        model.stationPicker = false
                        model.stationKw = ""
                        model.stationSugg = []
                    }
                }
            }
        }
        .presentationDetents([.large])
    }
}
