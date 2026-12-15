import SwiftUI

/// 我的（原型 S13）：页头统计（真实账本）+ 身份卡 + 消息 + 智能与规划 + 查询与播报 + 数据与设置。
struct ProfileScreen: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var scheme

    @State private var showData = false
    @State private var showSettings = false
    @State private var showPending: String?

    private var stats: MapStats { MapStatsBuilder.build(app.records) }

    private var year: String {
        app.records.compactMap { DateText.year($0.date) }.max()
            ?? String(Calendar.current.component(.year, from: Date()))
    }

    private var yearCount: Int {
        app.records.filter { DateText.year($0.date) == year }.count
    }

    private var level: Int {
        max(1, min(9, 1 + app.records.count / 12))
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                identityCard

                JddGroup(title: "消息与通知", en: "MESSAGES") {
                    JddGroupRow(icon: JddIcon.mail, title: "站内消息",
                                subtitle: "登录或激活后接收系统通知", divider: false) {
                        showPending = "站内消息"
                    }
                }

                JddGroup(title: "智能与规划", en: "AI · PLAN") {
                    JddGroupRow(icon: JddIcon.sparkles, title: "AI 设置",
                                subtitle: "供应商 · 模型 · 连接测试") { showPending = "AI 设置" }
                    JddGroupRow(icon: JddIcon.trophy, title: "我的成就",
                                subtitle: "徽章墙 · 进度与隐藏成就") { showPending = "我的成就" }
                    JddGroupRow(icon: JddIcon.distance, title: "行程规划",
                                subtitle: "按收藏偏好生成路线") { app.select(.plans) }
                    JddGroupRow(icon: JddIcon.chart, title: "年度回顾",
                                subtitle: "\(year) 年，\(yearCount) 张票根", divider: false) {
                        showPending = "年度回顾"
                    }
                }

                JddGroup(title: "查询与播报", en: "QUERY · VOICE") {
                    JddGroupRow(icon: JddIcon.train, title: "铁路查询",
                                subtitle: "按车次号查时刻表与正晚点 · 可存成票根") { showPending = "铁路查询" }
                    JddGroupRow(icon: JddIcon.megaphone, title: "语音广播",
                                subtitle: "车站播报 · 车次 · 模板 · 音色", divider: false) {
                        showPending = "语音广播"
                    }
                }

                JddGroup(title: "数据与设置", en: "DATA · SETTINGS") {
                    JddGroupRow(icon: JddIcon.cloud, title: "数据与备份",
                                subtitle: "导出 · 清除全部") { showData = true }
                    JddGroupRow(icon: JddIcon.settings, title: "设置与关于",
                                subtitle: "外观 · 版本 · 隐私", divider: false) { showSettings = true }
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
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .alert("功能接入中", isPresented: Binding(
            get: { showPending != nil },
            set: { if !$0 { showPending = nil } }
        )) {
            Button("好", role: .cancel) { showPending = nil }
        } message: {
            Text("「\(showPending ?? "")」在下一批次接入：需要云端账号、AI 供应商配置与内容接口。")
        }
    }

    // MARK: - 页头

    private var header: some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 4) {
            Text("我的")
                .font(JddFont.pageTitle)
                .foregroundColor(c.text)
            Text("\(stats.total) 张票根 · \(stats.lit) 座城市 · \(fmtInt(stats.km)) 公里 · ¥\(fmtInt(stats.spend)) 票面合计")
                .font(JddFont.body)
                .foregroundColor(c.text3)
        }
    }

    private var identityCard: some View {
        let c = JddPalette.of(scheme)
        let name = app.settings.profileName
        return HStack(spacing: 13) {
            ZStack {
                Circle().fill(LinearGradient(colors: [c.blue, c.blueDeep],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(String(name.prefix(1)))
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
            }
            .frame(width: 54, height: 54)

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
                    Spacer(minLength: 0)
                }
                Text("本机档案 · 未登录")
                    .font(JddFont.caption)
                    .kerning(0.6)
                    .foregroundColor(c.text2)
            }

            JddIconButton(icon: JddIcon.edit, desc: "账号与资料") {
                showPending = "账号与资料"
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line2, lineWidth: 1))
        .jddShadow(2, scheme: scheme)
    }

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "6.2.4"
    }
}

// MARK: - 数据与备份

private struct DataSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var exportURL: URL?
    @State private var showClear = false

    var body: some View {
        let c = JddPalette.of(scheme)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("票根 \(app.records.count) 张 · 计划 \(app.plans.plans.count) 份")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)

                    if let exportURL {
                        ShareLink(item: exportURL) {
                            HStack(spacing: 6) {
                                Image(systemName: JddIcon.download).font(.system(size: 13, weight: .semibold))
                                Text("导出票根 JSON").font(JddFont.button).kerning(0.96)
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.blue))
                        }
                    } else {
                        JddButton(title: "生成导出文件") { exportURL = writeExport() }
                    }

                    Text("导出文件是 `trip-ledger.records.v1` 快照，与安卓端备份同一套字段，可互相导入。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)

                    JddButton(title: "清除全部票根", kind: .danger, enabled: !app.records.isEmpty) {
                        showClear = true
                    }

                    JddButton(title: "关闭", kind: .secondary) { dismiss() }
                }
                .padding(20)
            }
            .navigationTitle("数据与备份")
            .navigationBarTitleDisplayMode(.inline)
        }
        .confirmationDialog("清除全部票根？", isPresented: $showClear, titleVisibility: .visible) {
            Button("清除", role: .destructive) { app.tickets.clear() }
            Button("取消", role: .cancel) {}
        }
    }

    private func writeExport() -> URL? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(app.records) else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("迹点点票根-\(AlbumModel.todayText).json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

// MARK: - 设置与关于

private struct SettingsSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private let themes = [("auto", "跟随系统"), ("light", "浅色"), ("dark", "深色")]

    var body: some View {
        let c = JddPalette.of(scheme)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("外观")
                        .font(JddFont.groupTitle)
                        .kerning(0.72)
                        .foregroundColor(c.text2)

                    HStack(spacing: 8) {
                        ForEach(themes, id: \.0) { key, label in
                            JddChip(text: label, active: app.settings.theme == key) {
                                app.settings.theme = key
                            }
                        }
                        Spacer(minLength: 0)
                    }

                    Text("名称")
                        .font(JddFont.groupTitle)
                        .kerning(0.72)
                        .foregroundColor(c.text2)
                        .padding(.top, 8)

                    TextField("昵称", text: Binding(
                        get: { app.settings.profileName },
                        set: { app.settings.profileName = $0 }
                    ))
                    .font(JddFont.body)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 10).fill(c.surface))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(c.line, lineWidth: 1))

                    Divider().overlay(c.line2).padding(.vertical, 4)

                    HStack {
                        Text("版本").font(JddFont.body).foregroundColor(c.text)
                        Spacer()
                        Text(versionText).font(JddFont.caption).foregroundColor(c.text3)
                    }
                    HStack {
                        Text("数据").font(JddFont.body).foregroundColor(c.text)
                        Spacer()
                        Text("本地优先 · 不上传").font(JddFont.caption).foregroundColor(c.text3)
                    }
                    Text("迹点点把每一张票根留在本机：没有账号也能用，导出即完整快照。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .padding(.top, 4)

                    JddButton(title: "关闭", kind: .secondary) { dismiss() }
                        .padding(.top, 8)
                }
                .padding(20)
            }
            .navigationTitle("设置与关于")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var versionText: String {
        let v = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "6.2.4"
        let b = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
        return "V\(v) (\(b))"
    }
}
