import SwiftUI
import UIKit

private let hubSiteURL = "https://jidiandian.top"
private let hubChangelogURL = "https://jidiandian.top/website/changelog.html"
private let hubGithubURL = "https://github.com/ajietudou007/TraceDot"
private let hubBiliURL = "https://b23.tv/nBL4aXt"
private let hubDouyinURL = "https://v.douyin.com/sMRNgbplBkQ/"
private let hubXhsURL = "https://xhslink.cn/o/9780LQiSR6U"

private enum HubSheet: String, Identifiable {
    case appearance, beta, privacy, changelog, developer, thanks, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appearance: return "界面与显示"
        case .beta: return "申请内测版"
        case .privacy: return "隐私与数据"
        case .changelog: return "更新日志"
        case .developer: return "开发者与官网"
        case .thanks: return "致谢"
        case .about: return "关于TraceDot"
        }
    }
}

private func hubOpenURL(_ raw: String) {
    guard let url = URL(string: raw) else { return }
    UIApplication.shared.open(url)
}

/// 设置与关于（原型 S15）：账号 / 显示 / 关于三组，逐项对齐安卓 `SettingsHubScreen`。
@MainActor
struct SettingsHubView: View {

    let onBack: () -> Void
    let onOpenData: () -> Void

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme

    @ObservedObject private var account = CloudAccountStore.shared
    @ObservedObject private var updates = UpdateStore.shared

    @State private var sheet: HubSheet?
    @State private var showAccount = false
    @State private var checkingUpdate = false
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    private var versionName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "6.3.0"
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack(alignment: .bottom) {
            JddPageBackground(scheme: scheme).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    head(c)

                    JddGroup(title: "账号", en: "ACCOUNT") {
                        JddGroupRow(
                            icon: JddIcon.user,
                            title: "账号与安全",
                            subtitle: account.session.map { "已登录 · \($0.user.email)" } ?? "点击登录 / 注册",
                            divider: false
                        ) { showAccount = true }
                    }

                    JddGroup(title: "显示", en: "DISPLAY") {
                        JddGroupRow(
                            icon: JddIcon.settings,
                            title: "界面与显示",
                            subtitle: "明暗 · 字体大小 · 界面大小",
                            divider: false
                        ) { sheet = .appearance }
                    }

                    JddGroup(title: "关于", en: "ABOUT") {
                        JddGroupRow(
                            icon: "arrow.clockwise",
                            title: "检查新版本",
                            subtitle: checkingUpdate ? "正在检查…" : "当前 V\(versionName) · 点击检查"
                        ) { checkUpdate() }

                        JddGroupRow(icon: "shield", title: "申请内测版", subtitle: "按账号提交申请 · 审核后开通") {
                            sheet = .beta
                        }
                        JddGroupRow(icon: "clock", title: "更新日志", subtitle: "最近版本变更 · 官网查看完整日志") {
                            sheet = .changelog
                        }
                        JddGroupRow(icon: "lock.shield", title: "隐私与数据", subtitle: "本机存储 · 账号 · AI Key") {
                            sheet = .privacy
                        }
                        JddGroupRow(icon: "link", title: "GitHub 项目", subtitle: "源码 · 版本发布 · 问题反馈") {
                            hubOpenURL(hubGithubURL)
                        }
                        JddGroupRow(icon: "info.circle", title: "开发者与官网", subtitle: "开发指引 · 联系方式 · 官网数据") {
                            sheet = .developer
                        }
                        JddGroupRow(icon: "heart", title: "致谢", subtitle: "开源字体与地理边界数据") {
                            sheet = .thanks
                        }
                        JddGroupRow(
                            icon: "info.circle",
                            title: "关于TraceDot",
                            subtitle: "V\(versionName) · 票根档案",
                            divider: false
                        ) { sheet = .about }
                    }

                    VStack(spacing: 4) {
                        Text("TraceDot · V\(versionName) 正式版")
                            .font(JddFont.caption)
                            .kerning(1.2)
                            .foregroundColor(c.text3)
                        Text("票根是抵达的证据")
                            .font(JddFont.eyebrow)
                            .kerning(1.6)
                            .foregroundColor(c.text3.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)

            if let toast {
                JddToastBanner(text: toast)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { kind in
            sheetView(kind)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .environmentObject(app)
        }
        .fullScreenCover(isPresented: $showAccount) {
            AccountView(onBack: { showAccount = false }, onOpenData: {
                showAccount = false
                onOpenData()
            })
            .environmentObject(app)
        }
        .onAppear {
            Task { await account.refreshProfile() }
        }
    }

    private func head(_ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                onBack()
            } label: {
                Image(systemName: JddIcon.chevronLeft)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(c.text)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -8)
            .accessibilityLabel("返回")

            Text("设置与关于")
                .font(JddFont.pageTitle)
                .foregroundColor(c.text)
            Text("账号、外观与版本信息")
                .font(JddFont.body)
                .foregroundColor(c.text3)
        }
        .padding(.top, 4)
    }

    private func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [text] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if !Task.isCancelled, toast == text { toast = nil }
        }
    }

    private func checkUpdate() {
        guard !checkingUpdate else { return }
        checkingUpdate = true
        Task {
            let found = await updates.check()
            if let found {
                UpdateGate.shared.present(found)
            } else if case .failed = updates.state {
                showToast("检查更新失败，请检查网络后重试")
            } else {
                showToast("当前已是最新版本 V\(versionName)")
            }
            checkingUpdate = false
        }
    }

    @ViewBuilder
    private func sheetView(_ kind: HubSheet) -> some View {
        switch kind {
        case .appearance:
            AppearanceSheet()
        case .beta:
            BetaSheet(
                versionName: versionName,
                onNeedLogin: {
                    sheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showAccount = true }
                }
            )
        case .privacy:
            SheetBodyView(title: "隐私与数据", lines: privacyLines)
        case .thanks:
            SheetBodyView(title: "致谢", lines: thanksLines)
        case .changelog:
            ChangelogSheet()
        case .developer:
            DeveloperSheet()
        case .about:
            SheetBodyView(title: "关于TraceDot", lines: [
                "TraceDot \(versionName) 正式版",
                "把每一张票根留成抵达的证据：飞机、火车、大巴、自驾，演出与电影。",
                "遇到问题请先导出备份，再通过官网反馈。"
            ])
        }
    }
}

// MARK: - 通用弹层外壳

private struct HubSheetShell<Content: View>: View {
    let title: String
    let showsDone: Bool
    let content: () -> Content

    init(title: String, showsDone: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.showsDone = showsDone
        self.content = content
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            c.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text(title)
                        .font(JddFont.sectionTitle)
                        .foregroundColor(c.text)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(c.text2)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(c.surface2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭")
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        content()
                        Spacer(minLength: 16)
                        if showsDone {
                            JddButton(title: "知道了", kind: .secondary) { dismiss() }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 6)
                    .padding(.bottom, 18)
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}

@MainActor
private struct SheetBodyView: View {
    let title: String
    let lines: [String]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HubSheetShell(title: title) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines.indices, id: \.self) { index in
                    Text(lines[index])
                        .font(JddFont.bodySm)
                        .foregroundColor(c.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private let privacyLines: [String] = [
    "票根、计划与偏好默认只保存在本机；只有你主动开启「云端备份」才会上传。",
    "云端备份上传的是用账号密码派生密钥加密后的密文，服务端只存密文、无法解密；没有开启就不会上传。",
    "调用 AI 规划时只把你在输入框里写的需求发给所配置的模型服务；不发送账本记录。",
    "AI Key 存在本机加密偏好里，随时可在 AI 设置里清除。",
    "导出的备份与表格由你自己保管，路径在「下载/迹点点」。"
]

private let thanksLines: [String] = [
    "TraceDot站在许多开源作品肩上。以下按类别列出本版本实际使用的项目、许可与作者；完整原文见官网「致谢」与仓库同名的致谢文件。",
    "一、票面与工坊内核",
    "12306 火车票票根编辑器（MIT）· 火车票工坊由其 V6.2.x 内核演化而来，Canvas 绘制管线、六款底图、PDF 导入与 OCR 均源自该项目。",
    "pdf.js 3.11.174（Apache-2.0，Mozilla Foundation）· 解析 12306「行程信息提示」PDF；维护者 Calixte Denizet，主要贡献者 Snuffleupagus、timvandermeij、calixteman、yurydelendik、brendandahl 等。",
    "html2canvas 1.4.1（MIT）· 登机牌 / 交通票 / 影演票的票面导出管线。",
    "qrcode-generator（MIT，© 2009 Kazuhiko Arase / d-project.com）· 票面二维码。",
    "bwip-js（MIT）· 交通票与影演票的真条码渲染（Code128 / Code39）。",
    "LZ-String（MIT）· 行程数据压缩进分享链接。",
    "二、识别与推理",
    "PaddleOCR PP-OCRv5 / PP-OCRv6（Apache-2.0）· 本地高精度 OCR 引擎。",
    "Tesseract.js 5.0.4（Apache-2.0）· 本地轻量 OCR 回退；By @biject、@antimatter15、@jeromewu，主要贡献者 jeromewu、bijection、Balearica 等。",
    "ONNX Runtime Web（MIT）· 本地 OCR 的浏览器端推理运行时。",
    "三、数据",
    "OpenStreetMap（ODbL 1.0，© OpenStreetMap contributors）· 车站坐标主源，约 87.8%；由全球数十万志愿者共同绘制，按惯例统一署名。",
    "China-Railway-Station-Database（CC0-1.0，作者 undef-i）· 车站坐标补缺源，约 12.1%。",
    "OurAirports（Unlicense，David Megginson）· 机场坐标数据源。",
    "RailGo（MIT，RailGoApps · railgo.dev）· 车次、车站、动车组与列车图鉴数据接口。",
    "中国铁路 12306 官方车站表 · 现役客运站站名与所属城市来源。",
    "四、界面与字体",
    "MiSans 小米兰亭（小米科技有限责任公司，MiSans 字体知识产权许可协议，免费商用、允许嵌入）· 全站显示字体，内嵌 GB2312 常用子集；由小米联合蒙纳、汉仪共同制作。",
    "Lucide（ISC）· 全站图标，按原路径使用，未做自绘近似。",
    "Material Symbols（Apache-2.0）· 行程地图航班图标。",
    "五、运行壳与基础组件",
    "Capacitor 8 与官方插件（MIT）· 安卓原生壳、文件落盘与分享、相册导出、返回键与状态栏。",
    "AndroidX（Apache-2.0）· AppCompat / Core / CoordinatorLayout / Splashscreen / WebKit。",
    "六、其他",
    "系统字体 PingFang SC（Apple）、Microsoft YaHei（Microsoft）与 sans-serif · 作为 MiSans 未覆盖时的回退。",
    "第三方 AI 识别服务仅被调用，不参与开源致谢；收到的是你在输入框里写的需求，不包含账本记录。",
    "再次感谢以上项目、数据库与字体的作者与维护者。若你是其中一员并希望调整署名方式，请通过官网联系我们。"
]

// MARK: - 界面与显示

@MainActor
private struct AppearanceSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private let themes: [(String, String)] = [("light", "浅色"), ("dark", "深色"), ("auto", "跟随系统")]
    private let fontSizes: [(String, String)] = [("90", "小"), ("100", "标准"), ("112", "大"), ("124", "特大")]

    var body: some View {
        let c = JddPalette.of(scheme)
        HubSheetShell(title: "界面与显示", showsDone: false) {
            VStack(alignment: .leading, spacing: 0) {
                sectionLabel("明暗", c)
                HubOptionRow(options: themes, selected: app.settings.theme) { value in
                    app.settings.theme = value
                    app.notifyAppearance()
                }
                .padding(.top, 8)

                sectionLabel("主题色", c).padding(.top, 18)
                HStack(alignment: .top, spacing: 8) {
                    ForEach(JddColorSeed.options.indices, id: \.self) { index in
                        let opt = JddColorSeed.options[index]
                        let picked = app.settings.colorMode == opt.key
                        Button {
                            app.settings.colorMode = opt.key
                            app.notifyAppearance()
                        } label: {
                            VStack(spacing: 4) {
                                ZStack {
                                    if let seed = opt.seed {
                                        Circle().fill(Color(hex: seed))
                                    } else {
                                        Circle().fill(
                                            AngularGradient(
                                                colors: [
                                                    Color(hex: 0x2E6FD6), Color(hex: 0x2E9E6B),
                                                    Color(hex: 0xE07A2F), Color(hex: 0xD6456F),
                                                    Color(hex: 0x2E6FD6)
                                                ],
                                                center: .center
                                            )
                                        )
                                    }
                                    Circle().stroke(picked ? c.blueDeep : c.line2, lineWidth: picked ? 2 : 1)
                                }
                                .frame(width: 32, height: 32)
                                Text(opt.label)
                                    .font(JddFont.caption)
                                    .foregroundColor(picked ? c.blueDeep : c.text3)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 10)

                sectionLabel("字体大小", c).padding(.top, 18)
                HubOptionRow(options: fontSizes, selected: String(app.settings.fontScale)) { value in
                    if let n = Int(value) {
                        app.settings.fontScale = n
                        app.notifyAppearance()
                    }
                }
                .padding(.top, 8)

                HStack {
                    sectionLabel("界面大小", c)
                    Spacer()
                    Text("\(app.settings.uiScale)%")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundColor(c.blueDeep)
                }
                .padding(.top, 18)

                Slider(
                    value: Binding(
                        get: { Double(app.settings.uiScale) },
                        set: { value in
                            let rounded = min(110, max(80, Int((value / 5).rounded()) * 5))
                            if rounded != app.settings.uiScale {
                                app.settings.uiScale = rounded
                                app.notifyAppearance()
                            }
                        }
                    ),
                    in: 80...110,
                    step: 5
                )
                .tint(c.blue)
                .padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text("票根是抵达的证据")
                        .font(JddFont.sectionTitle)
                        .foregroundColor(c.navy)
                    Text("现在是字号 \(app.settings.fontScale)% · 界面 \(app.settings.uiScale)%")
                        .font(JddFont.caption)
                        .foregroundColor(c.text2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.surface2))
                .padding(.top, 10)

                JddButton(title: "完成") { dismiss() }
                    .padding(.top, 16)
            }
        }
    }

    private func sectionLabel(_ text: String, _ c: JddPalette) -> some View {
        Text(text)
            .font(JddFont.eyebrow)
            .foregroundColor(c.text3)
    }
}

private struct HubOptionRow: View {
    let options: [(String, String)]
    let selected: String
    let onPick: (String) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 8) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let on = option.0 == selected
                Button {
                    onPick(option.0)
                } label: {
                    Text(option.1)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundColor(on ? .white : c.text2)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 11).fill(on ? c.blueDeep : c.surface))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11)
                                .stroke(on ? c.blueDeep : c.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 申请内测

@MainActor
private struct BetaSheet: View {
    let versionName: String
    let onNeedLogin: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismissSheetAction
    @ObservedObject private var account = CloudAccountStore.shared

    @State private var reload = 0
    @State private var loading = false
    @State private var status: CloudApi.BetaStatus?
    @State private var loadError: String?
    @State private var betaInfo: UpdateStore.Info?
    @State private var betaLoading = false
    @State private var betaError = false

    @State private var purpose = ""
    @State private var email = ""
    @State private var consentMail = false
    @State private var douyin = false
    @State private var submitting = false
    @State private var submitError: String?
    @State private var toast: String?

    var body: some View {
        let c = JddPalette.of(scheme)
        HubSheetShell(title: "申请内测版", showsDone: false) {
            VStack(alignment: .leading, spacing: 0) {
                if account.session == nil {
                    Text("内测按账号开通，需要先登录云端账号。登录只是换取一枚内测授权，票根仍保存在本机。")
                        .font(JddFont.bodySm)
                        .foregroundColor(c.text2)
                        .padding(.top, 8)
                    JddButton(title: "去登录") { onNeedLogin() }
                        .padding(.top, 16)
                } else if loading {
                    Text("正在读取内测状态…")
                        .font(JddFont.bodySm)
                        .foregroundColor(c.text2)
                        .padding(.top, 8)
                } else if let loadError {
                    Text(loadError)
                        .font(JddFont.bodySm)
                        .foregroundColor(c.danger)
                        .padding(.top, 8)
                    JddButton(title: "重试", kind: .secondary) { reload += 1 }
                        .padding(.top, 12)
                } else if let s = status {
                    statusContent(s, c)
                }

                if let toast {
                    Text(toast)
                        .font(JddFont.caption)
                        .foregroundColor(c.blueDeep)
                        .padding(.top, 10)
                }
            }
        }
        .task(id: "\(account.session?.token ?? "")-\(reload)") {
            await loadStatus()
        }
    }

    @ViewBuilder
    private func statusContent(_ s: CloudApi.BetaStatus, _ c: JddPalette) -> some View {
        let badge: (String, Color) = {
            if s.granted || s.channel == "beta" { return ("已开通内测", c.blueDeep) }
            switch s.appStatus {
            case "pending": return ("审核中", c.orangeDeep)
            case "approved": return ("已通过审核", c.blueDeep)
            case "rejected", "revoked": return ("未通过", c.danger)
            default: return ("未申请", c.text3)
            }
        }()

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(badge.0)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(badge.1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(badge.1.opacity(0.12)))
                Text(s.betaVersionName.map { "内测版本 \($0)" } ?? "当前为正式通道")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .lineLimit(1)
            }
            .padding(.top, 8)

            let isBetaUser = s.granted || s.channel == "beta" || s.appStatus == "approved"
            if isBetaUser {
                betaUserBlock()
                    .padding(.top, 12)
            } else if !s.hasBeta {
                Text("当前没有可用的内测版本，正式版 V\(versionName) 已是最新。")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .padding(.top, 12)
            }

            if s.appStatus == "rejected", let note = s.reviewNote {
                Text("审核备注：\(note)")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .padding(.top, 12)
            }

            if s.canApply {
                applyForm(c)
            } else {
                Text(blockedText(s))
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .padding(.top, 12)
            }

            JddButton(title: "关闭", kind: .secondary) {
                dismissSheet()
            }
            .padding(.top, 14)
        }
    }

    @ViewBuilder
    private func betaUserBlock() -> some View {
        let c = JddPalette.of(scheme)
        if betaLoading {
            Text("正在获取内测版本…")
                .font(JddFont.bodySm)
                .foregroundColor(c.text2)
        } else if let info = betaInfo {
            VStack(alignment: .leading, spacing: 6) {
                Text("内测版 v\(info.versionName)")
                    .font(JddFont.bodySemi)
                    .foregroundColor(c.text)
                Text("versionCode \(info.versionCode) · 当前设备 iOS")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                if let line = info.changelog.first {
                    Text(line)
                        .font(JddFont.caption)
                        .foregroundColor(c.text2)
                        .lineLimit(2)
                }
                JddButton(title: "在浏览器中查看下载页", icon: "safari", kind: .secondary) {
                    hubOpenURL(info.downloadUrl.isEmpty ? info.pageUrl : info.downloadUrl)
                }
                .padding(.top, 6)
                Text("iOS 安装包需按网页指引安装；安装前请先在「数据与备份」导出完整备份，安装新版后在同一页导入恢复。")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.surface2))
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(betaError
                     ? "内测清单读取失败，暂时无法确认是否有新版本。"
                     : "已开通内测，当前内测版 V\(versionName) 已是最新。")
                    .font(JddFont.bodySm)
                    .foregroundColor(betaError ? c.danger : c.text2)
                if betaError {
                    JddButton(title: "重试", kind: .secondary) { reload += 1 }
                }
            }
        }
    }

    @ViewBuilder
    private func applyForm(_ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("申请用途")
                .font(JddFont.eyebrow)
                .foregroundColor(c.text3)
                .padding(.top, 16)
            ZStack(alignment: .topLeading) {
                if purpose.isEmpty {
                    Text("想在内测里验证什么？常用哪类票根？")
                        .font(JddFont.bodySm)
                        .foregroundColor(c.text3)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 13)
                }
                TextField("", text: Binding(
                    get: { purpose },
                    set: { purpose = String($0.prefix(500)) }
                ), axis: .vertical)
                .font(JddFont.bodySm)
                .foregroundColor(c.text)
                .lineLimit(3...6)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
            }
            .frame(minHeight: 84, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.surface))
            .overlay(RoundedRectangle(cornerRadius: JddRadius.r3).stroke(c.line, lineWidth: 1))
            .padding(.top, 8)

            Text("接收通知的邮箱（可选）")
                .font(JddFont.eyebrow)
                .foregroundColor(c.text3)
                .padding(.top, 14)
            TextField("name@example.com", text: Binding(
                get: { email },
                set: { email = String($0.trimmingCharacters(in: .whitespaces).prefix(120)) }
            ))
            .font(JddFont.bodySm)
            .foregroundColor(c.text)
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.surface))
            .overlay(RoundedRectangle(cornerRadius: JddRadius.r3).stroke(c.line, lineWidth: 1))
            .padding(.top, 8)

            HubCheckRow(checked: douyin, label: "我的抖音已关注TraceDot") { douyin.toggle() }
                .padding(.top, 10)
            HubCheckRow(checked: consentMail, label: "审核结果同时发到上面的邮箱") { consentMail.toggle() }

            if let submitError {
                Text(submitError)
                    .font(JddFont.bodySm)
                    .foregroundColor(c.danger)
                    .padding(.top, 10)
            }

            JddButton(
                title: submitting ? "提交中…" : "提交申请",
                enabled: !submitting && !purpose.trimmingCharacters(in: .whitespaces).isEmpty
            ) {
                submit()
            }
            .padding(.top, 16)
        }
    }

    private func dismissSheet() {
        dismissSheetAction()
    }

    private func submit() {
        guard let session = account.session else { return }
        let p = purpose.trimmingCharacters(in: .whitespaces)
        let mail = email.trimmingCharacters(in: .whitespaces)
        if p.isEmpty {
            submitError = "请填写申请用途"
            return
        }
        if consentMail && !mail.contains("@") {
            submitError = "勾选邮件通知时请填写正确的邮箱"
            return
        }
        submitting = true
        submitError = nil
        Task {
            do {
                try await CloudApi.betaApply(
                    token: session.token,
                    purpose: p,
                    platform: "ios",
                    douyinFollowed: douyin,
                    consentMail: consentMail,
                    notifyEmail: mail
                )
                if let old = status {
                    status = CloudApi.BetaStatus(
                        hasBeta: old.hasBeta,
                        betaVersionName: old.betaVersionName,
                        canApply: false,
                        blockedReason: old.blockedReason,
                        channel: old.channel,
                        granted: old.granted,
                        appStatus: "pending",
                        appVersionName: old.betaVersionName,
                        reviewNote: old.reviewNote
                    )
                }
                toast = "申请已提交，审核结果会按你的选择通知"
            } catch let e as CloudException {
                submitError = e.message
            } catch {
                submitError = "提交失败，请稍后重试"
            }
            submitting = false
        }
    }

    private func blockedText(_ s: CloudApi.BetaStatus) -> String {
        switch s.blockedReason {
        case "no_beta": return "当前没有可用的内测版本。"
        case "granted": return "你已拥有当前版本的内测权限，无需重复申请。"
        case "pending": return "申请已提交，正在等待审核。"
        case "applied": return "当前版本已提交过申请，新版本发布后可再次申请。"
        default:
            return s.appStatus != nil ? "当前版本已提交过申请。" : "暂不可申请，请稍后再试。"
        }
    }

    @MainActor
    private func loadStatus() async {
        guard let token = account.session?.token else { return }
        loading = true
        loadError = nil
        do {
            let s = try await CloudApi.betaStatus(token: token)
            status = s
            if account.session?.user.email != nil && email.isEmpty {
                email = account.session?.user.email ?? ""
            }
            if s.granted || s.channel == "beta" || s.appStatus == "approved" {
                betaLoading = true
                betaError = false
                betaInfo = nil
                switch await UpdateStore.shared.fetchBeta() {
                case .ok(let info):
                    betaInfo = info
                    if info == nil { betaError = true }
                case .offline:
                    betaInfo = nil
                    betaError = true
                }
                betaLoading = false
            }
        } catch let e as CloudException {
            loadError = e.message.isEmpty ? "内测状态读取失败" : e.message
        } catch {
            loadError = "内测状态读取失败"
        }
        loading = false
    }
}

private struct HubCheckRow: View {
    let checked: Bool
    let label: String
    let onToggle: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: onToggle) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(checked ? c.blueDeep : c.surface)
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(checked ? c.blueDeep : c.line2, lineWidth: 1)
                    if checked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .frame(width: 19, height: 19)
                Text(label)
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 更新日志

private struct ChangelogBlock: Identifiable {
    let id = UUID()
    let title: String
    let lines: [String]
}

@MainActor
private struct ChangelogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var blocks: [ChangelogBlock]?

    var body: some View {
        let c = JddPalette.of(scheme)
        HubSheetShell(title: "更新日志", showsDone: false) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16).fill(c.surface)
                    if let blocks {
                        if blocks.isEmpty {
                            Text("暂时无法获取更新日志，请检查网络后重试。")
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                                .multilineTextAlignment(.center)
                                .padding(24)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(blocks) { block in
                                        Text(block.title)
                                            .font(JddFont.cardTitle)
                                            .foregroundColor(c.text)
                                            .padding(.bottom, 6)
                                        ForEach(block.lines.indices, id: \.self) { i in
                                            Text("· \(block.lines[i])")
                                                .font(JddFont.caption)
                                                .foregroundColor(c.text)
                                                .padding(.bottom, 6)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        Spacer().frame(height: 10)
                                    }
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    } else {
                        ProgressView().tint(c.blue)
                    }
                }
                .frame(height: 420)

                JddButton(title: "在浏览器中打开官网") {
                    hubOpenURL(hubChangelogURL)
                }
                .padding(.top, 12)
                JddButton(title: "知道了", kind: .secondary) { dismiss() }
                    .padding(.top, 8)
            }
        }
        .task {
            if blocks == nil {
                blocks = await fetchChangelogs()
            }
        }
    }

    private func fetchChangelogs() async -> [ChangelogBlock] {
        func get(_ urlString: String) async -> [String: Any]? {
            guard let url = URL(string: urlString) else { return nil }
            var request = URLRequest(url: url)
            request.timeoutInterval = 8
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let status = (response as? HTTPURLResponse)?.statusCode, (200...299).contains(status),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return nil
            }
            return obj
        }
        func lines(_ o: [String: Any]) -> [String] {
            (o["changelog"] as? [Any] ?? []).compactMap { item in
                let s = "\(item)".trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
            }
        }
        var out: [ChangelogBlock] = []
        if let o = await get("https://jidiandian.top/release/latest.json") {
            let list = lines(o)
            if !list.isEmpty {
                out.append(ChangelogBlock(title: "网页 / 桌面 V\(o["version"] as? String ?? "")", lines: list))
            }
        }
        if let o = await get("https://jidiandian.top/app/latest.json") {
            let list = lines(o)
            if !list.isEmpty {
                let apk = o["apk"] as? [String: Any]
                let name = apk?["versionName"] as? String ?? ""
                let code = (apk?["versionCode"] as? NSNumber)?.intValue ?? 0
                out.append(ChangelogBlock(title: "安卓 V\(name)（\(code)）", lines: list))
            }
        }
        return out
    }
}

// MARK: - 开发者与官网

@MainActor
private struct DeveloperSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private let links: [(String, String, String)] = [
        ("GitHub", "github.com/ajietudou007/TraceDot", hubGithubURL),
        ("哔哩哔哩", "b23.tv/nBL4aXt", hubBiliURL),
        ("抖音", "v.douyin.com/sMRNgbplBkQ", hubDouyinURL),
        ("小红书", "xhslink.cn/o/9780LQiSR6U", hubXhsURL),
        ("官网", "jidiandian.top", hubSiteURL)
    ]

    var body: some View {
        let c = JddPalette.of(scheme)
        HubSheetShell(title: "开发者与官网", showsDone: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text("开发者与官网")
                    .font(JddFont.cardTitle)
                    .foregroundColor(c.text)
                Text("迹点点TraceDot 由个人开发者维护。以下平台点击即可在浏览器打开；功能说明、更新日志、下载与本项目相关数据以官网为准。")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .padding(.top, 6)
                    .padding(.bottom, 12)

                ForEach(links.indices, id: \.self) { i in
                    let link = links[i]
                    Button {
                        hubOpenURL(link.2)
                    } label: {
                        HStack(spacing: 8) {
                            Text(link.0)
                                .font(JddFont.cardTitle)
                                .foregroundColor(c.text)
                                .frame(width: 76, alignment: .leading)
                            Text(link.1)
                                .font(JddFont.bodySm)
                                .foregroundColor(c.text2)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 14, weight: .regular))
                                .foregroundColor(c.blue)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                JddButton(title: "打开官网") { hubOpenURL(hubSiteURL) }
                    .padding(.top, 8)
                JddButton(title: "知道了", kind: .secondary) { dismiss() }
                    .padding(.top, 8)
            }
        }
    }
}
