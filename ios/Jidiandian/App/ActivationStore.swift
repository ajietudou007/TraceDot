import Foundation
import SwiftUI

/// 启动门禁（云端激活码），与安卓 `ActivationStore.kt` 同一套契约：
/// 1. 首次激活必须联网 `POST /api/activate`，成功后本机只存 token；
/// 2. 冷启动与回前台静默 `POST /api/activate/verify` 复检；
/// 3. 只有云端明确给出停用 / 吊销 / 过期 / 次数用尽 / 失效才清凭证回门禁；
///    网络不可达、超时、5xx 一律保持已激活，断网照常使用；
/// 4. 回门禁只清激活凭证，票根与计划等本地数据一概不动。
@MainActor
final class ActivationStore: ObservableObject {

    static let shared = ActivationStore()

    /// 灰度保守：iOS 端上报 release 渠道（与安卓正式包一致）。
    private let channel = "release"
    private let platform = "ios"
    private let baseURL = "https://api.jidiandian.top"
    private let tokenKey = "jdd-beta-gate.v1"
    private let deviceKey = "jdd-device-id.v1"
    private let trialKey = "jdd-trial.v1"

    private let lockCodes: [String: String] = [
        "CODE_EXPIRED": "激活码已过期",
        "CODE_DISABLED": "激活码已停用",
        "CODE_REVOKED": "激活码已吊销",
        "CODE_EXHAUSTED": "激活次数已用尽",
        "CODE_NOT_STARTED": "激活码尚未生效",
        "INVALID_TOKEN": "激活码已失效",
        "INVALID_CODE": "激活码已失效",
        "CODE_NOT_FOUND": "激活码已失效",
    ]

    /// 是否已通过门禁（云端 token 或本机体验模式）。
    @Published private(set) var activated: Bool
    /// 复检后云端要求重新激活时的提示（非 nil 时回门禁页并显示原因）。
    @Published var revokeReason: String?

    private let defaults = UserDefaults.standard

    private init() {
        activated = (Self.parseToken(defaults.string(forKey: tokenKey)) != nil)
            || defaults.bool(forKey: trialKey)
    }

    var token: String? { Self.parseToken(defaults.string(forKey: tokenKey)) }

    var isTrial: Bool { activated && token == nil }

    // MARK: - 激活

    /// 返回 nil 表示成功，否则是给用户看的失败原因。
    func activate(input: String) async -> String? {
        let code = Self.normalize(input)
        if code.isEmpty { return "请先输入激活码。" }
        let body: [String: Any] = [
            "code": code,
            "deviceId": deviceId(),
            "platform": platform,
            "appVersion": Self.appVersion(),
            "channel": channel,
        ]
        guard let result = await Self.post("\(baseURL)/api/activate", body: body) else {
            return "网络不可用，请联网后重试。"
        }
        let token = result.data?["token"] as? String ?? ""
        let ok = result.data?["ok"] as? Bool ?? false
        if result.status == 200 && ok && !token.isEmpty {
            var payload: [String: Any] = ["token": token]
            if let expires = result.data?["expiresAt"] as? String, !expires.isEmpty {
                payload["expiresAt"] = expires
            }
            if let data = try? JSONSerialization.data(withJSONObject: payload),
               let text = String(data: data, encoding: .utf8) {
                defaults.set(text, forKey: tokenKey)
            }
            defaults.set(false, forKey: trialKey)
            revokeReason = nil
            activated = true
            return nil
        }
        let message = result.data?["message"] as? String ?? ""
        return message.isEmpty ? "激活码不正确，请核对后重试。" : message
    }

    /// 本机体验模式：不联网、不上云，只跳过门禁，票根仍然只存在本机。
    func startTrial() {
        defaults.set(true, forKey: trialKey)
        revokeReason = nil
        activated = true
    }

    /// 重新激活：清掉本机凭证（票根与计划不动），回到门禁页。
    func reset() {
        defaults.removeObject(forKey: tokenKey)
        defaults.set(false, forKey: trialKey)
        revokeReason = nil
        activated = false
    }

    // MARK: - 复检

    /// 静默复检：只在云端明确吊销时把用户请回门禁。
    func verify() async {
        guard let token else { return }
        guard let result = await Self.post("\(baseURL)/api/activate/verify", body: ["token": token]) else {
            return // 断网 / 超时：保持已激活
        }
        if (200...299).contains(result.status) { return }
        if result.status >= 500 { return }
        let code = result.data?["code"] as? String ?? ""
        guard let reason = lockCodes[code] else { return }
        // 只有当前 token 仍是本次复检用的 token 才清
        if self.token == token {
            defaults.removeObject(forKey: tokenKey)
            defaults.set(false, forKey: trialKey)
            activated = false
            revokeReason = reason
        }
    }

    // MARK: - 工具

    private func deviceId() -> String {
        if let existing = defaults.string(forKey: deviceKey), !existing.isEmpty { return existing }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: deviceKey)
        return id
    }

    private static func normalize(_ raw: String) -> String {
        raw.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{3000}", with: "")
            .lowercased()
    }

    private static func parseToken(_ raw: String?) -> String? {
        guard let raw, let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = obj["token"] as? String, !token.isEmpty else { return nil }
        return token
    }

    static func appVersion() -> String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "6.2.5"
    }

    private struct PostResult {
        let status: Int
        let data: [String: Any]?
    }

    private static func post(_ url: String, body: [String: Any]) async -> PostResult? {
        guard let target = URL(string: url) else { return nil }
        var request = URLRequest(url: target)
        request.httpMethod = "POST"
        request.timeoutInterval = 6
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "content-type")
        request.setValue("application/json", forHTTPHeaderField: "accept")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            return PostResult(status: status, data: json)
        } catch {
            return nil
        }
    }
}
