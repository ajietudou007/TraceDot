import Foundation

/// 收件箱状态：离线时保留上次成功拉取的内容，界面不因拉取失败而卡住。
struct InboxState {
    var messages: [CloudMessage] = []
    var unread: Int = 0
    var loading: Bool = false
    var error: String? = nil
    var offline: Bool = false
    var loaded: Bool = false
    var signedOut: Bool = false
}

/// 站内消息收件箱：拉取 / 已读 / 本地缓存。
/// 身份沿用现有体系：已登录用云端账号会话 token，未登录用激活 token；两者都没有时只展示空态。
/// 缓存按 token 隔离，切换账号不会串消息。
@MainActor
final class MessageCenter: ObservableObject {

    static let shared = MessageCenter()

    @Published private(set) var state = InboxState()

    private let prefsKeyPrefix = "jdd-messages.inbox.v1."
    private var identity: String?
    private var generation: Int = 0

    private init() {}

    /// 当前可用凭证：账号会话优先，其次本机激活 token。
    func tokenOf(_ session: CloudSession?) -> String? {
        if let token = session?.token, !token.isEmpty { return token }
        return ActivationStore.shared.token
    }

    private func cacheKey(_ token: String) -> String {
        // 稳定的 FNV-1a，避免 Swift hashValue 每次启动随机化导致缓存找不到
        var hash: UInt64 = 1469598103934665603
        for b in token.utf8 {
            hash ^= UInt64(b)
            hash = hash &* 1099511628211
        }
        return prefsKeyPrefix + String(hash, radix: 16)
    }

    /// 同步读缓存，用于「我的」首帧就有未读数；不会覆盖已拉取的最新状态。
    func loadCache(_ session: CloudSession?) {
        if state.loaded { return }
        guard let token = tokenOf(session), let cached = readCache(token) else { return }
        identity = token
        state.messages = cached.messages
        state.unread = cached.unread
        state.loaded = true
        state.offline = true
    }

    /// 拉取消息：失败时回落到缓存并给出可读错误；不抛出。
    func refresh(_ session: CloudSession?) async {
        guard let token = tokenOf(session), !token.isEmpty else {
            identity = nil
            generation += 1
            state = InboxState(loaded: true, signedOut: true)
            return
        }
        if token != identity {
            identity = token
            generation += 1
            let cached = readCache(token)
            state = InboxState(
                messages: cached?.messages ?? [],
                unread: cached?.unread ?? 0,
                offline: cached != nil,
                loaded: cached != nil
            )
        }
        if state.loading { return }
        let gen = generation
        state.loading = true
        state.error = nil
        state.signedOut = false

        do {
            let result = try await fetchMessages(token)
            writeCache(token, result.list, result.unread)
            if gen != generation { return }
            state = InboxState(messages: result.list, unread: result.unread,
                               loading: false, offline: false, loaded: true)
        } catch {
            if gen != generation { return }
            let cached = readCache(token)
            state.messages = cached?.messages ?? state.messages
            state.unread = cached?.unread ?? state.unread
            state.loading = false
            state.error = (error as? CloudException)?.message ?? "无法连接云端服务，请检查网络"
            state.offline = true
            state.loaded = true
        }
    }

    /// 首次请求偶发断连时自动补一次短重试；鉴权 / 服务端明确错误不重试。
    private func fetchMessages(_ token: String) async throws -> (list: [CloudMessage], unread: Int) {
        var last: Error?
        for attempt in 0..<2 {
            do {
                return try await CloudApi.messages(token: token)
            } catch let e as CloudException {
                last = e
                if e.code != "NETWORK" && e.code != "BAD_RESPONSE" { throw e }
            } catch {
                last = error
            }
            if attempt == 0 { try? await Task.sleep(nanoseconds: 350_000_000) }
        }
        throw last ?? CloudException("NETWORK", "无法连接云端服务，请检查网络")
    }

    /// 标记已读：先本地置为已读（弱网下界面立即响应），再同步服务端。
    func markRead(_ session: CloudSession?, id: String) async {
        guard let token = tokenOf(session) else { return }
        if let identity, identity != token { return }
        guard let msg = state.messages.first(where: { $0.id == id }), msg.readAt == nil else { return }

        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let updated = state.messages.map { m -> CloudMessage in
            guard m.id == id else { return m }
            return CloudMessage(id: m.id, title: m.title, body: m.body, linkUrl: m.linkUrl,
                                createdAt: m.createdAt, expiresAt: m.expiresAt, readAt: now)
        }
        let unread = updated.filter { $0.readAt == nil }.count
        state.messages = updated
        state.unread = unread
        writeCache(token, updated, unread)

        if let serverUnread = try? await CloudApi.markMessageRead(token: token, id: id),
           serverUnread >= 0, identity == token {
            state.unread = serverUnread
        }
    }

    // MARK: - 缓存

    private func writeCache(_ token: String, _ list: [CloudMessage], _ unread: Int) {
        var arr: [[String: Any]] = []
        for m in list {
            arr.append([
                "id": m.id, "title": m.title, "body": m.body,
                "linkUrl": m.linkUrl ?? NSNull(),
                "createdAt": m.createdAt,
                "expiresAt": m.expiresAt ?? NSNull(),
                "readAt": m.readAt ?? NSNull(),
            ])
        }
        let obj: [String: Any] = ["unread": unread, "messages": arr]
        if let data = try? JSONSerialization.data(withJSONObject: obj),
           let text = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(text, forKey: cacheKey(token))
        }
    }

    private func readCache(_ token: String) -> (messages: [CloudMessage], unread: Int)? {
        guard let raw = UserDefaults.standard.string(forKey: cacheKey(token)), !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let arr = obj["messages"] as? [[String: Any]] ?? []
        var list: [CloudMessage] = []
        for o in arr {
            let link = (o["linkUrl"] as? String).flatMap { $0.isEmpty || $0 == "null" ? nil : $0 }
            let expires = (o["expiresAt"] as? NSNumber)?.int64Value
            let read = (o["readAt"] as? NSNumber)?.int64Value
            list.append(CloudMessage(
                id: o["id"] as? String ?? "",
                title: o["title"] as? String ?? "",
                body: o["body"] as? String ?? "",
                linkUrl: link,
                createdAt: (o["createdAt"] as? NSNumber)?.int64Value ?? 0,
                expiresAt: (expires ?? 0) > 0 ? expires : nil,
                readAt: (read ?? 0) > 0 ? read : nil
            ))
        }
        let unread = (obj["unread"] as? NSNumber)?.intValue ?? list.filter { $0.readAt == nil }.count
        return (list, unread)
    }
}
