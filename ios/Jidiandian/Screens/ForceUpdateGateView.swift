import SwiftUI
import UIKit

/// V6 强制更新层（iOS 版）：
/// · `UpdateGate.info` 不为空就一直显示，没有关闭按钮，点遮罩只会提示不能跳过；
/// · 远端清单 `ios` 段给的是 App Store / 升级提示链接，按钮文案为「前往 App Store 更新」；
/// · 更新包由系统商店或浏览器安装，本层只负责不可绕过的提示与跳转。
struct ForceUpdateGateView: View {

    @ObservedObject private var gate = UpdateGate.shared
    @Environment(\.colorScheme) private var scheme
    @State private var note: String?

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "6.2.4"
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        if let info = gate.info {
            ZStack {
                Color.black.opacity(0.58)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        note = "请先完成版本更新，更新完成前无法返回。"
                    }

                VStack(alignment: .leading, spacing: 0) {
                    Text("发现新版本 v\(info.versionName)")
                        .font(JddFont.sectionTitle)
                        .foregroundColor(c.text)
                    Spacer().frame(height: 4)
                    Text("当前 v\(appVersion) · 必须更新后才能继续使用，本机数据不会丢失")
                        .font(JddFont.bodySm)
                        .foregroundColor(c.text3)

                    if !info.changelog.isEmpty {
                        Spacer().frame(height: 16)
                        Rectangle().fill(c.line2).frame(height: 1)
                        Spacer().frame(height: 12)
                        Text("版本更新日志")
                            .font(JddFont.groupTitle)
                            .foregroundColor(c.text2)
                        Spacer().frame(height: 8)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(info.changelog, id: \.self) { line in
                                    HStack(alignment: .top, spacing: 0) {
                                        Text("·")
                                            .font(JddFont.bodySm)
                                            .foregroundColor(c.blueDeep)
                                            .frame(width: 12, alignment: .leading)
                                        Text(line)
                                            .font(JddFont.bodySm)
                                            .foregroundColor(c.text2)
                                            .lineSpacing(4)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 220)
                        .scrollIndicators(.hidden)
                    }

                    Spacer().frame(height: 16)
                    Rectangle().fill(c.line2).frame(height: 1)
                    Spacer().frame(height: 12)

                    if let note {
                        Text(note)
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                            .lineSpacing(4)
                            .padding(.bottom, 12)
                    }

                    HStack(spacing: 12) {
                        JddButton(title: "浏览器下载", kind: .secondary) {
                            openInBrowser(info)
                        }
                        JddButton(title: "前往 App Store 更新") {
                            openStore(info)
                        }
                    }

                    Spacer().frame(height: 12)
                    Text("iOS 版无法直接安装 Android 安装包；更新完成前，此提醒不会消失，点遮罩、切到后台都无法跳过。")
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                        .lineSpacing(4)
                }
                .padding(22)
                .background(RoundedRectangle(cornerRadius: JddRadius.r5, style: .continuous).fill(c.bg))
                .overlay(RoundedRectangle(cornerRadius: JddRadius.r5, style: .continuous).stroke(c.line2, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.22), radius: 24, y: 10)
                .padding(.horizontal, 24)
            }
            .onAppear {
                if note == nil {
                    note = "当前为 iOS 端：不能安装 Android 安装包，请前往 App Store 或升级页更新。"
                }
            }
        }
    }

    // MARK: - 跳转

    private func isAppStoreLink(_ raw: String) -> Bool {
        let lower = raw.lowercased()
        return lower.contains("apps.apple.com") || lower.hasPrefix("itms-apps://") || lower.hasPrefix("https://itunes.apple.com")
    }

    private func openInBrowser(_ info: UpdateStore.Info) {
        // Android 安装包链接在 iOS 上无意义：直接打开官网下载 / 升级页
        let target = isAppStoreLink(info.downloadUrl) ? info.downloadUrl : info.pageUrl
        guard let url = URL(string: target), !target.isEmpty else {
            note = "没有可用的下载页。请稍后重试，或手动访问官网下载页。"
            return
        }
        UIApplication.shared.open(url, options: [:]) { ok in
            DispatchQueue.main.async {
                note = ok
                    ? "已打开浏览器。更新完成后返回，本提醒会自动消失。"
                    : "没有可用的浏览器打开下载页。请把链接复制到浏览器访问。"
            }
        }
    }

    private func openStore(_ info: UpdateStore.Info) {
        let link = isAppStoreLink(info.downloadUrl) ? info.downloadUrl : info.pageUrl
        guard let url = URL(string: link), !link.isEmpty else {
            note = "没有可用的升级链接。请稍后重试，或手动访问 App Store 更新。"
            return
        }
        UIApplication.shared.open(url, options: [:]) { ok in
            DispatchQueue.main.async {
                note = ok
                    ? "已打开升级页面。更新完成后返回，本提醒会自动消失。"
                    : "无法打开升级页面。请把链接复制到浏览器访问，或前往 App Store 手动更新。"
            }
        }
    }
}
