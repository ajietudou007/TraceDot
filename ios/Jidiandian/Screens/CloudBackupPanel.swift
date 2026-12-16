import SwiftUI

/// 云端备份面板（数据与备份 → 云端备份）：上传、恢复、历史版本、删除。
/// 协议与安卓 `DataHubScreen.kt` 云端段 / `CloudBackup.kt` 一致：整包 gzip + AES-GCM，零知识。
struct CloudBackupPanel: View {

    @EnvironmentObject private var app: AppState
    @ObservedObject private var account = CloudAccountStore.shared
    @Environment(\.colorScheme) private var scheme

    @State private var loading = false
    @State private var statusText = ""
    @State private var meta: CloudBackupMeta?
    @State private var unlocked = false
    @State private var note: String?

    @State private var showLock = false
    @State private var lockPwd = ""
    @State private var lockErr = ""
    @State private var pending: PendingAction?
    @State private var pendingVersion: Int?

    @State private var showVersions = false
    @State private var versions: [CloudBackupMeta] = []
    @State private var restoringVersion: Int?
    @State private var showDeleteConfirm = false
    @State private var refreshTick = 0

    private enum PendingAction {
        case status, backup, restoreAll, restoreVersion(Int), versions
    }

    private var token: String? { account.session?.token }
    private var userId: String? { account.session?.user.id }

    var body: some View {
        let c = JddPalette.of(scheme)
        JddGroup(title: "云端备份", en: "CLOUD") {
            VStack(alignment: .leading, spacing: 0) {
                // 状态
                HStack(spacing: 10) {
                    Image(systemName: JddIcon.cloud)
                        .font(.system(size: 15))
                        .foregroundColor(c.blue)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 8).fill(c.blueSoft))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(statusTitle)
                            .font(JddFont.cardTitle)
                            .foregroundColor(c.text)
                        Text(statusSub)
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                            .lineLimit(3)
                    }
                    Spacer(minLength: 0)
                    if loading { ProgressView() }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                if !account.session.isPresent {
                    divider(c)
                    Text("登录云端账号后，可在「数据与备份」里把票根与计划加密上传，换设备登录即可恢复。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                } else {
                    divider(c)
                    if !unlocked {
                        HStack(spacing: 10) {
                            Text("已登录，云端密钥尚未解锁（只保存在内存，退出即丢）")
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            smallButton("解锁", primary: true, c: c) { start(.status) }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        divider(c)
                    }
                    HStack(spacing: 8) {
                        smallButton("备份到云端", primary: true, c: c) { start(.backup) }
                        smallButton("恢复云端备份", primary: false, c: c) { start(.restoreAll) }
                        smallButton("历史版本", primary: false, c: c) { start(.versions) }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    if meta != nil {
                        HStack(spacing: 8) {
                            Spacer(minLength: 0)
                            Button {
                                if !loading { showDeleteConfirm = true }
                            } label: {
                                Text("删除云端备份")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(c.danger)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                    }
                }

                if !statusText.isEmpty {
                    divider(c)
                    Text(statusText)
                        .font(JddFont.caption)
                        .foregroundColor(c.text2)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                }

                divider(c)
                Text("备份包在本机先用 gzip 压缩、再用账号密钥 AES-GCM 加密后上传；服务端只存密文，下载后在本机解密合并（新增 / 更新 / 删除以时间戳为准）。")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)
                    .lineSpacing(4)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
            }
        }
        .onAppear { refreshLocal() }
        .onChange(of: account.session?.token) { _ in
            meta = nil
            unlocked = CloudApi.dek != nil
            refreshLocal()
        }
        .sheet(isPresented: $showLock) { lockSheet(c) }
        .sheet(isPresented: $showVersions) { versionsSheet(c) }
        .confirmationDialog("删除云端备份？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) { deleteCloud() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("云端备份将被永久删除，本机票根与计划不受影响；删除后无法从云端恢复。")
        }
        .overlay(alignment: .bottom) {
            if let note {
                JddToastBanner(text: note).padding(.bottom, 18)
            }
        }
    }

    // MARK: - 状态文案

    private var statusTitle: String {
        if account.session == nil { return "尚未登录云端账号" }
        if !unlocked { return "云端密钥未解锁" }
        if loading { return "正在同步…" }
        if let meta { return "已备份 · V\(meta.version)" }
        return "云端暂无备份"
    }

    private var statusSub: String {
        if account.session == nil { return "我的 → 账号与资料，或点上方身份卡登录" }
        if loading { return loadingText }
        if !unlocked { return "解锁后才会上传或恢复（密钥不落盘）" }
        if let meta {
            return "\(meta.recordCount) 张票根 · \(FileSize.text(meta.size)) · \(Format.when(meta.createdAt))"
        }
        return "点「备份到云端」上传当前票根与计划"
    }

    @State private var loadingText = "正在同步…"

    private func divider(_ c: JddPalette) -> some View {
        Rectangle().fill(c.line2).frame(height: 1)
    }

    private func smallButton(_ title: String, primary: Bool, c: JddPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(primary ? .white : c.text)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(primary ? c.blueDeep : c.bg))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(primary ? Color.clear : c.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(loading)
        .opacity(loading ? 0.6 : 1)
    }

    private func refreshLocal() {
        unlocked = CloudApi.dek != nil && account.session != nil
        guard let token, unlocked else { return }
        Task { await refreshStatus(token: token) }
    }

    private func showToast(_ msg: String) {
        note = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if note == msg { note = nil }
        }
    }

    // MARK: - 操作

    private func start(_ action: PendingAction) {
        guard let token, let userId, let dek = CloudApi.dek else {
            lockPwd = ""
            lockErr = ""
            pending = action
            showLock = true
            return
        }
        switch action {
        case .status:
            Task { await refreshStatus(token: token) }
        case .backup:
            Task { await backup(token: token, userId: userId, dek: dek) }
        case .restoreAll:
            Task { await restore(token: token, userId: userId, dek: dek, version: nil) }
        case .restoreVersion(let v):
            Task { await restore(token: token, userId: userId, dek: dek, version: v) }
        case .versions:
            Task { await loadVersions(token: token) }
        }
    }

    private func submitLock() {
        if lockPwd.isEmpty {
            lockErr = "请输入登录密码"
            return
        }
        let pwd = lockPwd
        do {
            try account.unlockDek(password: pwd)
            unlocked = true
            showLock = false
            lockPwd = ""
            lockErr = ""
            let action = pending
            pending = nil
            if let action {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { start(action) }
            }
        } catch let e as CloudException {
            lockErr = e.message
        } catch {
            lockErr = "解锁失败：\(error.localizedDescription)"
        }
    }

    private func refreshStatus(token: String) async {
        loading = true
        loadingText = "正在查询云端备份信息…"
        do {
            meta = try await CloudApi.backupMeta(token: token)
        } catch let e as CloudException {
            statusText = "查询备份状态失败：\(e.message)"
        } catch {
            statusText = "查询备份状态失败，请稍后重试"
        }
        loading = false
    }

    private func backup(token: String, userId: String, dek: Data) async {
        if loading { return }
        loading = true
        loadingText = "正在加密并上传…"
        statusText = "正在备份 \(app.records.count) 张票根与 \(app.plans.plans.count) 份计划…"
        do {
            let result = try await CloudBackupRepo.push(
                records: app.records, token: token, userId: userId, dek: dek,
                profileName: app.settings.profileName, profileAvatar: app.settings.profileAvatar
            )
            meta = result.meta
            statusText = "备份完成：V\(result.meta.version) · \(result.recordCount) 张票根 · \(FileSize.text(result.meta.size))"
            showToast("云端备份完成")
        } catch let e as CloudException {
            statusText = "备份失败：\(e.message)"
        } catch {
            statusText = "备份失败：\(error.localizedDescription)"
        }
        loading = false
    }

    private func restore(token: String, userId: String, dek: Data, version: Int?) async {
        if loading { return }
        loading = true
        loadingText = "正在下载并合并…"
        statusText = version == nil ? "正在下载云端最新备份…" : "正在下载云端 V\(version!) …"
        do {
            let r = try await CloudBackupRepo.restore(tickets: app.tickets, token: token,
                                                      userId: userId, dek: dek, version: version)
            if !r.profileName.isEmpty { app.settings.profileName = r.profileName }
            if !r.profileAvatar.isEmpty { app.settings.profileAvatar = r.profileAvatar }
            meta = try? await CloudApi.backupMeta(token: token)
            var parts = ["新增 \(r.added) 张", "更新 \(r.updated) 张", "移除 \(r.removed) 张"]
            if r.skipped > 0 { parts.append("跳过 \(r.skipped) 条无法解析") }
            statusText = "已从 V\(r.meta.version) 恢复：\(parts.joined(separator: " · "))"
            showToast("已恢复云端备份")
        } catch let e as CloudException {
            statusText = "恢复失败：\(e.message)"
        } catch {
            statusText = "恢复失败：\(error.localizedDescription)"
        }
        loading = false
        restoringVersion = nil
    }

    private func loadVersions(token: String) async {
        if loading { return }
        loading = true
        loadingText = "正在获取历史版本…"
        statusText = ""
        do {
            let list = try await CloudApi.backupVersions(token: token)
            versions = list
            if list.isEmpty {
                statusText = "云端还没有历史备份"
            } else {
                showVersions = true
                statusText = ""
            }
        } catch let e as CloudException {
            statusText = "获取历史版本失败：\(e.message)"
        } catch {
            statusText = "获取历史版本失败，请稍后重试"
        }
        loading = false
    }

    private func deleteCloud() {
        guard let token else { return }
        if loading { return }
        loading = true
        loadingText = "正在删除云端备份…"
        Task {
            do {
                try await CloudApi.deleteBackup(token: token)
                meta = nil
                statusText = "云端备份已删除"
                showToast("已删除云端备份")
            } catch let e as CloudException {
                statusText = "删除失败：\(e.message)"
            } catch {
                statusText = "删除失败，请稍后重试"
            }
            loading = false
        }
    }

    // MARK: - 锁密码

    @ViewBuilder
    private func lockSheet(_ c: JddPalette) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("输入登录密码解锁云端密钥（只保存在内存，退出账号即丢）")
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                SecureField("登录密码", text: $lockPwd)
                    .jddInput()
                if !lockErr.isEmpty {
                    Text(lockErr)
                        .font(JddFont.caption)
                        .foregroundColor(c.danger)
                }
                JddButton(title: "解锁", enabled: !lockPwd.isEmpty) { submitLock() }
                JddButton(title: "取消", kind: .secondary) {
                    showLock = false
                    lockPwd = ""
                    lockErr = ""
                    pending = nil
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("解锁云端密钥")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
    }

    // MARK: - 历史版本

    @ViewBuilder
    private func versionsSheet(_ c: JddPalette) -> some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if versions.isEmpty {
                        JddEmptyState(title: "还没有历史备份", subtitle: "上传一次备份后即可在这里选择旧版本恢复。", icon: JddIcon.cloud)
                    } else {
                        Text("选择一个版本恢复到本机；恢复前请确认当前数据已心中有数。")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                        ForEach(versions) { v in
                            let busy = restoringVersion == v.version
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Text("V\(v.version)")
                                        .font(JddFont.cardTitle)
                                        .foregroundColor(c.text)
                                    if let meta, meta.version == v.version {
                                        Text("最新")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundColor(c.blueDeep)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(c.blueSoft))
                                    }
                                    Spacer(minLength: 0)
                                    Button {
                                        restoringVersion = v.version
                                        guard let token, let userId, let dek = CloudApi.dek else { return }
                                        Task { await restore(token: token, userId: userId, dek: dek, version: v.version) }
                                    } label: {
                                        HStack(spacing: 5) {
                                            if busy { ProgressView().scaleEffect(0.7) }
                                            Text(busy ? "恢复中…" : "恢复此版本")
                                                .font(.system(size: 11, weight: .semibold))
                                        }
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 10)
                                        .frame(height: 30)
                                        .background(RoundedRectangle(cornerRadius: 9).fill(c.blueDeep))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(loading)
                                }
                                Text("\(v.recordCount) 张票根 · \(FileSize.text(v.size)) · \(Format.when(v.createdAt))")
                                    .font(JddFont.caption)
                                    .foregroundColor(c.text2)
                                if !v.sha256.isEmpty {
                                    Text("参考版本号前 8 位：\(v.version) · 摘要 \(String(v.sha256.prefix(8)))")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundColor(c.text3)
                                }
                            }
                            .padding(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
                            .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))
                        }
                    }
                }
                .padding(16)
            }
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("历史版本")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { showVersions = false }
                }
            }
        }
        .presentationDetents([.large])
    }
}

private extension Optional {
    var isPresent: Bool { self != nil }
}

enum FileSize {
    static func text(_ bytes: Int64) -> String {
        if bytes >= 1024 * 1024 {
            return String(format: "%.1f MB", Double(bytes) / 1024.0 / 1024.0)
        }
        if bytes >= 1024 {
            return String(format: "%.1f KB", Double(bytes) / 1024.0)
        }
        return "\(max(0, bytes)) B"
    }
}

enum Format {
    static func when(_ ms: Int64) -> String {
        if ms <= 0 { return "—" }
        let d = Date(timeIntervalSince1970: Double(ms) / 1000.0)
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }
}
