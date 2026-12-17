import SwiftUI
import Combine
import UIKit

private enum AccountPane {
    case auth, recovery, panel, edit, password
}

private enum AuthTab: String, CaseIterable {
    case login = "登录"
    case register = "注册"
    case recover = "找回密码"
}

/// 账号（S16 七视图）：登录 / 注册 / 找回 / 恢复码 / 已登录面板 / 个人资料 / 修改密码 + 退出。
/// 接口、字段、加解密与安卓 `AccountScreen.kt` 和 5.5 的云端客户端完全一致。
@MainActor
private final class AccountModel: ObservableObject {

    let account = CloudAccountStore.shared
    var settings: AppSettings?
    private var cancellables = Set<AnyCancellable>()

    @Published var pane: AccountPane
    @Published var tab: AuthTab = .login
    @Published var email = ""
    @Published var password = ""
    @Published var password2 = ""
    @Published var recoveryInput = ""
    @Published var error = ""
    @Published var success = ""
    @Published var loading = false
    @Published var recoveryCode = ""
    @Published var recoveryAfterReset = false
    @Published var copied = false
    @Published var editName = ""
    @Published var editAvatar = 0
    @Published var photoAvatar = ""
    @Published var toast: String?

    private var toastTask: Task<Void, Never>?

    init() {
        pane = CloudAccountStore.shared.session != nil ? .panel : .auth
        email = CloudAccountStore.shared.session?.user.email ?? ""
        // 账号存储里的会话 / 等级 / 徽章变化时通知视图刷新（登录、拉取资料后徽章即时出现）
        CloudAccountStore.shared.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.objectWillChange.send() }
            }
            .store(in: &cancellables)
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    func clearFeedback() {
        error = ""
        success = ""
    }

    func leaveToAuth(_ next: AuthTab) {
        tab = next
        pane = .auth
        password = ""
        password2 = ""
        recoveryInput = ""
        clearFeedback()
    }

    func goBack() -> Bool {
        switch pane {
        case .recovery, .edit, .password:
            pane = account.session != nil ? .panel : .auth
            clearFeedback()
            return false
        case .auth, .panel:
            return true
        }
    }

    private func acceptName(_ session: CloudSession) {
        guard let settings else { return }
        if settings.profileName == "TraceDot用户" {
            let local = session.user.email.components(separatedBy: "@").first ?? ""
            if !local.isEmpty {
                settings.profileName = local
            }
        }
        Task { await account.afterLogin(session, settings: settings) }
    }

    func submitLogin() {
        if loading { return }
        clearFeedback()
        let mail = CloudCrypto.normalizeEmail(email)
        if mail.isEmpty || password.isEmpty {
            error = "请输入邮箱和密码"
            return
        }
        if !CloudCrypto.validEmail(mail) {
            error = "邮箱格式不正确，请检查后重试"
            return
        }
        loading = true
        let pwd = password
        Task {
            do {
                let session = try await account.login(email: mail, password: pwd)
                acceptName(session)
                password = ""
                pane = .panel
                showToast("已登录")
            } catch let e as CloudException {
                self.error = Self.cloudMessage(e, "login")
            } catch {
                self.error = "登录失败：\(error.localizedDescription)，请稍后重试。"
            }
            loading = false
        }
    }

    func submitRegister() {
        if loading { return }
        clearFeedback()
        let mail = CloudCrypto.normalizeEmail(email)
        if mail.isEmpty || password.isEmpty || password2.isEmpty {
            error = "请填写邮箱和两次密码"
            return
        }
        if !CloudCrypto.validEmail(mail) {
            error = "邮箱格式不正确，请检查后重试"
            return
        }
        if let problem = CloudCrypto.passwordProblem(password) {
            error = "\(problem)（8–128 位，需字母与数字）"
            return
        }
        if password != password2 {
            error = "两次输入的密码不一致"
            return
        }
        loading = true
        let pwd = password
        Task {
            do {
                let result = try await account.register(email: mail, password: pwd)
                acceptName(result.session)
                recoveryCode = result.recoveryCode
                recoveryAfterReset = false
                copied = false
                password = ""
                password2 = ""
                pane = .recovery
            } catch let e as CloudException {
                self.error = Self.cloudMessage(e, "register")
            } catch {
                self.error = "注册失败：\(error.localizedDescription)，请稍后重试。"
            }
            loading = false
        }
    }

    func submitRecover() {
        if loading { return }
        clearFeedback()
        let mail = CloudCrypto.normalizeEmail(email)
        let code = CloudCrypto.normalizeRecoveryCode(recoveryInput)
        if mail.isEmpty || code.isEmpty || password.isEmpty || password2.isEmpty {
            error = "请填写邮箱、恢复码和两次新密码"
            return
        }
        if !CloudCrypto.validEmail(mail) {
            error = "邮箱格式不正确，请检查后重试"
            return
        }
        if code.count != 20 {
            error = "恢复码格式不正确，应为四组五位字符"
            return
        }
        if let problem = CloudCrypto.passwordProblem(password) {
            error = "\(problem)（8–128 位，需字母与数字）"
            return
        }
        if password != password2 {
            error = "两次输入的密码不一致"
            return
        }
        loading = true
        let pwd = password
        Task {
            do {
                let result = try await account.recover(email: mail, recoveryCode: code, nextPassword: pwd)
                acceptName(result.session)
                recoveryCode = result.recoveryCode
                recoveryAfterReset = true
                copied = false
                password = ""
                password2 = ""
                recoveryInput = ""
                pane = .recovery
            } catch let e as CloudException {
                self.error = Self.cloudMessage(e, "recover")
            } catch {
                self.error = "重置失败：\(error.localizedDescription)，请稍后重试。"
            }
            loading = false
        }
    }

    func submitPasswordChange() {
        if loading { return }
        clearFeedback()
        let mail = CloudCrypto.normalizeEmail(account.session?.user.email ?? email)
        let code = CloudCrypto.normalizeRecoveryCode(recoveryInput)
        if code.isEmpty || password.isEmpty || password2.isEmpty {
            error = "请填写恢复码和两次新密码"
            return
        }
        if code.count != 20 {
            error = "恢复码格式不正确，应为四组五位字符"
            return
        }
        if let problem = CloudCrypto.passwordProblem(password) {
            error = "\(problem)（8–128 位，需字母与数字）"
            return
        }
        if password != password2 {
            error = "两次输入的密码不一致"
            return
        }
        loading = true
        let pwd = password
        Task {
            do {
                let result = try await account.recover(email: mail, recoveryCode: code, nextPassword: pwd)
                recoveryCode = result.recoveryCode
                recoveryAfterReset = true
                copied = false
                password = ""
                password2 = ""
                recoveryInput = ""
                success = ""
                pane = .recovery
            } catch let e as CloudException {
                self.error = Self.cloudMessage(e, "recover")
            } catch {
                self.error = "重置失败：\(error.localizedDescription)，请稍后重试。"
            }
            loading = false
        }
    }

    func saveProfile() {
        if loading { return }
        clearFeedback()
        let name = editName.trimmingCharacters(in: .whitespaces)
        if name.isEmpty {
            error = "昵称不能为空"
            return
        }
        loading = true
        let avatarValue = photoAvatar.isEmpty ? String(editAvatar) : photoAvatar
        settings?.profileName = name
        settings?.profileAvatar = avatarValue
        let token = account.session?.token
        Task {
            if let token, let fail = await account.pushProfile(token: token, name: name, avatar: avatarValue) {
                showToast("已保存到本机，云端同步失败：\(fail)")
            }
            loading = false
            pane = .panel
            showToast("资料已保存")
        }
    }

    func signOut() {
        if loading { return }
        loading = true
        Task {
            await account.signOut()
            CloudMeta.set(1, [])
            email = ""
            password = ""
            password2 = ""
            recoveryInput = ""
            recoveryCode = ""
            loading = false
            leaveToAuth(.login)
            showToast("已退出登录")
        }
    }

    static func cloudMessage(_ e: CloudException, _ action: String) -> String {
        switch e.code {
        case "NETWORK": return "网络连接失败，请检查网络后重试"
        case "TIMEOUT": return "请求超时，请稍后重试"
        case "BAD_CREDENTIALS":
            return action == "login" ? "登录失败：邮箱或密码不正确，请重试。" : "密码或凭据不正确，请重试"
        case "EMAIL_TAKEN": return "该邮箱已注册，请直接登录或找回密码"
        case "BAD_RECOVERY": return "恢复码不正确，请检查后重试"
        case "NO_RECOVERY": return "该账号没有设置恢复码，无法用恢复码重设密码"
        case "ACCOUNT_DISABLED": return "账号已被停用，请联系支持"
        case "BAD_EMAIL": return "邮箱格式不正确"
        case "BAD_PASSWORD": return e.message.isEmpty ? "密码不符合要求" : e.message
        case "VAULT": return "密钥解开失败，密码或恢复码不正确"
        case "RATE_LIMITED": return e.message.isEmpty ? "操作过于频繁，请稍后再试" : e.message
        default: return e.message.isEmpty ? "请求失败，请稍后重试" : e.message
        }
    }
}

struct AccountView: View {

    let onBack: () -> Void
    let onOpenData: () -> Void

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme
    @StateObject private var model = AccountModel()

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "6.2.5"
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack(alignment: .bottom) {
            c.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head(c)
                    if model.pane == .auth {
                        authTabs(c)
                    }
                    switch model.pane {
                    case .auth: authCard(c)
                    case .recovery: recoveryCard(c)
                    case .panel: panel(c)
                    case .edit: editCard(c)
                    case .password: passwordCard(c)
                    }
                    Spacer().frame(height: 30)
                }
            }
            .scrollIndicators(.hidden)
            if let toast = model.toast {
                JddToastBanner(text: toast).padding(.bottom, 28)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            model.settings = app.settings
            if model.email.isEmpty, let mail = model.account.session?.user.email {
                model.email = mail
            }
        }
    }

    private var subtitle: String {
        model.pane == .auth ? "\(appVersion) 稳定版 · 账号与云端备份" : "账号与资料"
    }

    // MARK: - 壳层

    private func head(_ c: JddPalette) -> some View {
        HStack(spacing: 12) {
            JddIconButton(icon: JddIcon.chevronLeft, desc: "返回", tint: c.navy) {
                if model.goBack() { onBack() }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("账号")
                    .font(JddFont.detailTitle)
                    .foregroundColor(c.text)
                Text(subtitle)
                    .font(.system(size: 10, design: .monospaced))
                    .kerning(1.2)
                    .foregroundColor(c.text3)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func authTabs(_ c: JddPalette) -> some View {
        HStack(spacing: 3) {
            ForEach(AuthTab.allCases, id: \.self) { item in
                let on = item == model.tab
                Button {
                    model.tab = item
                    model.clearFeedback()
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundColor(on ? c.blueDeep : c.text2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill(on ? c.bg : Color.clear))
                }
                .buttonStyle(.plain)
                .disabled(model.loading)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 11).fill(c.surface2))
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }

    private func card<Content: View>(_ c: JddPalette, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(c.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(c.line, lineWidth: 1))
        .padding(.horizontal, 22)
    }

    private func cardTitle(_ title: String, _ lead: String, _ c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(JddFont.sectionTitle)
                .foregroundColor(c.text)
            Text(lead)
                .font(JddFont.caption)
                .foregroundColor(c.text2)
                .lineSpacing(4)
            Spacer().frame(height: 7)
        }
    }

    @ViewBuilder
    private func field(_ label: String, text: Binding<String>, placeholder: String,
                       hint: String? = nil, password: Bool = false, mono: Bool = false,
                       keyboard: UIKeyboardType = .default, enabled: Bool = true, c: JddPalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .kerning(1)
                .foregroundColor(c.text3)
            Group {
                if password {
                    SecureField(placeholder, text: text)
                } else {
                    TextField(placeholder, text: text)
                }
            }
            .keyboardType(keyboard)
            .textInputAutocapitalization(keyboard == .emailAddress ? .never : .sentences)
            .autocorrectionDisabled(keyboard == .emailAddress)
            .font(mono ? .system(size: 14, design: .monospaced) : JddFont.body)
            .foregroundColor(c.text)
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 11).fill(c.bg))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(c.line2, lineWidth: 1))
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.7)
            if let hint {
                Text(hint)
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
            }
        }
        .padding(.vertical, 11)
    }

    @ViewBuilder
    private func feedback(_ c: JddPalette) -> some View {
        if !model.error.isEmpty {
            Text(model.error)
                .font(JddFont.caption)
                .foregroundColor(Color(hex: 0xA8352C))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 9).fill(c.danger.opacity(0.12)))
                .padding(.top, 10)
        }
        if !model.success.isEmpty {
            Text(model.success)
                .font(JddFont.caption)
                .foregroundColor(c.ok)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 9).fill(c.ok.opacity(0.12)))
                .padding(.top, 10)
        }
    }

    private func primaryButton(_ title: String, ghost: Bool = false, loading: Bool = false,
                               action: @escaping () -> Void, c: JddPalette) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if loading { ProgressView().tint(ghost ? c.blueDeep : .white) }
                Text(title)
                    .font(JddFont.button)
                    .foregroundColor(ghost ? c.text : .white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12).fill(ghost ? c.bg : c.blueDeep))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(ghost ? c.line : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(loading || model.loading)
        .opacity(loading ? 0.75 : 1)
    }

    // MARK: - 登录 / 注册 / 找回

    @ViewBuilder
    private func authCard(_ c: JddPalette) -> some View {
        card(c) {
            switch model.tab {
            case .login:
                cardTitle("登录云端账号",
                          "使用TraceDot需要先登录云端账号。\(appVersion) 已开放注册、登录与云端备份，换设备登录后可直接恢复。", c)
                field("邮箱", text: $model.email, placeholder: "you@example.com",
                      keyboard: .emailAddress, enabled: !model.loading, c: c)
                field("密码", text: $model.password, placeholder: "请输入登录密码",
                      password: true, enabled: !model.loading, c: c)
                feedback(c)
                Spacer().frame(height: 14)
                primaryButton(model.loading ? "登录中…" : "登录", loading: model.loading,
                              action: { model.submitLogin() }, c: c)
                HStack {
                    Button("忘记密码？") {
                        model.leaveToAuth(.recover)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(c.blueDeep)
                    Spacer()
                    Button("注册账号") {
                        model.leaveToAuth(.register)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(c.blueDeep)
                }
                .padding(.top, 11)
                .disabled(model.loading)

            case .register:
                cardTitle("注册云端账号", "注册后会生成一串一次性恢复码，请立刻抄下并妥善保管。", c)
                field("邮箱", text: $model.email, placeholder: "you@example.com",
                      keyboard: .emailAddress, enabled: !model.loading, c: c)
                field("密码", text: $model.password, placeholder: "至少 8 位，含字母和数字",
                      hint: "至少 8 位，需同时包含字母和数字", password: true,
                      enabled: !model.loading, c: c)
                field("确认密码", text: $model.password2, placeholder: "再次输入密码",
                      password: true, enabled: !model.loading, c: c)
                feedback(c)
                Spacer().frame(height: 14)
                primaryButton(model.loading ? "注册中…" : "注册并生成恢复码", loading: model.loading,
                              action: { model.submitRegister() }, c: c)
                HStack {
                    Spacer()
                    Button("已有账号，去登录") { model.leaveToAuth(.login) }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(c.blueDeep)
                }
                .padding(.top, 11)
                .disabled(model.loading)

            case .recover:
                cardTitle("找回密码", "用注册时保存的恢复码重设密码，本机记录不会受影响。", c)
                field("邮箱", text: $model.email, placeholder: "you@example.com",
                      keyboard: .emailAddress, enabled: !model.loading, c: c)
                field("恢复码", text: $model.recoveryInput, placeholder: "XXXXX-XXXXX-XXXXX-XXXXX",
                      mono: true, enabled: !model.loading, c: c)
                field("新密码", text: $model.password, placeholder: "至少 8 位，含字母和数字",
                      password: true, enabled: !model.loading, c: c)
                field("确认新密码", text: $model.password2, placeholder: "再次输入新密码",
                      password: true, enabled: !model.loading, c: c)
                feedback(c)
                Spacer().frame(height: 14)
                primaryButton(model.loading ? "重置中…" : "重置密码并生成新恢复码", loading: model.loading,
                              action: { model.submitRecover() }, c: c)
                HStack {
                    Spacer()
                    Button("返回登录") { model.leaveToAuth(.login) }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(c.blueDeep)
                }
                .padding(.top, 11)
                .disabled(model.loading)
            }
        }
    }

    // MARK: - 恢复码

    private func recoveryCard(_ c: JddPalette) -> some View {
        card(c) {
            cardTitle(model.recoveryAfterReset ? "密码已重置" : "注册成功",
                      "下面是一次性恢复码，只显示这一次。忘记密码时，它是唯一能找回账号的凭据。", c)
            Text(model.recoveryCode)
                .font(.system(size: 17, weight: .semibold, design: .monospaced))
                .kerning(0.6)
                .foregroundColor(c.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 12).fill(c.bg))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(c.line2, lineWidth: 1))
                .textSelection(.enabled)

            Spacer().frame(height: 12)
            Text("恢复码不会再次显示，也不会同步到云端；请抄下或保存到密码管理器。")
                .font(JddFont.caption)
                .foregroundColor(c.orangeDeep)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 10).fill(c.orange.opacity(0.12)))

            Spacer().frame(height: 14)
            if model.recoveryAfterReset {
                primaryButton(model.copied ? "已复制 ✓" : "复制恢复码", ghost: true, action: {
                    UIPasteboard.general.string = model.recoveryCode
                    model.copied = true
                    model.showToast("恢复码已复制")
                }, c: c)
                Spacer().frame(height: 10)
            }
            primaryButton("我已保存，继续", action: {
                model.recoveryCode = ""
                model.copied = false
                model.pane = .panel
                model.clearFeedback()
            }, c: c)
        }
    }

    // MARK: - 已登录面板

    @ViewBuilder
    private func panel(_ c: JddPalette) -> some View {
        if let active = model.account.session {
            let settings = app.settings
            let name = settings.profileName
            let avatar = settings.profileAvatar
            let level = max(model.account.level, max(CloudMeta.level, CloudMeta.levelForRecords(app.records.count)))
            let badges = model.account.badges.isEmpty ? CloudMeta.badges : model.account.badges
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    AccAvatar(name: name, avatar: avatar, size: 46, fontSize: 17)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Text(name)
                                .font(JddFont.cardTitle)
                                .foregroundColor(c.text)
                                .lineLimit(1)
                            Text("Lv.\(level)")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(c.blueDeep)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(c.blueSoft))
                            ForEach(badges, id: \.self) { badge in
                                JddTitleBadge(badge: badge, height: 22)
                            }
                        }
                        Text(active.user.email)
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                        Text("已登录 · \(appVersion)")
                            .font(.system(size: 9, design: .monospaced))
                            .kerning(1)
                            .foregroundColor(Color(hex: 0x1B7A4B))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color(hex: 0xE4F5EB)))
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.bg))
                .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))

                VStack(spacing: 0) {
                    panelRow(icon: JddIcon.user, title: "个人资料", sub: "昵称与头像，可随时修改", danger: false, c: c) {
                        let display = settings.profileName
                        let idx = Int(settings.profileAvatar) ?? 0
                        model.editName = display == "TraceDot用户"
                            ? (active.user.email.components(separatedBy: "@").first ?? "")
                            : display
                        model.editAvatar = idx
                        model.photoAvatar = settings.profileAvatar.hasPrefix("data:image/") ? settings.profileAvatar : ""
                        model.clearFeedback()
                        model.pane = .edit
                    }
                    Divider().overlay(c.line)
                    panelRow(icon: "shield", title: "修改密码", sub: "用恢复码重置，不影响本机数据", danger: false, c: c) {
                        model.password = ""
                        model.password2 = ""
                        model.recoveryInput = ""
                        model.clearFeedback()
                        model.pane = .password
                    }
                    Divider().overlay(c.line)
                    panelRow(icon: JddIcon.cloud, title: "云端备份", sub: "上传 · 恢复 · 历史版本", danger: false, c: c) {
                        onOpenData()
                    }
                    Divider().overlay(c.line)
                    panelRow(icon: "arrow.up.doc", title: "退出登录", sub: "清除本机保存的登录凭据", danger: true, c: c) {
                        model.signOut()
                    }
                }
                .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.bg))
                .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line, lineWidth: 1))

                Text("昵称与头像会随账号同步；票根与计划的云端备份在「数据与备份」里手动上传。")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                    .padding(.horizontal, 2)
            }
            .padding(.horizontal, 16)
        }
    }

    private func panelRow(icon: String, title: String, sub: String, danger: Bool,
                          c: JddPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9).fill(c.surface2)
                    Image(systemName: icon)
                        .font(.system(size: 13))
                        .foregroundColor(danger ? c.danger : c.text2)
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(JddFont.cardTitle)
                        .foregroundColor(danger ? c.danger : c.text)
                    Text(sub)
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }
                Spacer(minLength: 0)
                Image(systemName: JddIcon.chevronRight)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(c.text3)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 个人资料

    private func editCard(_ c: JddPalette) -> some View {
        card(c) {
            cardTitle("个人资料", "昵称与头像会随账号同步；换个设备登录也能恢复。", c)
            if !model.photoAvatar.isEmpty {
                HStack(spacing: 10) {
                    if let image = MoviePoster.decode(model.photoAvatar) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 46, height: 46)
                            .clipShape(Circle())
                    }
                    Text("当前使用相册头像；选下方颜色会替换掉它")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }
                Spacer().frame(height: 10)
            }
            Text("头像")
                .font(JddFont.eyebrow)
                .foregroundColor(c.text3)
            Spacer().frame(height: 8)
            HStack(spacing: 10) {
                ForEach(AccAvatar.colors.indices, id: \.self) { index in
                    let on = index == model.editAvatar
                    Button {
                        model.editAvatar = index
                        model.photoAvatar = ""
                    } label: {
                        ZStack {
                            Circle()
                                .fill(on ? c.blue.opacity(0.14) : Color.clear)
                                .frame(width: 48, height: 48)
                            Circle()
                                .fill(AccAvatar.colors[index])
                                .frame(width: 42, height: 42)
                                .overlay(Circle().stroke(on ? c.blue : Color.clear, lineWidth: 2))
                                .overlay(
                                    Text(String(model.editName.first ?? "T").uppercased())
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundColor(.white)
                                )
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer().frame(height: 12)
            VStack(alignment: .leading, spacing: 6) {
                Text("昵称")
                    .font(.system(size: 11, weight: .semibold))
                    .kerning(1)
                    .foregroundColor(c.text3)
                TextField("输入昵称", text: $model.editName)
                    .font(JddFont.body)
                    .foregroundColor(c.text)
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 11).fill(c.bg))
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(c.line2, lineWidth: 1))
                    .disabled(model.loading)
            }
            .padding(.vertical, 11)
            feedback(c)
            Spacer().frame(height: 14)
            primaryButton(model.loading ? "保存中…" : "保存资料", loading: model.loading,
                          action: { model.saveProfile() }, c: c)
            Spacer().frame(height: 10)
            primaryButton("取消", ghost: true, action: {
                model.clearFeedback()
                model.pane = .panel
            }, c: c)
        }
    }

    // MARK: - 修改密码

    private func passwordCard(_ c: JddPalette) -> some View {
        card(c) {
            cardTitle("修改密码", "用恢复码重置密码，本机记录不会被清除。完成后会生成新的恢复码，请立即保存。", c)
            field("账号", text: .constant(model.account.session?.user.email ?? model.email),
                  placeholder: "", enabled: false, c: c)
            field("恢复码", text: $model.recoveryInput, placeholder: "注册时生成的那串验证码",
                  mono: true, enabled: !model.loading, c: c)
            field("新密码", text: $model.password, placeholder: "至少 8 位，含字母和数字",
                  password: true, enabled: !model.loading, c: c)
            field("确认新密码", text: $model.password2, placeholder: "再次输入新密码",
                  password: true, enabled: !model.loading, c: c)
            feedback(c)
            Spacer().frame(height: 14)
            primaryButton(model.loading ? "提交中…" : "确认修改", loading: model.loading,
                          action: { model.submitPasswordChange() }, c: c)
            Spacer().frame(height: 9)
            primaryButton("取消", ghost: true, action: {
                model.clearFeedback()
                model.pane = .panel
            }, c: c)
        }
    }
}

/// 头像：相册图片（data URL）优先，否则调色板底色 + 首字。
struct AccAvatar: View {
    let name: String
    let avatar: String
    var size: CGFloat = 46
    var fontSize: CGFloat = 17

    static let colors: [Color] = [
        Color(hex: 0x2E7FF2), Color(hex: 0xD0603A), Color(hex: 0x2F6B4F),
        Color(hex: 0x6B4A8C), Color(hex: 0xB8891A),
    ]

    var body: some View {
        let index = Int(avatar) ?? 0
        let color = Self.colors[((index % Self.colors.count) + Self.colors.count) % Self.colors.count]
        ZStack {
            Circle().fill(color)
            if let image = MoviePoster.decode(avatar) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(String(name.first ?? "T").uppercased())
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundColor(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}
