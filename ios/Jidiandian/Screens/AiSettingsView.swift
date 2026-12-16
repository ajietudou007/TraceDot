import SwiftUI

/// AI 设置（S07 配套）：内置通道可选手填 Agnes Key；自定义通道填 Base URL / API Key / 模型，并可连接测试。
/// 字段、文案、校验与 5.5 `ai-settings-screen` / 安卓 `AiSettingsSheet.kt` 一一对应。
struct AiSettingsView: View {

    let onBack: () -> Void
    var onSaved: (() -> Void)? = nil

    @ObservedObject private var store = AiConfigStore.shared
    @Environment(\.colorScheme) private var scheme

    @State private var loaded = false
    @State private var mode = 0
    @State private var baseUrl = ""
    @State private var model = ""
    @State private var customKey = ""
    @State private var agnesKey = ""
    @State private var testing = false
    @State private var testResult = ""
    @State private var testOk: Bool?
    @State private var error = ""
    @State private var testSeq = 0
    @State private var testTask: Task<Void, Never>?

    private var preview: String { AiClient.normalizeBaseUrl(baseUrl) }
    private var builtinReady: Bool { BuiltinAiKey.available }

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            c.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                JddDetailBar(title: "AI 设置", onBack: onBack)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("行程、地点与天气由 AI 生成。默认使用内置 Agnes 3.0，打开即可用；也可以接入任何兼容 OpenAI Chat Completions 格式的第三方服务。")
                            .font(JddFont.bodySm)
                            .foregroundColor(c.text2)
                            .lineSpacing(4)

                        Spacer().frame(height: 16)

                        HStack(spacing: 3) {
                            segmented("内置 Agnes 3.0", index: 0, c)
                            segmented("自定义接口", index: 1, c)
                        }
                        .padding(3)
                        .background(RoundedRectangle(cornerRadius: 11).fill(c.surface2))

                        Spacer().frame(height: 16)

                        if mode == 0 {
                            builtinSection(c)
                        } else {
                            customSection(c)
                        }

                        Spacer().frame(height: 16)

                        VStack(alignment: .leading, spacing: 5) {
                            ForEach([
                                "自定义配置只写入本机，不上传服务器",
                                "接口需支持 OpenAI Chat Completions（POST <Base URL>/chat/completions）",
                                "生成内容为 AI 推断，天气与票价属于预估",
                            ], id: \.self) { line in
                                Text("· \(line)")
                                    .font(JddFont.caption)
                                    .foregroundColor(c.text3)
                            }
                        }

                        if !error.isEmpty {
                            Spacer().frame(height: 12)
                            Text(error)
                                .font(JddFont.caption)
                                .foregroundColor(c.danger)
                        }

                        Spacer().frame(height: 16)

                        HStack(spacing: 12) {
                            JddButton(title: "保存") { save() }
                                .frame(maxWidth: .infinity)
                            JddButton(title: "取消", kind: .secondary) { onBack() }
                                .frame(maxWidth: .infinity)
                        }

                        Spacer().frame(height: 12)
                        Text(AiDefaults.disclaimer)
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                            .lineSpacing(4)
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: loadInitial)
        .onDisappear { testTask?.cancel() }
    }

    private func loadInitial() {
        guard !loaded else { return }
        loaded = true
        store.reload()
        let s = store.settings
        mode = s.isCustom ? 1 : 0
        baseUrl = s.baseUrl
        model = s.model
        customKey = s.isCustom ? s.key : ""
        agnesKey = s.isCustom ? "" : s.key
    }

    private func segmented(_ title: String, index: Int, _ c: JddPalette) -> some View {
        let on = mode == index
        return Button {
            if index != mode {
                mode = index
                invalidateTest()
                error = ""
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: on ? .semibold : .regular))
                .foregroundColor(on ? c.blueDeep : c.text2)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 9).fill(on ? c.card : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private func invalidateTest() {
        testSeq += 1
        testTask?.cancel()
        testing = false
        testResult = ""
        testOk = nil
    }

    @ViewBuilder
    private func keyValue(_ label: String, _ value: String, _ c: JddPalette) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Text("\(label)：")
                .font(JddFont.caption)
                .foregroundColor(c.text3)
            Text(value)
                .font(JddFont.bodySm)
                .foregroundColor(c.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, 8)
    }

    private func fieldLabel(_ label: String, _ c: JddPalette) -> some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold))
            .kerning(0.8)
            .foregroundColor(c.text3)
    }

    @ViewBuilder
    private func builtinSection(_ c: JddPalette) -> some View {
        keyValue("接口", AiDefaults.endpoint, c)
        keyValue("模型", AiDefaults.model, c)
        keyValue("状态", builtinReady ? "内置 Key 可用，无需配置" : "内置 Key 不可用，请填写自己的 Key", c)
        Spacer().frame(height: 8)
        fieldLabel("自定义 Agnes Key（选填）", c)
        Spacer().frame(height: 6)
        TextField("留空则使用内置 Key", text: Binding(
            get: { agnesKey },
            set: { agnesKey = $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        ))
        .jddInput(mono: true)
        if !builtinReady {
            Spacer().frame(height: 12)
            Text("内置 Key 解码失败：可填写自己的 Agnes Key，或改用自定义接口。")
                .font(JddFont.caption)
                .foregroundColor(c.orangeDeep)
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9).fill(c.orange.opacity(0.12)))
        }
    }

    @ViewBuilder
    private func customSection(_ c: JddPalette) -> some View {
        fieldLabel("Base URL", c)
        Spacer().frame(height: 6)
        TextField("https://api.openai.com/v1", text: Binding(
            get: { baseUrl },
            set: { baseUrl = $0; invalidateTest() }
        ))
        .jddInput(mono: true)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        Spacer().frame(height: 4)
        Text(preview.isEmpty ? "填到 /v1 即可，会自动补上 /chat/completions" : "实际请求：\(preview)")
            .font(JddFont.caption)
            .foregroundColor(c.text3)

        Spacer().frame(height: 12)
        fieldLabel("API Key", c)
        Spacer().frame(height: 6)
        TextField("sk-...（只存本机）", text: Binding(
            get: { customKey },
            set: { customKey = $0; invalidateTest() }
        ))
        .jddInput(mono: true)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()

        Spacer().frame(height: 12)
        fieldLabel("模型名称", c)
        Spacer().frame(height: 6)
        TextField("gpt-4o-mini / deepseek-chat 等", text: Binding(
            get: { model },
            set: { model = $0; invalidateTest() }
        ))
        .jddInput(mono: true)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()

        Spacer().frame(height: 12)
        HStack(alignment: .center, spacing: 12) {
            JddButton(title: testing ? "测试中…" : "连接测试", kind: .secondary, enabled: !testing) {
                runTest()
            }
            .frame(width: 112)
            Text(testResult)
                .font(JddFont.caption)
                .foregroundColor(testOk == true ? c.ok : (testOk == false ? c.danger : c.text3))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func runTest() {
        if testing { return }
        let endpoint = AiClient.normalizeBaseUrl(baseUrl)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = customKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if endpoint.isEmpty {
            testOk = false
            testResult = "请先填写 Base URL"
            return
        }
        if trimmedKey.isEmpty {
            testOk = false
            testResult = "请先填写 API Key"
            return
        }
        if trimmedModel.isEmpty {
            testOk = false
            testResult = "请先填写模型名称"
            return
        }
        testSeq += 1
        let seq = testSeq
        testing = true
        testOk = nil
        testResult = "正在连接 \(AiClient.endpointHost(endpoint)) …"
        testTask?.cancel()
        testTask = Task {
            do {
                let result = try await AiClient.testConnection(endpoint: endpoint, model: trimmedModel, key: trimmedKey)
                await MainActor.run {
                    if seq == testSeq {
                        testOk = true
                        var s = "连接成功 · \(result.model)"
                        if !result.text.isEmpty { s += " · \(result.text)" }
                        s += " · \(result.ms)ms"
                        testResult = s
                        testing = false
                    }
                }
            } catch {
                await MainActor.run {
                    if seq == testSeq {
                        testOk = false
                        testResult = (error as? AiException)?.message ?? "连接失败"
                        testing = false
                    }
                }
            }
        }
    }

    private func save() {
        error = ""
        if mode == 1 {
            let endpoint = AiClient.normalizeBaseUrl(baseUrl)
            let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedKey = customKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if endpoint.isEmpty {
                error = "请填写 Base URL"
                return
            }
            if trimmedKey.isEmpty {
                error = "请填写 API Key"
                return
            }
            if trimmedModel.isEmpty {
                error = "请填写模型名称"
                return
            }
            store.saveCustom(baseUrl: baseUrl.trimmingCharacters(in: .whitespacesAndNewlines),
                             model: trimmedModel, key: trimmedKey)
        } else {
            store.saveBuiltin(customKey: agnesKey.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        onSaved?()
        onBack()
    }
}
