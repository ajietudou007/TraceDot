import Foundation

/// AI 配置与 5.5 localStorage / 安卓 DataStore 同名键：
/// jdd-ai-provider.v1 / jdd-ai-base-url.v1 / jdd-ai-model.v1 / jdd-ai-key.v1
enum AiDefaults {
    static let providerBuiltin = "builtin"
    static let providerCustom = "custom"
    static let endpoint = "https://api.agnes-ai.cn/v1/chat/completions"
    static let model = "agnes-3.0-flash"
    static let disclaimer = "内容由 AI 生成，仅供参考；天气与票价属于预估，出行前请自行核实开放与预约信息。"
    static let generateTimeout: Double = 330
    static let testTimeout: Double = 25
}

struct AiSettings {
    var provider: String = AiDefaults.providerBuiltin
    var baseUrl: String = ""
    var model: String = ""
    var key: String = ""

    var isCustom: Bool { provider == AiDefaults.providerCustom }
}

/// AI 配置存储（UserDefaults）。保存即生效，下一次生成立即读取最新值。
final class AiConfigStore: ObservableObject {

    static let shared = AiConfigStore()

    private enum Key {
        static let provider = "jdd-ai-provider.v1"
        static let baseUrl = "jdd-ai-base-url.v1"
        static let model = "jdd-ai-model.v1"
        static let apiKey = "jdd-ai-key.v1"
    }

    @Published private(set) var settings: AiSettings

    init(defaults: UserDefaults = .standard) {
        let storedProvider = defaults.string(forKey: Key.provider) ?? AiDefaults.providerBuiltin
        settings = AiSettings(
            provider: storedProvider == AiDefaults.providerCustom ? AiDefaults.providerCustom : AiDefaults.providerBuiltin,
            baseUrl: defaults.string(forKey: Key.baseUrl) ?? "",
            model: defaults.string(forKey: Key.model) ?? "",
            key: defaults.string(forKey: Key.apiKey) ?? ""
        )
    }

    func reload() {
        let d = UserDefaults.standard
        let storedProvider = d.string(forKey: Key.provider) ?? AiDefaults.providerBuiltin
        settings = AiSettings(
            provider: storedProvider == AiDefaults.providerCustom ? AiDefaults.providerCustom : AiDefaults.providerBuiltin,
            baseUrl: d.string(forKey: Key.baseUrl) ?? "",
            model: d.string(forKey: Key.model) ?? "",
            key: d.string(forKey: Key.apiKey) ?? ""
        )
    }

    func saveCustom(baseUrl: String, model: String, key: String) {
        let d = UserDefaults.standard
        d.set(AiDefaults.providerCustom, forKey: Key.provider)
        d.set(baseUrl, forKey: Key.baseUrl)
        d.set(model, forKey: Key.model)
        d.set(key, forKey: Key.apiKey)
        reload()
    }

    func saveBuiltin(customKey: String) {
        let d = UserDefaults.standard
        d.set(AiDefaults.providerBuiltin, forKey: Key.provider)
        if customKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            d.removeObject(forKey: Key.apiKey)
        } else {
            d.set(customKey, forKey: Key.apiKey)
        }
        reload()
    }
}

/// 内置 Key 的轻度混淆载体，直接复刻 5.5 `ai-osFfRusq.js` 的 c()。
enum BuiltinAiKey {

    private static let cipher =
        "E0BBB9E03FBBF021A0DCDC178A38C76EF14580804FA38417435948D143EE0D21" +
        "EE1AA6770F384ECF058D7F0D44EECDB14459DC17FB4CDED4392D7C389CFE21" +
        "A6435948D1AECD20D14369B9EE3F27A641F04C7AEEA8D220A6CDD8D9F803" +
        "D24117EABAD8B56F0FB019787CBBF810C72D2AB0BB871440C7DB2DD591BBF8" +
        "F10DC9144477"

    private static let perm: [Int] = [
        21, 143, 150, 208, 254, 140, 177, 162, 218, 58, 75, 153, 6, 128, 52, 216,
        31, 176, 42, 223, 200, 1, 107, 201, 9, 230, 192, 183, 65, 168, 80, 252,
        2, 142, 155, 104, 186, 36, 59, 30, 212, 196, 220, 225, 233, 226, 51, 79,
        99, 234, 70, 108, 167, 215, 10, 170, 232, 53, 94, 110, 60, 166, 85, 66,
        175, 197, 174, 23, 81, 182, 154, 123, 253, 3, 41, 24, 184, 105, 109, 255,
        251, 195, 138, 247, 160, 78, 63, 205, 213, 189, 156, 229, 129, 100, 241,
        222, 22, 214, 249, 45, 242, 37, 235, 248, 221, 185, 161, 239, 92, 131,
        120, 139, 46, 33, 11, 163, 126, 62, 164, 141, 190, 73, 55, 97, 16, 111,
        76, 20, 71, 127, 133, 39, 34, 171, 77, 84, 117, 244, 101, 130, 194, 32,
        179, 8, 12, 118, 210, 191, 147, 159, 40, 136, 15, 228, 115, 209, 35, 106,
        145, 224, 172, 173, 91, 236, 67, 199, 165, 219, 95, 25, 50, 47, 203, 243,
        157, 124, 74, 204, 178, 19, 125, 113, 148, 231, 132, 202, 119, 180, 96,
        116, 144, 68, 0, 102, 83, 86, 69, 61, 54, 151, 206, 29, 28, 152, 250, 44,
        112, 26, 17, 207, 169, 158, 134, 82, 49, 188, 56, 122, 198, 64, 4, 135,
        103, 146, 89, 43, 114, 187, 18, 72, 38, 14, 217, 211, 137, 48, 93, 246,
        88, 237, 13, 5, 193, 121, 98, 57, 149, 245, 7, 238, 227, 181, 87, 90, 27,
        240,
    ]

    private static let salt: [Int] = [74, 100, 100, 86, 53, 35, 75, 57]

    private static let cached: String = decode(cipher)

    static var value: String { cached }
    static var available: Bool { !cached.isEmpty }

    static func decode(_ input: String) -> String {
        let hex = input.filter { $0.isHexDigit }
        if hex.isEmpty || hex.count % 2 != 0 { return "" }
        let chars = Array(hex)
        var bytes = [Int](repeating: 0, count: chars.count / 2)
        for i in 0..<bytes.count {
            let pair = String(chars[i * 2]) + String(chars[i * 2 + 1])
            guard let v = Int(pair, radix: 16) else { return "" }
            bytes[i] = v
        }
        for i in bytes.indices { bytes[i] = (bytes[i] - 42) & 0xFF }
        for i in bytes.indices { bytes[i] = ((bytes[i] >> 3) | (bytes[i] << 5)) & 0xFF }
        for i in bytes.indices { bytes[i] = perm[bytes[i]] }
        for i in bytes.indices { bytes[i] ^= salt[i % salt.count] }

        let payload = String(bytes.map { Character(UnicodeScalar($0) ?? " ") })
        guard let data = payload.data(using: .isoLatin1),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = obj["agnes"] as? [Any] else { return "" }
        var out = ""
        for entry in entries {
            guard let pair = entry as? [Any], pair.count >= 2 else { continue }
            let reversed = String((pair[0] as? String ?? "").reversed())
            guard let mask = (pair[1] as? NSNumber)?.intValue, let raw = Data(base64Encoded: reversed) else { continue }
            let key = mask ^ 90
            for byte in raw {
                if let scalar = UnicodeScalar(Int(byte) ^ key) {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out
    }
}

class AiException: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct AiTarget {
    let endpoint: String
    let model: String
    let key: String
    let custom: Bool
}

struct AiTestResult {
    let text: String
    let model: String
    let endpoint: String
    let ms: Int64
}

private enum TimeoutOutcome<T> {
    case value(T)
    case timeout
}

/// 5.5 `ai-osFfRusq.js` 的原生移植：
/// resolver → 非流式 Chat Completions → 解析/修 JSON → 归一化 → 长行程分批续排。
enum AiClient {

    private static let batch = 5
    private static let truncateDays = 6
    private static let maxDays = 45

    private static let dayTemplate =
        "{\"day\":1,\"theme\":\"当日主题(≤12字)\",\"items\":[{\"time\":\"09:00\",\"type\":\"spot|food|hotel|move\",\"title\":\"地点或事项\",\"note\":\"一句话说明\"}]}"

    private static let promptSingle = """
        你是「TraceDot」的旅行规划助手。根据用户需求生成可执行的按天行程。
        严格只输出一个 JSON 对象，不要 markdown 代码块、不要任何解释文字。结构：
        {"title":"行程标题(≤18字)","days":[\(dayTemplate)],"weather":[{"day":1,"text":"晴","high":28,"low":20}],"tips":["出行贴士"],"packing":{"证件":["身份证"],"衣物":["换洗衣物"],"电子":["充电器"],"其他":["常用药"]}}
        要求：days 天数与用户天数一致（不设上限，用户说几天就排几天；超过 15 天时每天 2-4 个 items 以控制篇幅）；每天 3-6 个 items 且时间递增；type 只能取 spot/food/hotel/move；weather 给前 4 天；tips 3-5 条；packing 四个分组。
        所有内容用简体中文；不要编造具体票价与营业时间，价格可给区间估计。
        """

    // MARK: - 配置

    /// 去空白 → 无协议补 https:// → 去尾斜杠 → 末尾补 /chat/completions。
    static func normalizeBaseUrl(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        if text.isEmpty { return "" }
        if text.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) == nil {
            text = "https://" + text
        }
        text = text.replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
        if text.range(of: "/chat/completions$", options: [.regularExpression, .caseInsensitive]) != nil {
            return text
        }
        return text + "/chat/completions"
    }

    static func endpointHost(_ endpoint: String) -> String {
        let stripped = endpoint.replacingOccurrences(of: "^https?://", with: "", options: [.regularExpression, .caseInsensitive])
        let host = stripped.split(separator: "/").first.map(String.init) ?? ""
        return host.isEmpty ? "未知地址" : host
    }

    /// 读取当前配置；内置 Key 解码失败且用户没填 Key 时才报「AI Key 缺失」。
    static func resolve(_ settings: AiSettings) throws -> AiTarget {
        if settings.isCustom {
            let endpoint = normalizeBaseUrl(settings.baseUrl)
            var missing: [String] = []
            if endpoint.isEmpty { missing.append("Base URL") }
            if settings.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { missing.append("API Key") }
            if settings.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { missing.append("模型名称") }
            if !missing.isEmpty {
                throw AiException("自定义 AI 配置不完整：请在「AI 设置」中补全 " + missing.joined(separator: "、"))
            }
            return AiTarget(endpoint: endpoint, model: settings.model, key: settings.key, custom: true)
        }
        let trimmedKey = settings.key.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = trimmedKey.isEmpty ? BuiltinAiKey.value : trimmedKey
        return AiTarget(endpoint: AiDefaults.endpoint, model: AiDefaults.model, key: key, custom: false)
    }

    // MARK: - 生成

    static func generate(_ settings: AiSettings, rawNeed: String,
                         onProgress: @escaping (Int, Int) -> Void = { _, _ in }) async throws -> TravelPlan {
        let need = String(rawNeed.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        if need.isEmpty { throw AiException("请先描述你的出行需求") }

        let target = try resolve(settings)
        if target.key.isEmpty { throw AiException("AI Key 缺失：请在「AI 设置」里填写自己的 Key") }

        let total = parseDays(need)
        if total == 0 || total <= truncateDays {
            return try await singleCall(target: target, need: need, total: total)
        }
        return try await multiCall(target: target, need: need, total: total, onProgress: onProgress)
    }

    /// 中文片名转 OMDb 可检索的英文片名；未配置 / 失败返回 nil，由调用方用原名。
    static func titleKeyword(_ name: String) async -> String? {
        guard let target = try? resolve(AiConfigStore.shared.settings), !target.key.isEmpty else {
            return nil
        }
        do {
            let text = try await withTimeout(6, timeoutMessage: "AI 生成超时（6 秒）") {
                try await chat(
                    target: target,
                    messages: [
                        ("system", "你只输出电影片名本身，不要年份、书名号、引号或任何解释。"),
                        ("user", "把下面的电影名转换为 IMDb 使用的英文（或原始拉丁字母）片名：\(name)"),
                    ],
                    maxTokens: 60
                )
            }
            var clean = text
            clean = clean.replacingOccurrences(of: "[\"'“”《》]", with: "", options: .regularExpression)
            clean = clean.replacingOccurrences(of: "[（(][^)）]*[)）]", with: "", options: .regularExpression)
            clean = clean.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (!clean.isEmpty && clean.count <= 40 && clean != name) ? clean : nil
        } catch {
            return nil
        }
    }

    private static func singleCall(target: AiTarget, need: String, total: Int) async throws -> TravelPlan {
        let content = try await chat(
            target: target,
            messages: [("system", promptSingle), ("user", need)],
            maxTokens: maxTokens(truncateDays, first: true)
        )
        guard let parsed = parseAiJson(content) else {
            throw AiException("AI 未返回可解析的行程结构，请重试")
        }
        var plan = normalizePlan(parsed as? [String: Any], need: need)
        if plan.days.isEmpty {
            throw AiException("AI 未生成有效行程，请补充天数与目的地后重试")
        }
        if total > 0 {
            plan.wantDays = total
            plan.truncated = plan.days.count < total
        }
        return plan
    }

    private static func multiCall(target: AiTarget, need: String, total: Int,
                                  onProgress: @escaping (Int, Int) -> Void) async throws -> TravelPlan {
        var collected: [[String: Any]] = []
        var root: [String: Any]?
        var cursor = 1
        var round = 0
        let maxRounds = Int(ceil(Double(total) / Double(batch))) + 4
        var usedNumbers = Set<Int>()

        onProgress(0, total)

        while round < maxRounds && cursor <= total {
            let from = cursor
            let to = min(total, cursor + batch - 1)
            let first = round == 0
            let prompt = batchPrompt(total: total, from: from, to: to, first: first,
                                     summary: first ? "" : summaryOf(collected))
            let content = try await chat(
                target: target,
                messages: [("system", prompt), ("user", need)],
                maxTokens: maxTokens(to - from + 1, first: first)
            )
            let parsed = parseAiJson(content)
            let days: [Any]
            if let arr = parsed as? [Any] {
                days = arr
            } else if let obj = parsed as? [String: Any] {
                days = obj["days"] as? [Any] ?? []
            } else {
                days = []
            }
            if first, let obj = parsed as? [String: Any] { root = obj }

            var added = 0
            for raw in days {
                guard let day = raw as? [String: Any] else { continue }
                let items = day["items"] as? [Any]
                let modelDay = numberOrNull(day["day"]).map { Int($0) } ?? 0
                let dayNumber: Int
                if modelDay >= from && modelDay <= to && !usedNumbers.contains(modelDay) {
                    dayNumber = modelDay
                } else if modelDay <= 0 {
                    dayNumber = (from...to).first { !usedNumbers.contains($0) } ?? 0
                } else {
                    dayNumber = 0
                }
                if let items, dayNumber > 0, hasValidItems(items) {
                    collected.append([
                        "day": dayNumber,
                        "theme": day["theme"] ?? "",
                        "items": items,
                    ])
                    usedNumbers.insert(dayNumber)
                    added += 1
                }
            }

            if added == 0 {
                if collected.isEmpty {
                    throw AiException("AI 未返回可解析的行程结构，请重试")
                }
                break
            }
            cursor = (from...total).first { !usedNumbers.contains($0) } ?? (cursor + added)
            onProgress(collected.count, total)
            round += 1
        }

        if collected.isEmpty {
            throw AiException("AI 未生成有效行程，请补充天数与目的地后重试")
        }

        let combined: [String: Any] = [
            "title": root?["title"] ?? "",
            "days": collected,
            "weather": root?["weather"] as? [Any] ?? [],
            "tips": root?["tips"] as? [Any] ?? [],
            "packing": root?["packing"] as? [String: Any] ?? [:],
        ]
        var plan = normalizePlan(combined, need: need)
        plan.wantDays = total
        plan.truncated = plan.days.count < total
        return plan
    }

    private static func hasValidItems(_ items: [Any]) -> Bool {
        for raw in items.prefix(10) {
            guard let item = raw as? [String: Any] else { continue }
            if !clip(item["title"], 60).isEmpty { return true }
        }
        return false
    }

    private static func summaryOf(_ days: [[String: Any]]) -> String {
        let themes = days.compactMap { day -> String? in
            guard let n = numberOrNull(day["day"]) else { return "D0 " + (day["theme"] as? String ?? "") }
            return "D\(Int(n)) " + (day["theme"] as? String ?? "")
        }.suffix(8).joined(separator: "；")
        return "已排好前 \(days.count) 天，最近几天的主题：" + (themes.isEmpty ? "（无）" : themes) + "。请自然承接，不要重复。"
    }

    private static func batchPrompt(total: Int, from: Int, to: Int, first: Bool, summary: String) -> String {
        if first {
            return """
                你是「TraceDot」的旅行规划助手。根据用户需求生成可执行的按天行程。
                严格只输出一个 JSON 对象，不要 markdown 代码块、不要任何解释文字。结构：
                {"title":"行程标题(≤18字)","days":[\(dayTemplate)],"weather":[{"day":1,"text":"晴","high":28,"low":20}],"tips":["出行贴士"],"packing":{"证件":["身份证"],"衣物":["换洗衣物"],"电子":["充电器"],"其他":["常用药"]}}
                本次只输出第 \(from) 天到第 \(to) 天（整段行程共 \(total) 天，其余天数会后续补齐，不要提前写后面的天）。
                day 从 \(from) 开始逐天递增；每天 3-6 个 items 且时间递增；type 只能取 spot/food/hotel/move；weather 给前 4 天；tips 3-5 条；packing 四个分组。
                所有内容用简体中文；不要编造具体票价与营业时间，价格可给区间估计。
                """
        }
        return """
            你在续写一份中文旅行行程（整段共 \(total) 天），本次补齐第 \(from) 天到第 \(to) 天。
            \(summary)
            严格只输出一个 JSON 对象，不要解释、不要 markdown 代码块。结构：{"days":[\(dayTemplate)]}
            day 从 \(from) 开始逐天递增到 \(to)；每天 3-6 个 items 且时间递增；type 只能取 spot/food/hotel/move；与前几天不重复。
            所有内容用简体中文；不要编造具体票价与营业时间。
            """
    }

    // MARK: - 天数解析

    private static let cnDigits: [Character: Int] = [
        "零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
        "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10,
    ]

    private static func chineseNumber(_ text: String) -> Int? {
        let chars = Array(text)
        if chars.isEmpty || !chars.contains(where: { cnDigits[$0] != nil }) { return nil }
        if text == "十" { return 10 }
        guard let index = chars.firstIndex(of: "十") else {
            return chars.count == 1 ? cnDigits[chars[0]] : nil
        }
        let tens = index == 0 ? 1 : (cnDigits[chars[index - 1]] ?? 0)
        let ones = index == chars.count - 1 ? 0 : (cnDigits[chars[index + 1]] ?? 0)
        return tens * 10 + ones
    }

    /// 5.5 的 L()：天/日/晚优先，其次周，最后整月/半月；结果限 1–45。
    static func parseDays(_ input: String) -> Int {
        if input.isEmpty { return 0 }
        var text = input.replacingOccurrences(
            of: "\\d{1,4}\\s*[-/.年]\\s*\\d{1,2}\\s*[-/.月]\\s*\\d{1,2}\\s*[日号]?",
            with: " ", options: .regularExpression
        )
        text = text.replacingOccurrences(of: "\\d{1,2}\\s*月\\s*\\d{1,2}\\s*[日号]", with: " ", options: .regularExpression)
        var days = 0

        if let m = Rx("(\\d{1,3})\\s*(?:天|日(?!本|照|期|记)|晚)").first(text) {
            days = Int(m.g[1]) ?? 0
        }
        if days == 0, let m = Rx("([一二两三四五六七八九十]{1,3})\\s*(?:天|日(?!本|照|期|记)|晚)").first(text) {
            days = chineseNumber(m.g[1]) ?? 0
        }
        if days == 0, let m = Rx("(\\d{1,2}|[一二两三四五六七八九十]{1,3})\\s*(?:周|个?星期|个礼拜)").first(text) {
            let value: Int?
            if m.g[1].allSatisfy({ $0.isNumber }) {
                value = Int(m.g[1])
            } else {
                value = chineseNumber(m.g[1])
            }
            if let value, value > 0 { days = value * 7 }
        }
        if days == 0, Rx("(一个月|1\\s*个月|整月)").contains(text) { days = 30 }
        if days == 0, Rx("(半个月|半月)").contains(text) { days = 15 }
        if days < 1 { return 0 }
        return min(maxDays, Int(Double(days).rounded()))
    }

    private static func maxTokens(_ days: Int, first: Bool) -> Int {
        let count = max(1, days)
        let base = first ? 1300 : 400
        return min(4000, Int((Double(base) + 420.0 * Double(count)).rounded()))
    }

    // MARK: - HTTP

    private static func withTimeout<T>(_ seconds: Double, timeoutMessage: String,
                                       _ operation: @escaping () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: TimeoutOutcome<T>.self) { group in
            group.addTask {
                .value(try await operation())
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return .timeout
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else {
                throw AiException(timeoutMessage)
            }
            switch first {
            case .value(let v): return v
            case .timeout: throw AiException(timeoutMessage)
            }
        }
    }

    private static func chat(target: AiTarget, messages: [(String, String)], maxTokens: Int) async throws -> String {
        let msgArray: [[String: Any]] = messages.map { ["role": $0.0, "content": $0.1] }
        let body: [String: Any] = [
            "model": target.model,
            "messages": msgArray,
            "temperature": 0.4,
            "max_tokens": maxTokens,
        ]
        let text = try await withTimeout(AiDefaults.generateTimeout,
                                         timeoutMessage: "AI 生成超时（\(Int(AiDefaults.generateTimeout)) 秒）") {
            try await post(target, bodyData: try JSONSerialization.data(withJSONObject: body))
        }
        guard let data = text.data(using: .utf8),
              let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw AiException("接口返回的不是 JSON：请确认 \(endpointHost(target.endpoint)) 支持 OpenAI Chat Completions 格式")
        }
        guard let content = messageContent(payload) else {
            throw AiException("AI 返回内容为空")
        }
        return content
    }

    /// 只接受字符串型 message.content；数组/对象等结构视为无效响应。
    private static func messageContent(_ payload: [String: Any]) -> String? {
        guard let choices = payload["choices"] as? [Any],
              let first = choices.first as? [String: Any],
              let message = first["message"] as? [String: Any] else { return nil }
        if message["content"] is NSNull || message["content"] == nil { return nil }
        guard let content = message["content"] as? String else { return nil }
        return content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : content
    }

    /// 连接测试：25 秒、temperature 0、max_tokens 16。
    static func testConnection(endpoint: String, model: String, key: String) async throws -> AiTestResult {
        let start = Int64(Date().timeIntervalSince1970 * 1000)
        let body: [String: Any] = [
            "model": model,
            "messages": [["role": "user", "content": "请只回复两个字：正常"]],
            "temperature": 0,
            "max_tokens": 16,
        ]
        let text = try await withTimeout(AiDefaults.testTimeout,
                                         timeoutMessage: "连接测试超时（\(Int(AiDefaults.testTimeout)) 秒）") {
            try await post(AiTarget(endpoint: endpoint, model: model, key: key, custom: true),
                           bodyData: try JSONSerialization.data(withJSONObject: body))
        }
        guard let data = text.data(using: .utf8),
              let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw AiException("接口返回的不是 JSON：请确认 \(endpointHost(endpoint)) 支持 OpenAI Chat Completions 格式")
        }
        guard let content = messageContent(payload) else {
            throw AiException("AI 返回内容为空")
        }
        return AiTestResult(
            text: String(content.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)),
            model: model,
            endpoint: endpoint,
            ms: Int64(Date().timeIntervalSince1970 * 1000) - start
        )
    }

    private static func post(_ target: AiTarget, bodyData: Data) async throws -> String {
        guard let url = URL(string: target.endpoint) else {
            throw AiException("无法连接 AI 接口：地址不正确（\(endpointHost(target.endpoint))）")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(target.key)", forHTTPHeaderField: "Authorization")
        request.httpBody = bodyData

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let e as URLError where e.code == .timedOut {
            throw AiException("AI 生成超时（300 秒）")
        } catch {
            throw AiException("无法连接 AI 接口：\(error.localizedDescription)（\(endpointHost(target.endpoint))）")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let payload = String(data: data, encoding: .utf8) ?? ""
        if !(200...299).contains(status) {
            throw httpError(status, payload, target.endpoint)
        }
        return payload
    }

    private static func httpError(_ status: Int, _ payload: String, _ endpoint: String) -> AiException {
        var hint = ""
        switch status {
        case 401, 403: hint = "：API Key 无效或无权限"
        case 404: hint = "：接口路径不存在，请检查 Base URL（一般形如 https://xxx/v1）"
        case 429: hint = "：请求过于频繁或额度不足"
        default: break
        }
        let detail = extractError(payload)
        let label = status > 0 ? String(status) : "未知"
        let message = "AI 接口错误（HTTP \(label)）\(hint)" + (detail.isEmpty ? "" : " · \(detail)")
        return AiException(message)
    }

    private static func extractError(_ payload: String) -> String {
        var message: String
        if let data = payload.data(using: .utf8),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            if let errorObj = obj["error"] as? [String: Any] {
                message = firstNonEmpty(errorObj["message"], errorObj["msg"], errorObj["code"])
            } else if let errorStr = obj["error"] as? String {
                message = errorStr
            } else {
                message = firstNonEmpty(obj["message"], obj["detail"])
            }
        } else {
            message = payload
        }
        message = message.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(message.prefix(160))
    }

    private static func firstNonEmpty(_ values: Any?...) -> String {
        for v in values {
            if let s = v as? String, !s.isEmpty { return s }
        }
        return ""
    }

    // MARK: - 解析 / 归一化

    /// 去掉 ```json 围栏，取首个 { 或 [ 到最后一个闭合符之间的内容。
    private static func extractJson(_ raw: String) -> String? {
        var text = raw
        if let m = Rx("```(?:json)?\\s*([\\s\\S]*?)```", .caseInsensitive).first(text) {
            text = m.g[1]
        }
        let ns = text as NSString
        let objectIndex = ns.range(of: "{").location
        let arrayIndex = ns.range(of: "[").location
        let objectPos = objectIndex == NSNotFound ? -1 : objectIndex
        let arrayPos = arrayIndex == NSNotFound ? -1 : arrayIndex
        let useArray = arrayPos >= 0 && (objectPos < 0 || arrayPos < objectPos)
        let open = useArray ? "[" : "{"
        let close = useArray ? "]" : "}"
        let start = ns.range(of: open).location
        if start == NSNotFound { return nil }
        let end = ns.range(of: close, options: .backwards).location
        if end != NSNotFound && end > start {
            return ns.substring(with: NSRange(location: start, length: end - start + 1))
        }
        return ns.substring(from: start)
    }

    /// 5.5 的 S()：补全被截断的括号。
    private static func repairJson(_ text: String) -> String? {
        let chars = Array(text)
        var stack: [Character] = []
        var inString = false
        var escaped = false
        var lastGood = -1
        var snapshot: [Character]?

        for (index, ch) in chars.enumerated() {
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
            } else {
                switch ch {
                case "\"": inString = true
                case "{", "[": stack.append(ch)
                case "}", "]":
                    if stack.isEmpty {
                        if lastGood < 0 { return nil }
                        var out = String(chars.prefix(lastGood))
                        for c in (snapshot ?? []).reversed() {
                            out.append(c == "{" ? "}" : "]")
                        }
                        return out
                    }
                    stack.removeLast()
                    if !stack.isEmpty {
                        lastGood = index + 1
                        snapshot = stack
                    }
                default: break
                }
            }
        }

        if lastGood < 0 { return nil }
        guard let open = snapshot else { return nil }
        var out = String(chars.prefix(lastGood))
        for c in open.reversed() {
            out.append(c == "{" ? "}" : "]")
        }
        return out
    }

    private static func parseAny(_ text: String) -> Any? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    static func parseAiJson(_ raw: String) -> Any? {
        guard let text = extractJson(raw) else { return nil }
        if let parsed = parseAny(text) { return parsed }
        guard let repaired = repairJson(text) else { return nil }
        return parseAny(repaired)
    }

    /// 5.5 的 W()：trim 后按字符数截断。
    private static func clip(_ value: Any?, _ max: Int) -> String {
        var text = ""
        if let value, !(value is NSNull) {
            text = "\(value)".trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.count > max ? String(text.prefix(max)) : text
    }

    private static func numberOrNull(_ value: Any?) -> Double? {
        guard let value, !(value is NSNull) else { return nil }
        let number: Double?
        if let n = value as? NSNumber {
            number = n.doubleValue
        } else if let s = value as? String {
            number = Double(s.trimmingCharacters(in: .whitespacesAndNewlines))
        } else {
            number = nil
        }
        guard let number, number.isFinite else { return nil }
        return number
    }

    /// 5.5 的 G()：对 AI 结果做白名单裁剪与兜底。
    static func normalizePlan(_ root: [String: Any]?, need: String) -> TravelPlan {
        let daysArray = root?["days"] as? [Any] ?? []
        var days: [PlanDay] = []
        for (i, rawDay) in daysArray.enumerated() {
            guard let day = rawDay as? [String: Any] else { continue }
            let rawItems = day["items"] as? [Any] ?? []
            var items: [PlanItem] = []
            for rawItem in rawItems.prefix(10) {
                guard let item = rawItem as? [String: Any] else { continue }
                let title = clip(item["title"], 60)
                if title.isEmpty { continue }
                let rawType = item["type"] as? String ?? ""
                items.append(PlanItem(
                    time: clip(item["time"], 8),
                    type: planTypes.contains(rawType) ? rawType : "spot",
                    title: title,
                    note: clip(item["note"], 120)
                ))
            }
            let number = numberOrNull(day["day"]).map { Int($0) } ?? 0
            days.append(PlanDay(
                day: number > 0 ? number : i + 1,
                theme: clip(day["theme"], 24),
                items: items
            ))
        }

        let weatherArray = root?["weather"] as? [Any] ?? []
        var weather: [PlanWeather] = []
        for (i, rawCell) in weatherArray.prefix(6).enumerated() {
            guard let cell = rawCell as? [String: Any] else { continue }
            let d = numberOrNull(cell["day"]).map { Int($0) } ?? 0
            let text = clip(cell["text"], 10)
            weather.append(PlanWeather(
                day: d > 0 ? d : i + 1,
                text: text.isEmpty ? "未知" : text,
                high: numberOrNull(cell["high"]),
                low: numberOrNull(cell["low"])
            ))
        }

        let tipsArray = root?["tips"] as? [Any] ?? []
        let tips = tipsArray.map { clip($0, 120) }.filter { !$0.isEmpty }.prefix(8).map { $0 }

        let packingObject = root?["packing"] as? [String: Any]
        var packing: [String: [String]] = [:]
        if let packingObject {
            let preferred = ["证件", "衣物", "电子", "其他"]
            var keys: [String] = preferred.filter { packingObject[$0] != nil }
            let rest = packingObject.keys.filter { !preferred.contains($0) }.sorted()
            keys.append(contentsOf: rest)
            var scanned = 0
            for key in keys where scanned < 6 {
                scanned += 1
                let rawValues = packingObject[key] as? [Any] ?? []
                let values = rawValues.map { clip($0, 24) }.filter { !$0.isEmpty }.prefix(10).map { $0 }
                if !values.isEmpty {
                    packing[clip(key, 8)] = values
                }
            }
        }

        var title = clip(root?["title"], 24)
        if title.isEmpty { title = clip(need, 24) }
        if title.isEmpty { title = "未命名行程" }

        return TravelPlan(
            id: newPlanId(),
            title: title,
            need: clip(need, 200),
            days: days,
            weather: weather,
            tips: tips,
            packing: packing,
            createdAt: nowIso(),
            ai: true
        )
    }
}
