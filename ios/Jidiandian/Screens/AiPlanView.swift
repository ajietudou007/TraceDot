import SwiftUI

private let aiQuick = [
    "少爬山", "住地铁沿线", "预算 5000", "带小孩",
    "多吃当地小吃", "节奏慢一点", "想拍照出片", "自驾",
]

private let aiSamples = [
    "国庆去成都 4 天，两个人，预算 5000，想吃当地小吃、少爬山，住春熙路附近。",
    "下周末去杭州 2 天，带孩子，节奏慢一点，每天两个点就够。",
    "请 3 天假去京都，一个人，想拍照、逛老街区，别排太满。",
]

private let aiSteps = ["理解需求", "拆解每日行程", "估算天气", "整理清单", "生成方案"]

@MainActor
private final class AiPlanModel: ObservableObject {

    enum Stage { case form, loading, error, result }

    @Published var need: String
    @Published var stage: Stage = .form
    @Published var bad = false
    @Published var error = ""
    @Published var plan: TravelPlan?
    @Published var saving = false
    @Published var saveError: String?
    @Published var done = 0
    @Published var total = 0
    @Published var elapsedMs: Int64 = 0

    private var startedAt: Int64 = 0
    private var genTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?

    init(initialNeed: String) {
        need = String(initialNeed.prefix(400))
    }

    private static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    func updateNeed(_ raw: String) {
        need = String(raw.prefix(400))
        if bad && need.trimmingCharacters(in: .whitespacesAndNewlines).count >= 4 { bad = false }
    }

    func appendQuick(_ opt: String) {
        if need.contains(opt) { return }
        let text = need.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
        let next = text.isEmpty ? opt : "\(text)，\(opt)"
        if next.count <= 400 { updateNeed(next) }
    }

    func start(settings: AiSettings) {
        let text = String(need.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        if text.count < 4 {
            bad = true
            return
        }
        bad = false
        error = ""
        saveError = nil
        plan = nil
        done = 0
        total = 0
        startedAt = Self.nowMs()
        elapsedMs = 0
        stage = .loading
        genTask?.cancel()
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                await MainActor.run {
                    guard let self, self.stage == .loading else { return }
                    self.elapsedMs = Self.nowMs() - self.startedAt
                }
                guard let self, self.stage == .loading else { break }
                try? await Task.sleep(nanoseconds: 90_000_000)
            }
        }
        genTask = Task { [weak self] in
            do {
                let result = try await AiClient.generate(settings, rawNeed: text) { d, t in
                    Task { @MainActor in
                        self?.done = d
                        self?.total = t
                    }
                }
                await MainActor.run {
                    self?.plan = result
                    self?.stage = .result
                    self?.timerTask?.cancel()
                }
            } catch {
                await MainActor.run {
                    if error is CancellationError { return }
                    self?.error = (error as? AiException)?.message ?? "生成失败，请重试"
                    self?.stage = .error
                    self?.timerTask?.cancel()
                }
            }
        }
    }

    func backToForm() {
        stage = .form
    }

    func save(planStore: PlanStore) -> String? {
        guard let plan, !saving else { return nil }
        saving = true
        saveError = nil
        planStore.save(plan)
        saving = false
        return plan.id
    }

    func cancel() {
        genTask?.cancel()
        timerTask?.cancel()
    }
}

/// AI 规划（S07）：form / loading / error / result 四态。
/// 客户端是非流式接口：加载态用阶段轮播 + 进度条 + 计时，不伪造逐条流式草稿。
struct AiPlanView: View {

    let onBack: () -> Void
    var initialNeed: String = ""
    var onSaved: ((String) -> Void)? = nil

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var aiStore = AiConfigStore.shared
    @StateObject private var model: AiPlanModel
    @State private var showSettings = false

    init(onBack: @escaping () -> Void, initialNeed: String = "", onSaved: ((String) -> Void)? = nil) {
        self.onBack = onBack
        self.initialNeed = initialNeed
        self.onSaved = onSaved
        _model = StateObject(wrappedValue: AiPlanModel(initialNeed: initialNeed))
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            c.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                head(c)
                switch model.stage {
                case .form:
                    formBody(c)
                    formBottom(c)
                case .loading:
                    ScrollView {
                        VStack(spacing: 0) {
                            Spacer().frame(height: 8)
                            recapCard(model.need, c)
                            Spacer().frame(height: 14)
                            loadingCard(c)
                        }
                        .padding(.bottom, 20)
                    }
                    .scrollIndicators(.hidden)
                case .error:
                    ScrollView {
                        VStack(spacing: 0) {
                            Spacer().frame(height: 8)
                            recapCard(model.need, c)
                            Spacer().frame(height: 14)
                            errorCard(c)
                            Spacer().frame(height: 14)
                            Text(AiDefaults.disclaimer)
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                                .lineSpacing(4)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Spacer().frame(height: 20)
                        }
                    }
                    .scrollIndicators(.hidden)
                case .result:
                    resultBody(c)
                    resultBottom(c)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { aiStore.reload() }
        .onDisappear { model.cancel() }
        .sheet(isPresented: $showSettings) {
            AiSettingsView(onBack: { showSettings = false })
        }
    }

    // MARK: - 页头

    private func head(_ c: JddPalette) -> some View {
        let title: String
        let sub: String
        switch model.stage {
        case .form:
            title = "AI 规划行程"
            sub = "旅行计划 · 一句话生成按天行程"
        case .loading:
            title = "正在规划"
            sub = "旅行计划 · 已读懂你的需求"
        case .error:
            title = "生成失败"
            sub = "旅行计划 · 这次没有拿到完整结果"
        case .result:
            title = "规划结果"
            sub = "旅行计划 · 已生成 \(model.plan?.dayCount ?? 0) 天草稿"
        }
        return HStack(spacing: 10) {
            JddIconButton(icon: JddIcon.chevronLeft, desc: "返回", tint: c.navy) { onBack() }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(JddFont.sectionTitle)
                    .foregroundColor(c.text)
                Text(sub)
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
            }
            Spacer(minLength: 0)
            if model.stage == .form {
                JddIconButton(icon: JddIcon.settings, desc: "AI 设置", tint: c.blueDeep) {
                    aiStore.reload()
                    showSettings = true
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    // MARK: - 表单

    @ViewBuilder
    private func formBody(_ c: JddPalette) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Spacer().frame(height: 8)
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.blue)
                        Image(systemName: JddIcon.sparkles)
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                    }
                    .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("说一下你想怎么走")
                            .font(JddFont.sectionTitle)
                            .kerning(0.5)
                            .foregroundColor(c.navy)
                        Text("地点、天数、同行人、预算、偏好，说清楚些，排出来的行程就更贴近你。")
                            .font(JddFont.caption)
                            .foregroundColor(c.text2)
                            .lineSpacing(5)
                    }
                    Spacer(minLength: 0)
                }
                .padding(15)
                .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
                .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))

                Spacer().frame(height: 14)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text("你的出行需求")
                            .font(JddFont.groupTitle)
                            .kerning(0.8)
                            .foregroundColor(c.text)
                        Text("必填")
                            .font(JddFont.caption)
                            .foregroundColor(c.orangeDeep)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 3).fill(c.orange.opacity(0.10)))
                    }
                    Spacer().frame(height: 10)
                    ZStack(alignment: .topLeading) {
                        if model.need.isEmpty {
                            Text("例如：国庆去成都 4 天，两个人，预算 5000，想吃当地小吃。")
                                .font(JddFont.bodySm)
                                .foregroundColor(c.text3)
                                .lineSpacing(5)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 6)
                        }
                        TextEditor(text: Binding(
                            get: { model.need },
                            set: { model.updateNeed($0) }
                        ))
                        .font(JddFont.body)
                        .foregroundColor(c.text)
                        .lineSpacing(4)
                        .scrollContentBackground(.hidden)
                        .padding(2)
                    }
                    .frame(height: 96)
                    .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.surface2))
                    .overlay(RoundedRectangle(cornerRadius: JddRadius.r3).stroke(model.bad ? c.danger : c.line2, lineWidth: 1))
                    Spacer().frame(height: 6)
                    Text("\(model.need.count) / 400")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundColor(c.text3)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    if model.bad {
                        Spacer().frame(height: 6)
                        HStack(spacing: 6) {
                            Circle().fill(c.danger).frame(width: 6, height: 6)
                            Text("再多写几个字：至少说清去哪、几天")
                                .font(JddFont.caption)
                                .foregroundColor(c.danger)
                        }
                    }
                    Spacer().frame(height: 12)
                    dashedLine(c)
                    Spacer().frame(height: 12)
                    HStack(spacing: 6) {
                        Text("快捷条件")
                            .font(JddFont.caption)
                            .kerning(1)
                            .foregroundColor(c.text)
                        Text("选填 · 点一下补进上面那段话")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }
                    Spacer().frame(height: 8)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 6, alignment: .leading)],
                              alignment: .leading, spacing: 7) {
                        ForEach(aiQuick, id: \.self) { opt in
                            let on = model.need.contains(opt)
                            Button {
                                model.appendQuick(opt)
                            } label: {
                                Text(opt)
                                    .font(JddFont.caption)
                                    .foregroundColor(on ? c.blueDeep : c.text2)
                                    .padding(.horizontal, 10)
                                    .frame(height: 26)
                                    .background(Capsule().fill(on ? c.blue.opacity(0.08) : Color.clear))
                                    .overlay(Capsule().stroke(on ? c.blue.opacity(0.45) : c.line, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer().frame(height: 8)
                    Text("只把词追加到同一段需求里，不额外新增设置项。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.bg))
                .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(model.bad ? c.danger : c.line, lineWidth: 1))

                Spacer().frame(height: 16)
                Text("不会写？照这个改")
                    .font(JddFont.caption)
                    .kerning(1.4)
                    .foregroundColor(c.text3)
                Spacer().frame(height: 4)
                ForEach(aiSamples, id: \.self) { sample in
                    Button {
                        model.updateNeed(sample)
                    } label: {
                        HStack(alignment: .top, spacing: 7) {
                            Text("→")
                                .font(JddFont.bodySm)
                                .foregroundColor(c.blue)
                            Text(sample)
                                .font(JddFont.bodySm)
                                .foregroundColor(c.text2)
                                .lineSpacing(4)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer().frame(height: 12)
            }
            .padding(.horizontal, 22)
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: .infinity)
    }

    private func dashedLine(_ c: JddPalette) -> some View {
        GeometryReader { geo in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: geo.size.width, y: 0.5))
            }
            .stroke(c.line2, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .frame(height: 1)
    }

    @ViewBuilder
    private func formBottom(_ c: JddPalette) -> some View {
        VStack(spacing: 0) {
            JddButton(title: "开始规划", icon: JddIcon.sparkles) {
                model.start(settings: aiStore.settings)
            }
            HStack {
                Text("预计 3~10 秒")
                Spacer()
                Text("生成后可保存为计划")
            }
            .font(JddFont.caption)
            .kerning(1)
            .foregroundColor(c.text3)
            .padding(.top, 9)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(c.bg)
    }

    // MARK: - 加载 / 失败

    private func recapCard(_ need: String, _ c: JddPalette) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("需求")
                .font(.system(size: 10, weight: .semibold))
                .kerning(1.4)
                .foregroundColor(c.text3)
            Text(need)
                .font(JddFont.caption)
                .foregroundColor(c.text2)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r3).stroke(c.line2, lineWidth: 1))
        .padding(.horizontal, 22)
    }

    private var progressPct: Int {
        if model.total > 0 {
            return min(94, max(6, 6 + model.done * 88 / model.total))
        }
        return min(90, max(0, Int(model.elapsedMs / 120)))
    }

    @ViewBuilder
    private func loadingCard(_ c: JddPalette) -> some View {
        let pct = progressPct
        let active = min(4, max(0, pct * 5 / 100))
        VStack(spacing: 0) {
            OrbitSpark(c: c)
            Spacer().frame(height: 14)
            Text("正在为你规划")
                .font(JddFont.sectionTitle)
                .kerning(0.8)
                .foregroundColor(c.navy)
            Spacer().frame(height: 6)
            Text(aiSteps[active] + "…")
                .font(JddFont.bodySm)
                .kerning(0.5)
                .foregroundColor(c.text2)
            Spacer().frame(height: 16)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(c.surface3)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient(colors: [c.blue, c.orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, geo.size.width * CGFloat(pct) / 100))
                }
            }
            .frame(height: 3)
            Spacer().frame(height: 18)
            HStack(alignment: .top, spacing: 0) {
                ForEach(aiSteps.indices, id: \.self) { index in
                    let state = index < active ? 2 : (index == active ? 1 : 0)
                    VStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(state == 2 ? c.blue : (state == 1 ? c.blue.opacity(0.16) : c.surface3))
                                .frame(width: 10, height: 10)
                                .overlay(Circle().stroke(state == 1 ? c.blue : Color.clear, lineWidth: 1.5))
                            if state == 2 {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 5, weight: .bold))
                                    .foregroundColor(.white)
                            }
                        }
                        Text(aiSteps[index])
                            .font(.system(size: 9))
                            .foregroundColor(state == 0 ? c.text3 : (state == 1 ? c.blueDeep : c.text2))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Spacer().frame(height: 16)
            Text(String(format: "已用时 %.1f 秒", Double(model.elapsedMs) / 1000))
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .kerning(0.5)
                .foregroundColor(c.text3)
            Spacer().frame(height: 6)
            Text("客户端非流式：完成后一次性展示完整草稿。")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.bg))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))
        .padding(.horizontal, 22)
    }

    @ViewBuilder
    private func errorCard(_ c: JddPalette) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(c.orange.opacity(0.07))
                Circle().stroke(c.orange.opacity(0.32), lineWidth: 1)
                Text("!")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(c.orange)
            }
            .frame(width: 44, height: 44)
            Spacer().frame(height: 12)
            Text("这次没生成出来")
                .font(JddFont.sectionTitle)
                .foregroundColor(c.text)
            Spacer().frame(height: 6)
            Text(model.error.isEmpty ? "原因未知，可以重试一次。" : model.error)
                .font(JddFont.bodySm)
                .foregroundColor(c.text2)
                .lineSpacing(5)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 5)
            Text("可以改一下需求里的天数或目的地，也可以直接重试。")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .lineSpacing(4)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 14)
            HStack(spacing: 10) {
                JddButton(title: "修改需求", kind: .secondary) { model.backToForm() }
                JddButton(title: "重新生成") { model.start(settings: aiStore.settings) }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.bg))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))
        .padding(.horizontal, 22)
    }

    // MARK: - 结果

    private func planTags(_ plan: TravelPlan) -> [String] {
        var tags: [String] = []
        if plan.days.count > 0 { tags.append("\(plan.days.count) 天") }
        if plan.spotCount > 0 { tags.append("\(plan.spotCount) 地点") }
        if !plan.need.isEmpty { tags.append(plan.need) }
        return tags.isEmpty ? ["草稿"] : tags
    }

    @ViewBuilder
    private func resultBody(_ c: JddPalette) -> some View {
        if let plan = model.plan {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("智能草稿")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(c.orangeDeep)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(c.orange.opacity(0.07)))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(c.orange.opacity(0.3), lineWidth: 1))
                        Spacer().frame(height: 12)
                        Text(plan.title)
                            .font(JddFont.pageTitle)
                            .foregroundColor(c.navy)
                            .lineSpacing(4)
                        Spacer().frame(height: 7)
                        Text(plan.need)
                            .font(JddFont.bodySm)
                            .foregroundColor(c.text2)
                            .lineSpacing(5)
                            .lineLimit(2)
                        Spacer().frame(height: 10)
                        HStack(spacing: 6) {
                            ForEach(planTags(plan).prefix(3), id: \.self) { tag in
                                Text(tag)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(c.text2)
                                    .lineLimit(1)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(c.surface2))
                            }
                        }
                    }
                    .padding(.horizontal, 22)
                    Spacer().frame(height: 14)

                    if !plan.weather.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(plan.weather.prefix(4), id: \.day) { w in
                                VStack(spacing: 0) {
                                    Text("第 \(w.day) 天")
                                        .font(JddFont.caption)
                                        .foregroundColor(c.text3)
                                    Spacer().frame(height: 5)
                                    Text(w.text)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(c.text)
                                        .lineLimit(1)
                                    Spacer().frame(height: 3)
                                    Text("\(w.low.map { "\(Int($0.rounded()))" } ?? "—")° / \(w.high.map { "\(Int($0.rounded()))" } ?? "—")°")
                                        .font(JddFont.caption)
                                        .foregroundColor(c.text3)
                                }
                                .padding(.vertical, 9)
                                .frame(maxWidth: .infinity)
                                .background(RoundedRectangle(cornerRadius: JddRadius.r2).fill(c.surface))
                                .overlay(RoundedRectangle(cornerRadius: JddRadius.r2).stroke(c.line2, lineWidth: 1))
                            }
                        }
                        .padding(.horizontal, 22)
                        Spacer().frame(height: 16)
                    }

                    ForEach(plan.days, id: \.day) { day in
                        HStack(alignment: .top, spacing: 12) {
                            ZStack {
                                Circle().fill(c.blue)
                                Text(String(format: "%02d", day.day))
                                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                    .kerning(0.4)
                                    .foregroundColor(.white)
                            }
                            .frame(width: 27, height: 27)
                            .padding(.top, 1)
                            Rectangle()
                                .fill(c.line2)
                                .frame(width: 1)
                                .frame(maxHeight: .infinity)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(day.theme.isEmpty ? "第 \(day.day) 天" : day.theme)
                                    .font(JddFont.sectionTitle)
                                    .foregroundColor(c.text)
                                Spacer().frame(height: 6)
                                ForEach(day.items.indices, id: \.self) { index in
                                    let item = day.items[index]
                                    HStack(alignment: .top, spacing: 10) {
                                        Text(item.time.isEmpty ? "—" : item.time)
                                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                            .foregroundColor(c.blueDeep)
                                            .frame(width: 38, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(JddFont.body)
                                                .foregroundColor(c.text)
                                            if !item.note.isEmpty {
                                                Text(item.note)
                                                    .font(JddFont.caption)
                                                    .foregroundColor(c.text3)
                                                    .lineSpacing(3)
                                            }
                                            Text(planTypeLabel(item.type))
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundColor(c.text3)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.vertical, 7)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 22)
                        .padding(.bottom, 14)
                    }

                    if !plan.tips.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("行前提醒")
                                .font(JddFont.caption)
                                .kerning(1.4)
                                .foregroundColor(c.blueDeep)
                            ForEach(plan.tips, id: \.self) { tip in
                                Text("· \(tip)")
                                    .font(JddFont.caption)
                                    .foregroundColor(c.text2)
                                    .lineSpacing(5)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.blue.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: JddRadius.r3).stroke(c.blue.opacity(0.16), lineWidth: 1))
                        .padding(.horizontal, 22)
                        Spacer().frame(height: 14)
                    }

                    Text(AiDefaults.disclaimer)
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .lineSpacing(4)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 6)
                }
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: .infinity)
        } else {
            Text("没有拿到行程内容")
                .font(JddFont.bodySm)
                .foregroundColor(c.text3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func resultBottom(_ c: JddPalette) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                JddButton(title: "重新规划", kind: .secondary) { model.backToForm() }
                JddButton(title: model.saving ? "保存中…" : "保存为计划", enabled: !model.saving) {
                    if let id = model.save(planStore: app.plans) {
                        onSaved?(id)
                    }
                }
            }
            if let saveError = model.saveError, !saveError.isEmpty {
                Text(saveError)
                    .font(JddFont.caption)
                    .foregroundColor(c.danger)
                    .padding(.top, 8)
            }
            HStack {
                Text("保存后可在旅行计划里继续看")
                Spacer()
                Text("共 \(model.plan?.dayCount ?? 0) 天")
            }
            .font(JddFont.caption)
            .kerning(1)
            .foregroundColor(c.text3)
            .padding(.top, 9)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(c.bg)
    }
}

private struct OrbitSpark: View {
    let c: JddPalette
    @State private var angle: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0.0, to: 0.32)
                .stroke(c.blue.opacity(0.38), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                .frame(width: 62, height: 62)
                .rotationEffect(.degrees(angle))
            ZStack {
                Circle().fill(c.blue.opacity(0.08))
                Circle().stroke(c.blue.opacity(0.18), lineWidth: 1)
                Image(systemName: JddIcon.sparkles)
                    .font(.system(size: 21))
                    .foregroundColor(c.blue)
            }
            .frame(width: 46, height: 46)
        }
        .frame(width: 64, height: 64)
        .onAppear {
            withAnimation(.linear(duration: 4.2).repeatForever(autoreverses: false)) {
                angle = 360
            }
        }
    }
}
