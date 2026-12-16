import SwiftUI

/// 站内消息列表（我的 → 站内消息）。首次进入先读本地缓存，再后台拉取；
/// 拉取失败只降级为「离线内容」，不影响返回与启动。
struct MessageCenterView: View {

    let onBack: () -> Void

    @StateObject private var inbox = MessageCenter.shared
    @ObservedObject private var account = CloudAccountStore.shared
    @Environment(\.colorScheme) private var scheme
    @State private var detailId: String?

    private var headSub: String {
        if inbox.state.signedOut { return "登录或激活后接收系统通知" }
        if inbox.state.loading && inbox.state.messages.isEmpty { return "正在同步…" }
        if inbox.state.offline && inbox.state.error != nil { return "系统通知 · 离线内容" }
        return "系统通知 · 未读 \(inbox.state.unread)"
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            c.bg.ignoresSafeArea()
            if let detailId {
                MessageDetailView(messageId: detailId, onBack: { self.detailId = nil })
            } else {
                VStack(spacing: 0) {
                    JddDetailBar(title: "站内消息", onBack: onBack)
                    Text(headSub)
                        .font(JddFont.caption)
                        .kerning(1.0)
                        .foregroundColor(c.text3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 10)

                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            if let err = inbox.state.error, !inbox.state.messages.isEmpty {
                                offlineBar("离线内容 · \(err)", c)
                            }
                            if inbox.state.loading && inbox.state.messages.isEmpty {
                                Text("正在同步消息…")
                                    .font(JddFont.bodySm)
                                    .foregroundColor(c.text3)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 36)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else if inbox.state.messages.isEmpty && inbox.state.signedOut {
                                JddEmptyState(title: "还没有可接收的账号",
                                              subtitle: "登录云端账号或完成激活后，就能收到系统通知",
                                              icon: JddIcon.mail)
                            } else if inbox.state.messages.isEmpty, let err = inbox.state.error {
                                VStack(spacing: 10) {
                                    JddEmptyState(title: "暂时连不上云端", subtitle: err, icon: JddIcon.mail)
                                    JddButton(title: "重试", kind: .secondary) {
                                        Task { await inbox.refresh(account.session) }
                                    }
                                }
                            } else if inbox.state.messages.isEmpty {
                                JddEmptyState(title: "暂无站内消息", subtitle: "有新通知时会出现在这里", icon: JddIcon.mail)
                            } else {
                                VStack(alignment: .leading, spacing: 0) {
                                    JddSectionHead(title: "收件箱")
                                        .padding(.horizontal, 16)
                                        .padding(.bottom, 6)
                                    ForEach(inbox.state.messages) { msg in
                                        Button {
                                            detailId = msg.id
                                        } label: {
                                            messageRow(msg, c)
                                        }
                                        .buttonStyle(.plain)
                                        if msg.id != inbox.state.messages.last?.id {
                                            Rectangle().fill(c.line2).frame(height: 1).padding(.leading, 30)
                                        }
                                    }
                                }
                                .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.surface))
                                .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))
                            }
                            Text("TraceDot · 站内消息")
                                .font(JddFont.caption)
                                .kerning(1.2)
                                .foregroundColor(c.text3)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 18)
                                .padding(.bottom, 30)
                        }
                        .padding(.horizontal, 16)
                    }
                    .scrollIndicators(.hidden)
                    .refreshable { await inbox.refresh(account.session) }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            inbox.loadCache(account.session)
            Task { await inbox.refresh(account.session) }
        }
    }

    @ViewBuilder
    private func messageRow(_ msg: CloudMessage, _ c: JddPalette) -> some View {
        let unread = msg.readAt == nil
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(unread ? c.blue : Color.clear)
                .frame(width: 7, height: 7)
                .padding(.top, 7)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(msg.title)
                        .font(JddFont.cardTitle)
                        .foregroundColor(unread ? c.text : c.text2)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(MessageText.time(msg.createdAt))
                        .font(JddFont.caption)
                        .foregroundColor(c.text3)
                }
                Text(msg.body)
                    .font(JddFont.bodySm)
                    .foregroundColor(c.text2)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Image(systemName: JddIcon.chevronRight)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(c.text3)
                .padding(.top, 4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private func offlineBar(_ text: String, _ c: JddPalette) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "info.circle")
                .font(.system(size: 12))
                .foregroundColor(c.text3)
            Text(text)
                .font(JddFont.caption)
                .foregroundColor(c.text3)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button("重试") {
                Task { await inbox.refresh(account.session) }
            }
            .font(JddFont.caption)
            .foregroundColor(c.blueDeep)
        }
        .padding(.horizontal, 4)
    }
}

/// 消息详情：进入即标记已读（本地先置已读，弱网下不等待服务端）。
struct MessageDetailView: View {

    let messageId: String
    let onBack: () -> Void

    @StateObject private var inbox = MessageCenter.shared
    @ObservedObject private var account = CloudAccountStore.shared
    @Environment(\.colorScheme) private var scheme

    private var message: CloudMessage? {
        inbox.state.messages.first { $0.id == messageId }
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(spacing: 0) {
            JddDetailBar(title: "消息详情", onBack: onBack)
            Text("SYSTEM NOTICE")
                .font(JddFont.eyebrow)
                .kerning(1.4)
                .foregroundColor(c.text3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.bottom, 10)

            ScrollView {
                if let message {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(message.title)
                            .font(JddFont.detailTitle)
                            .foregroundColor(c.text)
                        Spacer().frame(height: 8)
                        Text("发布于 \(MessageText.time(message.createdAt))" +
                             (message.expiresAt.map { " · 有效期至 \(MessageText.date($0))" } ?? " · 长期有效"))
                            .font(JddFont.caption)
                            .kerning(0.4)
                            .foregroundColor(c.text3)
                        Spacer().frame(height: 14)
                        Text(message.body)
                            .font(JddFont.body)
                            .foregroundColor(c.text)
                            .lineSpacing(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(RoundedRectangle(cornerRadius: 14).fill(c.surface))
                        if let link = message.linkUrl, !link.isEmpty {
                            Spacer().frame(height: 16)
                            JddButton(title: "打开链接", icon: "arrow.up.right.square", kind: .secondary) {
                                JddSystem.openURL(link)
                            }
                        }
                        Spacer().frame(height: 26)
                        Text("TraceDot · 系统消息")
                            .font(JddFont.caption)
                            .kerning(1.2)
                            .foregroundColor(c.text3)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                } else {
                    JddEmptyState(title: "消息不存在或已失效",
                                  subtitle: "可能已被管理员撤回，返回列表刷新试试",
                                  icon: JddIcon.mail)
                        .padding(16)
                }
            }
            .scrollIndicators(.hidden)
        }
        .task(id: messageId) {
            if let message, message.readAt == nil {
                await inbox.markRead(account.session, id: messageId)
            }
        }
    }
}

private enum MessageText {

    static func time(_ ms: Int64) -> String {
        if ms <= 0 { return "" }
        let date = Date(timeIntervalSinceMilliseconds: ms)
        let f = DateFormatter()
        f.locale = Locale.current
        let sameYear = Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: Date())
        f.dateFormat = sameYear ? "MM-dd HH:mm" : "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func date(_ ms: Int64) -> String {
        if ms <= 0 { return "" }
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date(timeIntervalSinceMilliseconds: ms))
    }
}

private extension Date {
    init(timeIntervalSinceMilliseconds ms: Int64) {
        self.init(timeIntervalSince1970: Double(ms) / 1000.0)
    }
}
