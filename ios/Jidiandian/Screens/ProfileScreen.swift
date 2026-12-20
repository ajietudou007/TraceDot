import SwiftUI

/// 我的（原型 S13）：页头统计（真实账本）+ 身份卡 + 消息 + 智能与规划 + 查询与播报 + 数据与设置。
/// 十个入口全部接入真实页面：站内消息 / 账号 / 云备份 / AI / 成就 / 年度回顾 / 铁路查询 / 语音广播。
struct ProfileScreen: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme

    @ObservedObject private var account = CloudAccountStore.shared
    @ObservedObject private var activation = ActivationStore.shared
    @StateObject private var inbox = MessageCenter.shared

    @State private var showData = false
    @State private var showSettings = false
    @State private var showAccount = false
    @State private var showMessages = false
    @State private var showReport = false
    @State private var showAchievements = false
    @State private var showVoice = false
    @State private var showQuery = false
    @State private var showAiSettings = false
    @State private var showAiPlan = false

    private var stats: MapStats {
        app.cachedStats(key: "all") { MapStatsBuilder.build(app.records) }
    }

    private var level: Int {
        max(account.level, max(CloudMeta.level, CloudMeta.levelForRecords(app.records.count)))
    }

    private var badges: [String] {
        account.badges.isEmpty ? CloudMeta.badges : account.badges
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                identityCard
                statsCard

                JddGroup(title: "消息与通知") {
                    JddGroupRow(icon: JddIcon.mail, title: "站内消息",
                                badge: inbox.state.unread, divider: false) {
                        showMessages = true
                    }
                }

                JddGroup(title: "智能与规划") {
                    JddGroupRow(icon: JddIcon.sparkles, title: "AI 设置") { showAiSettings = true }
                    JddGroupRow(icon: JddIcon.trophy, title: "我的成就") { showAchievements = true }
                    JddGroupRow(icon: JddIcon.distance, title: "行程规划") { showAiPlan = true }
                    JddGroupRow(icon: JddIcon.chart, title: "年度回顾", divider: false) {
                        showReport = true
                    }
                }

                JddGroup(title: "查询与播报") {
                    JddGroupRow(icon: JddIcon.train, title: "铁路查询") { showQuery = true }
                    JddGroupRow(icon: JddIcon.megaphone, title: "语音广播", divider: false) {
                        showVoice = true
                    }
                }

                JddGroup(title: "数据与设置") {
                    JddGroupRow(icon: JddIcon.cloud, title: "数据与备份") { showData = true }
                    JddGroupRow(icon: JddIcon.settings, title: "设置与关于", divider: false) { showSettings = true }
                }

                VStack(spacing: 4) {
                    Text("TraceDot · V\(appVersion) 正式版")
                        .font(JddFont.caption)
                        .kerning(1.2)
                        .foregroundColor(c.text3)
                    Text("票根是抵达的证据")
                        .font(JddFont.eyebrow)
                        .kerning(1.6)
                        .foregroundColor(c.text3.opacity(0.8))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, JddSpace.contentBottom)
        }
        .scrollIndicators(.hidden)
        .background(JddPageBackground(scheme: scheme))
        .sheet(isPresented: $showData) { DataSheet() }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsHubView(onBack: { showSettings = false }, onOpenData: {
                showSettings = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showData = true }
            })
            .environmentObject(app)
        }
        .fullScreenCover(isPresented: $showAccount) {
            AccountView(onBack: { showAccount = false }, onOpenData: {
                showAccount = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showData = true }
            })
            .environmentObject(app)
        }
        .fullScreenCover(isPresented: $showMessages) {
            MessageCenterView(onBack: { showMessages = false })
        }
        .fullScreenCover(isPresented: $showReport) {
            ReportView(records: app.records, onClose: { showReport = false }, onGoStudios: {
                showReport = false
                app.select(.studios)
            })
        }
        .fullScreenCover(isPresented: $showAchievements) {
            AchievementSheetView(records: app.records, onClose: { showAchievements = false })
        }
        .fullScreenCover(isPresented: $showVoice) {
            VoiceBroadcastView(onBack: { showVoice = false })
        }
        .fullScreenCover(isPresented: $showQuery) {
            RailQueryView(onBack: { showQuery = false })
        }
        .fullScreenCover(isPresented: $showAiSettings) {
            AiSettingsView(onBack: { showAiSettings = false })
        }
        .fullScreenCover(isPresented: $showAiPlan) {
            AiPlanView(onBack: { showAiPlan = false }, onSaved: { id in
                showAiPlan = false
                app.select(.plans)
                app.push(.planDetail(id))
            })
            .environmentObject(app)
        }
        .onAppear {
            inbox.loadCache(account.session)
            Task { await inbox.refresh(account.session) }
            Task { await account.refreshProfile() }
        }
        .onChange(of: account.session?.token) { _ in
            Task { await inbox.refresh(account.session) }
            Task { await account.refreshProfile() }
        }
    }

    // MARK: - 页头

    private var header: some View {
        let c = JddPalette.of(scheme)
        return Text("我的")
            .font(JddFont.pageTitle)
            .foregroundColor(c.text)
    }

    /// 统计英雄卡（对齐安卓 6.3.1）：左侧张票根数，右侧城市 / 公里 / 票面合计。
    private var statsCard: some View {
        let c = JddPalette.of(scheme)
        return HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text("张票根")
                    .font(.system(size: 12, weight: .semibold))
                    .kerning(0.2)
                    .foregroundColor(c.blue)
                Text("\(stats.total)")
                    .font(.system(size: 32, weight: .bold))
                    .kerning(-0.6)
                    .foregroundColor(c.blue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: 108, alignment: .leading)
            }
            .frame(width: 108, alignment: .leading)

            VStack(spacing: 8) {
                heroStatRow("座城市", "\(stats.lit)")
                heroStatRow("公里", fmtInt(stats.km))
                heroStatRow("票面合计", "¥\(fmtInt(stats.spend))")
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 18)
        .padding(.top, 15)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
        .jddShadow(2, scheme: scheme)
    }

    private func heroStatRow(_ label: String, _ value: String) -> some View {
        let c = JddPalette.of(scheme)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(c.text3)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .kerning(-0.2)
                .foregroundColor(c.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private var identityCard: some View {
        let c = JddPalette.of(scheme)
        let name = app.settings.profileName
        let shownBadges = badges
        let logged = account.session != nil
        return HStack(spacing: 13) {
            AccAvatar(name: name, avatar: app.settings.profileAvatar, size: 54, fontSize: 22)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Text(name)
                        .font(JddFont.title)
                        .kerning(0.3)
                        .foregroundColor(c.text)
                        .lineLimit(1)
                    Text("Lv.\(level)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(c.blueDeep)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(c.blueSoft))
                    ForEach(shownBadges, id: \.self) { badge in
                        JddTitleBadge(badge: badge, height: 22)
                    }
                    Spacer(minLength: 0)
                }
                Text(logged
                     ? "已登录 · \(account.session?.user.email ?? "")"
                     : (activation.token != nil ? "已激活 · 本机档案" : "本机档案 · 未登录"))
                    .font(JddFont.caption)
                    .kerning(0.6)
                    .foregroundColor(c.text2)
                    .lineLimit(1)
            }

            JddIconButton(icon: JddIcon.edit, desc: "账号与资料") {
                showAccount = true
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
        .jddShadow(2, scheme: scheme)
    }

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "6.3.1"
    }
}

// MARK: - 数据与备份

@MainActor
private struct DataSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var account = CloudAccountStore.shared

    @State private var exportURL: URL?
    @State private var showClear = false
    @State private var showImporter = false
    @State private var note: String?

    @State private var confirmDeleteSamples = false
    @State private var samplesBusy = false
    @State private var showSamplesLock = false
    @State private var lockPassword = ""

    private var sampleCount: Int {
        app.records.filter { TicketRecord.isSample($0) }.count
    }

    private var samplesScopeText: String {
        account.session != nil
            ? "，并同步从云端最新备份中移除示例、写入删除标记，其他设备下次同步也会自动删除。"
            : "。当前未登录，仅删除本机示例；登录后可再次操作清理云端。"
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("票根 \(app.records.count) 张 · 计划 \(app.plans.plans.count) 份")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)

                    CloudBackupPanel()

                    JddGroup(title: "示例数据") {
                        JddGroupRow(
                            icon: "trash",
                            title: samplesBusy ? "正在删除示例…" : "删除云端及本地示例",
                            subtitle: sampleCount > 0
                                ? "本机 \(sampleCount) 条示例；同时从云端备份中清除，不影响自己的行程"
                                : (account.session == nil ? "本机暂无示例；登录后可清理云端备份中的示例"
                                                          : "本机暂无示例；可从云端备份中清除示例记录"),
                            divider: false,
                            danger: true
                        ) {
                            if !samplesBusy { confirmDeleteSamples = true }
                        }
                    }

                    JddGroup(title: "本机导出与导入", en: "LOCAL") {
                        VStack(alignment: .leading, spacing: 12) {
                            if let exportURL {
                                ShareLink(item: exportURL) {
                                    HStack(spacing: 6) {
                                        Image(systemName: JddIcon.download).font(.system(size: 13, weight: .semibold))
                                        Text("分享导出文件").font(JddFont.button).kerning(0.96)
                                    }
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 48)
                                    .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.blue))
                                }
                            } else {
                                JddButton(title: "生成导出文件") { exportURL = DataPort.writeExport(records: app.records) }
                            }

                            Text("导出文件是 `trip-ledger.records.v1` 快照，与安卓端备份同一套字段，可互相导入。")
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)

                            JddButton(title: "导入票根备份", icon: JddIcon.download, kind: .secondary) {
                                showImporter = true
                            }

                            JddButton(title: "导入 40 张示例票根", icon: JddIcon.sparkles, kind: .secondary) {
                                Task {
                                    let added = await DataPort.importSamples(into: app.tickets)
                                    note = added > 0 ? "已导入 \(added) 张示例票根。" : "示例票根已经在珍藏册里了。"
                                }
                            }

                            JddButton(title: "清除全部票根", kind: .danger, enabled: !app.records.isEmpty) {
                                showClear = true
                            }
                        }
                        .padding(12)
                    }

                    JddButton(title: "关闭", kind: .secondary) { dismiss() }
                }
                .padding(20)
            }
            .navigationTitle("数据与备份")
            .navigationBarTitleDisplayMode(.inline)
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: DataPort.importTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let url = urls.first else { return }
                if let records = DataPort.readRecords(from: url) {
                    app.tickets.save(records)
                    note = "已导入 \(records.count) 条票根。"
                } else {
                    note = "这个文件不是迹点点能识别的备份格式。"
                }
            case .failure:
                note = "读取文件失败。"
            }
        }
        .alert("数据与备份", isPresented: Binding(
            get: { note != nil },
            set: { if !$0 { note = nil } }
        )) {
            Button("好", role: .cancel) { note = nil }
        } message: {
            Text(note ?? "")
        }
        .confirmationDialog("清除全部票根？", isPresented: $showClear, titleVisibility: .visible) {
            Button("清除", role: .destructive) { app.tickets.clear() }
            Button("取消", role: .cancel) {}
        }
        .alert("删除云端及本地示例？", isPresented: $confirmDeleteSamples) {
            Button("确认删除", role: .destructive) { runDeleteSamples() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将删除本机 \(sampleCount) 条示例票根\(samplesScopeText)\n\n不会影响你自己导入或创建的行程记录。")
        }
        .alert("解锁云端备份", isPresented: $showSamplesLock) {
            SecureField("登录密码", text: $lockPassword)
            Button("取消", role: .cancel) { lockPassword = "" }
            Button("解锁并继续") {
                let pwd = lockPassword
                lockPassword = ""
                if (try? account.unlockDek(password: pwd)) != nil {
                    runDeleteSamples()
                } else {
                    note = "解锁失败：密码不正确。"
                }
            }
        } message: {
            Text("删除示例会同步清理云端最新备份，需要先解锁备份密钥（密钥只保存在内存）。")
        }
    }

    private func runDeleteSamples() {
        let active = account.session
        if samplesBusy { return }
        if active != nil && CloudApi.dek == nil {
            lockPassword = ""
            showSamplesLock = true
            return
        }
        samplesBusy = true
        let dek = active != nil ? CloudApi.dek : nil
        Task {
            do {
                let result = try await CloudBackupRepo.deleteSamples(
                    tickets: app.tickets,
                    token: active?.token,
                    userId: active?.user.id,
                    dek: dek
                )
                var parts: [String] = []
                if result.localRemoved > 0 { parts.append("已删除本机 \(result.localRemoved) 条示例") }
                if active != nil {
                    if !result.cloudHadBackup {
                        parts.append(result.localRemoved > 0 ? "云端暂无备份" : "云端暂无备份，本机也没有示例")
                    } else if result.cloudUpdated {
                        parts.append("云端最新备份已同步移除 \(result.cloudRemoved) 条示例并写入删除标记")
                    } else if result.localRemoved == 0 {
                        parts.append("本机与云端均未发现示例记录")
                    }
                } else {
                    parts.append(result.localRemoved > 0 ? "未登录，云端未处理" : "本机没有示例记录（未登录，云端未处理）")
                }
                note = parts.joined(separator: "，")
            } catch let e as CloudException {
                note = e.message.isEmpty ? "删除示例失败" : e.message
            } catch {
                note = "删除示例失败"
            }
            samplesBusy = false
        }
    }
}


