import Foundation
import SwiftUI

/// 更新检查：读 `https://jidiandian.top/app/latest.json`。
/// Android 读 `apk.versionCode`；iOS 优先读清单里的 `ios` 段（App Store / 升级页链接），没有时退回 `apk` 段。
/// iOS 不能自装安装包，所以命中后只做强制更新提醒 + 引导跳转。
@MainActor
final class UpdateStore: ObservableObject {

    static let shared = UpdateStore()

    struct Info: Identifiable, Equatable, Codable {
        let versionName: String
        let versionCode: Int
        let pageUrl: String
        /// iOS 段的更新链接（App Store 或升级提示页）；没有时等于 pageUrl。
        let downloadUrl: String
        let changelog: [String]
        /// true 表示来自清单的 `ios` 段。
        let ios: Bool
        var id: Int { versionCode }
    }

    enum State: Equatable {
        case idle
        case checking
        case latest
        case newer(Int)
        case failed
    }

    enum FetchResult {
        /// 拿到有效响应；info 为 nil 表示当前已是最新。
        case ok(Info?)
        /// 网络 / 服务器异常：保持本机已确认的强制结论，绝不放行。
        case offline
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var info: Info?

    private let endpoint = "https://jidiandian.top/app/latest.json"
    private let betaEndpoint = "https://jidiandian.top/app/latest-beta.json"
    private let forcedKey = "jdd-update.forced.v1"
    private let defaultPage = "https://jidiandian.top/website/#download"

    private var currentVersionCode: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") ?? 0
    }

    /// 设置页「检查新版本」：更新 state / info 并返回结果。
    @discardableResult
    func check() async -> Info? {
        state = .checking
        switch await fetch() {
        case .offline:
            state = .failed
            return nil
        case .ok(let result):
            if let result {
                info = result
                state = .newer(result.versionCode)
                saveForced(result)
                return result
            }
            info = nil
            clearForced()
            state = .latest
            return nil
        }
    }

    /// 拉一次正式清单。网络异常 / 结构不合法都返回 offline（由调用方决定是否保留旧结论）。
    func fetch() async -> FetchResult {
        await load(url: endpoint)
    }

    /// 强制读取内测清单：内测申请页展示下载入口用，不依赖本机渠道缓存（对齐安卓 `fetchBeta`）。
    func fetchBeta() async -> FetchResult {
        await load(url: betaEndpoint)
    }

    private func load(url endpoint: String) async -> FetchResult {
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let sep = endpoint.contains("?") ? "&" : "?"
        guard let url = URL(string: "\(endpoint)\(sep)t=\(stamp)") else { return .offline }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "accept")
        request.setValue("no-cache", forHTTPHeaderField: "cache-control")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode, (200...299).contains(status),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .offline
        }

        // 优先 ios 段；没有时退回 apk 段（与安卓同口径比对 versionCode）。
        let iosSection = root["ios"] as? [String: Any]
        guard let section = iosSection ?? root["apk"] as? [String: Any] else { return .offline }

        let versionName = section["versionName"] as? String ?? ""
        let versionCode = (section["versionCode"] as? NSNumber)?.intValue
            ?? Int(section["versionCode"] as? String ?? "") ?? 0
        guard !versionName.trimmingCharacters(in: .whitespaces).isEmpty, versionCode > 0 else {
            return .offline
        }
        guard versionCode > currentVersionCode else { return .ok(nil) }

        var changelog: [String] = []
        let rawLog = (section["changelog"] as? [Any]) ?? (root["changelog"] as? [Any]) ?? []
        for item in rawLog {
            let s = "\(item)"
            if !s.trimmingCharacters(in: .whitespaces).isEmpty { changelog.append(s) }
        }

        func text(_ key: String) -> String {
            (section[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var link = text("url")
        if link.isEmpty { link = text("appStoreUrl") }
        if link.isEmpty { link = text("downloadUrl") }
        if link.isEmpty { link = text("link") }

        var page = text("page")
        if page.isEmpty { page = (root["page"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        if page.isEmpty { page = defaultPage }
        if link.isEmpty { link = page }

        let result = Info(
            versionName: versionName,
            versionCode: versionCode,
            pageUrl: page,
            downloadUrl: link,
            changelog: changelog,
            ios: iosSection != nil
        )
        info = result
        return .ok(result)
    }

    // MARK: - 落盘（与安卓 UpdateStore 同名同字段，冷启动先挡再复检）

    func cachedForced() -> Info? {
        guard let raw = UserDefaults.standard.string(forKey: forcedKey), !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let info = try? JSONDecoder().decode(Info.self, from: data) else {
            clearForced()
            return nil
        }
        if info.versionCode <= currentVersionCode || info.versionName.isEmpty {
            clearForced()
            return nil
        }
        return info
    }

    func saveForced(_ info: Info) {
        if let data = try? JSONEncoder().encode(info),
           let text = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(text, forKey: forcedKey)
        }
    }

    func clearForced() {
        UserDefaults.standard.removeObject(forKey: forcedKey)
    }
}

/// 强制更新状态机（进程级）：
/// 1) 冷启动：先读落盘结论，再拉云端清单；
/// 2) 回前台（从浏览器 / 设置 / 最近任务返回）：先恢复落盘结论，再复检；
/// 3) 网络失败：保留已有结论，不关闭弹窗、不放行老版本。
@MainActor
final class UpdateGate: ObservableObject {

    static let shared = UpdateGate()

    @Published private(set) var info: UpdateStore.Info?
    @Published private(set) var checking = false

    private var booted = false
    private var lastCheckAt: Int64 = 0
    private var task: Task<Void, Never>?

    private init() {}

    func onStart() {
        if !booted {
            booted = true
            info = UpdateStore.shared.cachedForced()
        }
        refresh(fresh: false)
    }

    func onResume() {
        if let cached = UpdateStore.shared.cachedForced() { info = cached }
        refresh(fresh: true)
    }

    /// 设置页手动检查到新版本后，直接把结果抬到全局更新弹窗。
    func present(_ info: UpdateStore.Info) {
        UpdateStore.shared.saveForced(info)
        self.info = info
    }

    func refresh(fresh: Bool) {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        if checking { return }
        if !fresh && now - lastCheckAt < 3000 { return }
        lastCheckAt = now
        checking = true
        task?.cancel()
        task = Task { [weak self] in
            let result = await UpdateStore.shared.fetch()
            guard let self else { return }
            self.checking = false
            switch result {
            case .ok(let result):
                if let result, result.versionCode > self.currentVersionCode {
                    UpdateStore.shared.saveForced(result)
                    self.info = result
                } else {
                    // 已追平：清掉落盘结论，允许关闭
                    UpdateStore.shared.clearForced()
                    self.info = nil
                }
            case .offline:
                // 断网 / 官网异常：保持现有弹窗，绝不放行
                if self.info == nil { self.info = UpdateStore.shared.cachedForced() }
            }
        }
    }

    private var currentVersionCode: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") ?? 0
    }
}
