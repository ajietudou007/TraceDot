import CommonCrypto
import CryptoKit
import Foundation

/// 云端账号：与 V5.5.0 客户端（`03_云端服务/client`）以及安卓 `CloudAccount.kt` 完全同一套协议。
/// 密钥层次（零知识）：明文密码与 DEK 都不出本机。
struct CloudUser: Codable, Equatable {
    let id: String
    let email: String
}

struct CloudVault: Codable, Equatable {
    let kekSalt: String
    let kdfIter: Int
    let wrappedDek: String
    let wrappedDekRecovery: String?
}

struct CloudSession: Codable, Equatable {
    let token: String
    let expiresAt: Int64
    let user: CloudUser
    let vault: CloudVault
}

/// 业务失败：`code` 取自服务端，`message` 已是可直接展示的中文。
struct CloudException: LocalizedError {
    let code: String
    let message: String
    let status: Int

    init(_ code: String, _ message: String, status: Int = 0) {
        self.code = code
        self.message = message
        self.status = status
    }

    var errorDescription: String? { message }
}

struct CloudProfile {
    let nickname: String
    let avatar: String
    let level: Int
    let badges: [String]
}

struct CloudBackupMeta: Codable, Equatable, Identifiable {
    let version: Int
    let size: Int64
    let recordCount: Int
    let createdAt: Int64
    let sha256: String

    var id: Int { version }
}

struct CloudMessage: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let body: String
    let linkUrl: String?
    let createdAt: Int64
    let expiresAt: Int64?
    let readAt: Int64?
}

/// 账号等级 / 特殊称号（云端为准，本机 UserDefaults 缓存）。
enum CloudMeta {
    private static let levelKey = "jdd-profile-level.v1"
    private static let badgesKey = "jdd-profile-badges.v1"

    static var level: Int {
        let v = UserDefaults.standard.object(forKey: levelKey) as? Int ?? 1
        return min(9, max(1, v))
    }

    static var badges: [String] {
        UserDefaults.standard.stringArray(forKey: badgesKey) ?? []
    }

    static func set(_ level: Int, _ badges: [String]) {
        UserDefaults.standard.set(min(9, max(1, level)), forKey: levelKey)
        UserDefaults.standard.set(badges, forKey: badgesKey)
    }

    /// 云端按备份票根数算 LV；本机离线时用本地票根数兜底，取两者较大值。
    static func levelForRecords(_ count: Int) -> Int {
        min(9, max(1, 1 + count / 12))
    }
}

// MARK: - 加密原语

enum CloudCrypto {

    static let kdfIterations = 210_000
    private static let authSaltPrefix = "jdd:auth:v1:"
    private static let recoverySaltPrefix = "jdd:recovery:v1:"
    private static let recoveryWrapV2SaltPrefix = "jdd:recovery-kek:v2:"
    private static let recoveryWrapAndroidSaltPrefix = "jdd:recovery-wrap:v2:"
    private static let recoveryWrapV2Tag = "v2."
    private static let recoveryAlphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    static func normalizeEmail(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func normalizeRecoveryCode(_ raw: String) -> String {
        String(raw.uppercased().filter { ("A"..."Z").contains($0) || ("2"..."9").contains($0) })
    }

    static func validEmail(_ value: String) -> Bool {
        let pattern = "^[^@\\s]+@[^@\\s]+\\.[^@\\s]{2,}$"
        return value.range(of: pattern, options: .regularExpression) != nil
    }

    /// 与服务端 validatePassword 对齐：8–128 位，字母 + 数字。
    static func passwordProblem(_ password: String) -> String? {
        if password.count < 8 { return "密码至少 8 位" }
        if password.count > 128 { return "密码不能超过 128 位" }
        let hasLetter = password.unicodeScalars.contains { CharacterSet.letters.contains($0) }
        let hasDigit = password.unicodeScalars.contains { CharacterSet.decimalDigits.contains($0) }
        if !hasLetter || !hasDigit { return "密码需同时包含字母和数字" }
        return nil
    }

    static func newRecoveryCode() -> String {
        (0..<4).map { _ in
            String((0..<5).map { _ in recoveryAlphabet[Int.random(in: 0..<recoveryAlphabet.count)] })
        }.joined(separator: "-")
    }

    private static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }

    private static func b64(_ data: Data) -> String { data.base64EncodedString() }

    private static func unb64(_ value: String) -> Data? { Data(base64Encoded: value) }

    private static func pbkdf2(password: String, salt: Data, iterations: Int) -> Data {
        let pass = Array(password.utf8)
        let saltBytes = Array(salt)
        var derived = [UInt8](repeating: 0, count: 32)
        let status: Int32 = pass.withUnsafeBytes { pk in
            saltBytes.withUnsafeBytes { sk in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    pk.baseAddress?.assumingMemoryBound(to: Int8.self), pass.count,
                    sk.baseAddress?.assumingMemoryBound(to: UInt8.self), saltBytes.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    &derived, 32
                )
            }
        }
        _ = status
        return Data(derived)
    }

    static func deriveAuthKey(email: String, password: String) -> String {
        b64(pbkdf2(password: password, salt: Data((authSaltPrefix + normalizeEmail(email)).utf8), iterations: kdfIterations))
    }

    static func deriveRecoveryAuthKey(email: String, recoveryCode: String) -> String {
        b64(pbkdf2(password: normalizeRecoveryCode(recoveryCode),
                   salt: Data((recoverySaltPrefix + normalizeEmail(email)).utf8), iterations: kdfIterations))
    }

    private static func deriveRecoveryWrapKey(email: String, recoveryCode: String, iterations: Int) -> Data {
        pbkdf2(password: normalizeRecoveryCode(recoveryCode),
               salt: Data((recoveryWrapV2SaltPrefix + normalizeEmail(email)).utf8), iterations: iterations)
    }

    private static func deriveRecoveryWrapAndroidKey(email: String, recoveryCode: String, iterations: Int) -> Data {
        pbkdf2(password: normalizeRecoveryCode(recoveryCode),
               salt: Data((recoveryWrapAndroidSaltPrefix + normalizeEmail(email)).utf8), iterations: iterations)
    }

    private static func deriveLegacyRecoveryWrapKey(email: String, recoveryCode: String, iterations: Int) -> Data {
        pbkdf2(password: normalizeRecoveryCode(recoveryCode),
               salt: Data((recoverySaltPrefix + normalizeEmail(email)).utf8), iterations: iterations)
    }

    private static func kek(password: String, kekSalt: String, iterations: Int) -> Data {
        guard let saltData = unb64(kekSalt) else { return Data() }
        return pbkdf2(password: password, salt: saltData, iterations: iterations)
    }

    private static func wrapKey(key: Data, rawDek: Data) throws -> String {
        let iv = randomBytes(12)
        let sealed = try AES.GCM.seal(rawDek, using: SymmetricKey(data: key), nonce: AES.GCM.Nonce(data: iv))
        return b64(iv) + "." + b64(sealed.ciphertext + sealed.tag)
    }

    private static func unwrapKey(key: Data, wrapped: String) throws -> Data {
        let parts = wrapped.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, let iv = unb64(parts[0]), let ct = unb64(parts[1]), ct.count >= 16 else {
            throw CloudException("VAULT", "密钥包裹格式不正确")
        }
        do {
            let nonce = try AES.GCM.Nonce(data: iv)
            let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ct.prefix(ct.count - 16), tag: ct.suffix(16))
            return try AES.GCM.open(box, using: SymmetricKey(data: key))
        } catch {
            throw CloudException("VAULT", "密钥解开失败，密码或恢复码不正确")
        }
    }

    struct NewVault {
        let authKey: String
        let recoveryAuthKey: String
        let recoveryCode: String
        let kekSalt: String
        let kdfIter: Int
        let wrappedDek: String
        let wrappedDekRecovery: String
        let dek: Data
    }

    static func createVault(email: String, password: String) throws -> NewVault {
        if let problem = passwordProblem(password) {
            throw CloudException("BAD_PASSWORD", problem)
        }
        return try rewrapDek(email: normalizeEmail(email), dek: randomBytes(32), nextPassword: password)
    }

    static func rewrapDek(email: String, dek: Data, nextPassword: String) throws -> NewVault {
        if let problem = passwordProblem(nextPassword) {
            throw CloudException("BAD_PASSWORD", problem)
        }
        let mail = normalizeEmail(email)
        let kekSaltData = randomBytes(16)
        let kekSalt = b64(kekSaltData)
        let kekKey = kek(password: nextPassword, kekSalt: kekSalt, iterations: kdfIterations)
        let wrappedDek = try wrapKey(key: kekKey, rawDek: dek)
        let recoveryCode = newRecoveryCode()
        let wrapKeyRecovery = deriveRecoveryWrapKey(email: mail, recoveryCode: recoveryCode, iterations: kdfIterations)
        let wrappedRecovery = try wrapKey(key: wrapKeyRecovery, rawDek: dek)
        return NewVault(
            authKey: deriveAuthKey(email: mail, password: nextPassword),
            recoveryAuthKey: deriveRecoveryAuthKey(email: mail, recoveryCode: recoveryCode),
            recoveryCode: recoveryCode,
            kekSalt: kekSalt,
            kdfIter: kdfIterations,
            wrappedDek: wrappedDek,
            wrappedDekRecovery: wrappedRecovery,
            dek: dek
        )
    }

    static func unlockWithPassword(password: String, vault: CloudVault) throws -> Data {
        let key = kek(password: password, kekSalt: vault.kekSalt, iterations: vault.kdfIter)
        return try unwrapKey(key: key, wrapped: vault.wrappedDek)
    }

    static func unlockWithRecovery(email: String, recoveryCode: String, vault: CloudVault) throws -> Data {
        guard let wrapped = vault.wrappedDekRecovery, !wrapped.isEmpty else {
            throw CloudException("NO_RECOVERY", "该账号没有设置恢复码")
        }
        let tagged = wrapped.hasPrefix(recoveryWrapV2Tag)
        let body = tagged ? String(wrapped.dropFirst(recoveryWrapV2Tag.count)) : wrapped

        // 1) 与网页端 / 管理后台一致的 v2 派生域
        if let dek = try? unwrapKey(key: deriveRecoveryWrapKey(email: email, recoveryCode: recoveryCode, iterations: vault.kdfIter), wrapped: body) {
            return dek
        }
        // 2) 6.1.3 内测短暂用过的 v2 派生域
        if tagged,
           let dek = try? unwrapKey(key: deriveRecoveryWrapAndroidKey(email: email, recoveryCode: recoveryCode, iterations: vault.kdfIter), wrapped: body) {
            return dek
        }
        // 3) v1：恢复密钥与身份证明同源，兼容早期账号
        return try unwrapKey(key: deriveLegacyRecoveryWrapKey(email: email, recoveryCode: recoveryCode, iterations: vault.kdfIter), wrapped: body)
    }
}

// MARK: - 会话编解码

enum CloudSessionCodec {

    static func encode(_ session: CloudSession) -> String? {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(session) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decode(_ raw: String) -> CloudSession? {
        guard let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(CloudSession.self, from: data)
    }
}

// MARK: - API

enum CloudApi {

    static let baseURL = "https://api.jidiandian.top"
    /// 解锁后的数据密钥只留内存；退出即丢。
    static var dek: Data?

    struct RegisterResult {
        let session: CloudSession
        let recoveryCode: String
    }

    private static func wrapNetwork<T>(_ block: () async throws -> T) async throws -> T {
        do {
            return try await block()
        } catch let e as CloudException {
            throw e
        } catch is URLError {
            throw CloudException("NETWORK", "无法连接云端服务，请检查网络")
        } catch let e as CloudWrapError {
            throw e.inner
        } catch {
            throw CloudException("NETWORK", "无法连接云端服务，请检查网络")
        }
    }

    struct CloudWrapError: Error { let inner: CloudException }

    private static func requestJSON(_ path: String, method: String, body: [String: Any]? = nil, token: String? = nil) async throws -> [String: Any] {
        guard let url = URL(string: baseURL + path) else {
            throw CloudException("NETWORK", "无法连接云端服务，请检查网络")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 40
        request.setValue("application/json", forHTTPHeaderField: "accept")
        if let body {
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "content-type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw CloudException("NETWORK", "无法连接云端服务，请检查网络")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if !(200...299).contains(status) {
            let code = (json?["code"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "HTTP_\(status)"
            let message = (json?["message"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "请求失败（\(status)）"
            throw CloudException(code, message, status: status)
        }
        guard let json else {
            throw CloudException("BAD_RESPONSE", "云端返回内容无法解析，请稍后重试", status: status)
        }
        return json
    }

    private static func requestRaw(_ path: String, method: String, token: String? = nil,
                                   body: Data? = nil, contentType: String? = nil,
                                   extraHeaders: [String: String] = [:]) async throws -> (bytes: Data, headers: [String: String]) {
        guard let url = URL(string: baseURL + path) else {
            throw CloudException("NETWORK", "无法连接云端服务，请检查网络")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("application/octet-stream, application/json", forHTTPHeaderField: "accept")
        if let body {
            request.httpBody = body
            request.setValue(contentType ?? "application/octet-stream", forHTTPHeaderField: "content-type")
        }
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
        }
        for (k, v) in extraHeaders { request.setValue(v, forHTTPHeaderField: k) }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw CloudException("NETWORK", "无法连接云端服务，请检查网络")
        }
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        if !(200...299).contains(status) {
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let code = (json?["code"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "HTTP_\(status)"
            let message = (json?["message"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "请求失败（\(status)）"
            throw CloudException(code, message, status: status)
        }
        var headers: [String: String] = [:]
        if let all = http?.allHeaderFields {
            for (k, v) in all {
                headers["\(k)".lowercased()] = "\(v)"
            }
        }
        return (data, headers)
    }

    private static func vaultOf(_ json: [String: Any]) -> CloudVault? {
        guard let kekSalt = json["kekSalt"] as? String,
              let wrappedDek = json["wrappedDek"] as? String else { return nil }
        let iter = (json["kdfIter"] as? NSNumber)?.intValue ?? CloudCrypto.kdfIterations
        let recovery = (json["wrappedDekRecovery"] as? String).flatMap { $0.isEmpty || $0 == "null" ? nil : $0 }
        return CloudVault(kekSalt: kekSalt, kdfIter: iter, wrappedDek: wrappedDek, wrappedDekRecovery: recovery)
    }

    private static func sessionOf(_ data: [String: Any]) throws -> CloudSession {
        guard let token = data["token"] as? String, !token.isEmpty,
              let user = data["user"] as? [String: Any],
              let vaultJson = data["vault"] as? [String: Any],
              let vault = vaultOf(vaultJson) else {
            throw CloudException("BAD_RESPONSE", "云端返回内容无法解析，请稍后重试")
        }
        return CloudSession(
            token: token,
            expiresAt: (data["expiresAt"] as? NSNumber)?.int64Value ?? 0,
            user: CloudUser(id: user["id"] as? String ?? "", email: user["email"] as? String ?? ""),
            vault: vault
        )
    }

    static func login(email: String, password: String) async throws -> CloudSession {
        return try await wrapNetwork {
            let mail = CloudCrypto.normalizeEmail(email)
            let authKey = CloudCrypto.deriveAuthKey(email: mail, password: password)
            let data = try await requestJSON("/api/auth/login", method: "POST",
                                             body: ["email": mail, "authKey": authKey])
            let session = try sessionOf(data)
            dek = try CloudCrypto.unlockWithPassword(password: password, vault: session.vault)
            return session
        }
    }

    static func register(email: String, password: String) async throws -> RegisterResult {
        return try await wrapNetwork {
            let mail = CloudCrypto.normalizeEmail(email)
            let vault = try CloudCrypto.createVault(email: mail, password: password)
            let body: [String: Any] = [
                "email": mail, "authKey": vault.authKey, "recoveryAuthKey": vault.recoveryAuthKey,
                "kekSalt": vault.kekSalt, "kdfIter": vault.kdfIter,
                "wrappedDek": vault.wrappedDek, "wrappedDekRecovery": vault.wrappedDekRecovery,
            ]
            let data = try await requestJSON("/api/auth/register", method: "POST", body: body)
            dek = vault.dek
            return RegisterResult(session: try sessionOf(data), recoveryCode: vault.recoveryCode)
        }
    }

    static func recover(email: String, recoveryCode: String, nextPassword: String) async throws -> RegisterResult {
        return try await wrapNetwork {
            let mail = CloudCrypto.normalizeEmail(email)
            let recoveryAuthKey = CloudCrypto.deriveRecoveryAuthKey(email: mail, recoveryCode: recoveryCode)
            let prepared = try await requestJSON("/api/auth/recover/prepare", method: "POST",
                                                 body: ["email": mail, "recoveryAuthKey": recoveryAuthKey])
            guard let vaultJson = prepared["vault"] as? [String: Any], let oldVault = vaultOf(vaultJson) else {
                throw CloudException("BAD_RESPONSE", "云端返回内容无法解析，请稍后重试")
            }
            let rawDek = try CloudCrypto.unlockWithRecovery(email: mail, recoveryCode: recoveryCode, vault: oldVault)
            let next = try CloudCrypto.rewrapDek(email: mail, dek: rawDek, nextPassword: nextPassword)
            let body: [String: Any] = [
                "email": mail, "recoveryAuthKey": recoveryAuthKey,
                "nextAuthKey": next.authKey, "nextRecoveryAuthKey": next.recoveryAuthKey,
                "kekSalt": next.kekSalt, "kdfIter": next.kdfIter,
                "wrappedDek": next.wrappedDek, "wrappedDekRecovery": next.wrappedDekRecovery,
            ]
            let data = try await requestJSON("/api/auth/recover", method: "POST", body: body)
            dek = next.dek
            return RegisterResult(session: try sessionOf(data), recoveryCode: next.recoveryCode)
        }
    }

    static func logout(token: String) async {
        _ = try? await wrapNetwork {
            try await requestJSON("/api/auth/logout", method: "POST", token: token)
        }
        dek = nil
    }

    static func saveProfile(token: String, name: String, avatar: String) async throws {
        _ = try await wrapNetwork {
            try await requestJSON("/api/profile", method: "POST",
                                  body: ["nickname": name, "avatar": avatar], token: token)
        }
    }

    static func getProfile(token: String) async throws -> CloudProfile {
        return try await wrapNetwork {
            let data = try await requestJSON("/api/profile", method: "GET", token: token)
            let profile = data["profile"] as? [String: Any] ?? [:]
            let badges = (profile["badges"] as? [Any] ?? []).compactMap { $0 as? String }.filter { !$0.isEmpty }
            let level = min(9, max(1, (profile["level"] as? NSNumber)?.intValue ?? 1))
            return CloudProfile(
                nickname: profile["nickname"] as? String ?? "",
                avatar: profile["avatar"] as? String ?? "",
                level: level,
                badges: badges
            )
        }
    }

    /// 内测申请状态（GET /api/beta/status），字段与安卓 `CloudAccount.kt` 一致。
    struct BetaStatus {
        let hasBeta: Bool
        let betaVersionName: String?
        let canApply: Bool
        let blockedReason: String?
        let channel: String
        let granted: Bool
        let appStatus: String?
        let appVersionName: String?
        let reviewNote: String?
    }

    static func betaStatus(token: String) async throws -> BetaStatus {
        return try await wrapNetwork {
            let data = try await requestJSON("/api/beta/status", method: "GET", token: token)
            let app = data["application"] as? [String: Any]
            let beta = data["beta"] as? [String: Any]
            func clean(_ value: Any?) -> String? {
                guard let s = value as? String, !s.isEmpty, s != "null" else { return nil }
                return s
            }
            return BetaStatus(
                hasBeta: (data["hasBeta"] as? Bool) ?? false,
                betaVersionName: clean(beta?["versionName"]),
                canApply: (data["canApply"] as? Bool) ?? false,
                blockedReason: clean(data["applyBlockedReason"]),
                channel: (data["channel"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "stable",
                granted: data["grant"] is [String: Any] || data["grant"] != nil && !(data["grant"] is NSNull),
                appStatus: clean(app?["status"]),
                appVersionName: clean(app?["versionName"]),
                reviewNote: clean(app?["reviewNote"])
            )
        }
    }

    static func betaApply(
        token: String,
        purpose: String,
        platform: String,
        douyinFollowed: Bool,
        consentMail: Bool,
        notifyEmail: String
    ) async throws {
        _ = try await wrapNetwork {
            try await requestJSON(
                "/api/beta/apply",
                method: "POST",
                body: [
                    "purpose": purpose,
                    "platform": platform,
                    "douyinFollowed": douyinFollowed,
                    "consentMail": consentMail,
                    "notifyEmail": notifyEmail
                ],
                token: token
            )
        }
    }

    private static func messageOf(_ o: [String: Any]) -> CloudMessage {
        let link = (o["linkUrl"] as? String).flatMap { $0.isEmpty || $0 == "null" ? nil : $0 }
        let expires = (o["expiresAt"] as? NSNumber)?.int64Value
        let read = (o["readAt"] as? NSNumber)?.int64Value
        return CloudMessage(
            id: o["id"] as? String ?? "",
            title: o["title"] as? String ?? "",
            body: o["body"] as? String ?? "",
            linkUrl: link,
            createdAt: (o["createdAt"] as? NSNumber)?.int64Value ?? 0,
            expiresAt: (expires ?? 0) > 0 ? expires : nil,
            readAt: (read ?? 0) > 0 ? read : nil
        )
    }

    static func messages(token: String) async throws -> (list: [CloudMessage], unread: Int) {
        return try await wrapNetwork {
            let data = try await requestJSON("/api/messages", method: "GET", token: token)
            let arr = data["messages"] as? [[String: Any]] ?? []
            let list = arr.map { messageOf($0) }
            let unread = (data["unread"] as? NSNumber)?.intValue ?? list.filter { $0.readAt == nil }.count
            return (list, unread)
        }
    }

    /// 标记已读，返回服务端最新未读数；-1 表示未返回。
    static func markMessageRead(token: String, id: String) async throws -> Int {
        return try await wrapNetwork {
            let data = try await requestJSON("/api/messages/\(id)/read", method: "POST", body: [:], token: token)
            if let n = data["unread"] as? NSNumber { return n.intValue }
            return -1
        }
    }

    static func unlockDek(password: String, vault: CloudVault) throws {
        dek = try CloudCrypto.unlockWithPassword(password: password, vault: vault)
    }

    private static func metaOf(_ json: [String: Any]?) -> CloudBackupMeta? {
        guard let json else { return nil }
        return CloudBackupMeta(
            version: (json["version"] as? NSNumber)?.intValue ?? 0,
            size: (json["size"] as? NSNumber)?.int64Value ?? 0,
            recordCount: (json["recordCount"] as? NSNumber)?.intValue ?? 0,
            createdAt: (json["createdAt"] as? NSNumber)?.int64Value ?? 0,
            sha256: json["sha256"] as? String ?? ""
        )
    }

    static func uploadBackup(token: String, bytes: Data, recordCount: Int) async throws -> CloudBackupMeta {
        return try await wrapNetwork {
            let raw = try await requestRaw("/api/backup", method: "POST", token: token, body: bytes,
                                           contentType: "application/octet-stream",
                                           extraHeaders: ["x-jdd-records": "\(recordCount)"])
            guard let json = (try? JSONSerialization.jsonObject(with: raw.bytes)) as? [String: Any] else {
                throw CloudException("BAD_RESPONSE", "云端返回内容无法解析，请稍后重试")
            }
            guard let meta = metaOf(json["backup"] as? [String: Any]) else {
                throw CloudException("BAD_RESPONSE", "云端没有返回备份版本信息")
            }
            return meta
        }
    }

    static func downloadBackup(token: String, version: Int? = nil) async throws -> (bytes: Data, meta: CloudBackupMeta) {
        return try await wrapNetwork {
            let path = version != nil ? "/api/backup/version/\(version!)" : "/api/backup/latest"
            let raw = try await requestRaw(path, method: "GET", token: token)
            let meta = CloudBackupMeta(
                version: Int(raw.headers["x-jdd-version"] ?? "") ?? (version ?? 0),
                size: Int64(raw.bytes.count),
                recordCount: Int(raw.headers["x-jdd-records"] ?? "") ?? 0,
                createdAt: Int64(raw.headers["x-jdd-created-at"] ?? "") ?? 0,
                sha256: raw.headers["x-jdd-sha256"] ?? ""
            )
            return (raw.bytes, meta)
        }
    }

    static func backupMeta(token: String) async throws -> CloudBackupMeta? {
        return try await wrapNetwork {
            let data = try await requestJSON("/api/backup/meta", method: "GET", token: token)
            return metaOf(data["backup"] as? [String: Any])
        }
    }

    static func backupVersions(token: String) async throws -> [CloudBackupMeta] {
        return try await wrapNetwork {
            let data = try await requestJSON("/api/backup/versions", method: "GET", token: token)
            let arr = data["versions"] as? [[String: Any]] ?? []
            return arr.compactMap { metaOf($0) }
        }
    }

    static func deleteBackup(token: String) async throws {
        _ = try await wrapNetwork {
            try await requestJSON("/api/backup", method: "DELETE", token: token)
        }
    }
}

// MARK: - 备份加解密与仓库

enum BackupCrypto {
    private static let format: UInt8 = 1

    static func seal(dek: Data, plain: Data) throws -> Data {
        guard let packed = Gzip.compress(plain) else {
            throw CloudException("BACKUP_FORMAT", "备份压缩失败")
        }
        let iv = randomIV()
        let sealed = try AES.GCM.seal(packed, using: SymmetricKey(data: dek), nonce: AES.GCM.Nonce(data: iv))
        var out = Data()
        out.append(format)
        out.append(1)
        out.append(iv)
        out.append(sealed.ciphertext)
        out.append(sealed.tag)
        return out
    }

    static func open(dek: Data, payload: Data) throws -> String {
        guard payload.count >= 15, payload[payload.startIndex] == format else {
            throw CloudException("BACKUP_FORMAT", "备份包格式不支持，请升级客户端")
        }
        let gzipped = payload[payload.startIndex + 1] == 1
        let iv = payload.subdata(in: (payload.startIndex + 2)..<(payload.startIndex + 14))
        let ct = payload.subdata(in: (payload.startIndex + 14)..<payload.endIndex)
        guard ct.count >= 16 else {
            throw CloudException("BACKUP_KEY", "备份解密失败：密钥不匹配或文件已损坏")
        }
        let plain: Data
        do {
            let nonce = try AES.GCM.Nonce(data: iv)
            let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ct.prefix(ct.count - 16), tag: ct.suffix(16))
            plain = try AES.GCM.open(box, using: SymmetricKey(data: dek))
        } catch {
            throw CloudException("BACKUP_KEY", "备份解密失败：密钥不匹配或文件已损坏")
        }
        if gzipped {
            guard let raw = Gzip.decompress(plain), let text = String(data: raw, encoding: .utf8) else {
                throw CloudException("BACKUP_FORMAT", "备份内容无法解析")
            }
            return text
        }
        guard let text = String(data: plain, encoding: .utf8) else {
            throw CloudException("BACKUP_FORMAT", "备份内容无法解析")
        }
        return text
    }

    private static func randomIV() -> Data {
        var bytes = [UInt8](repeating: 0, count: 12)
        _ = SecRandomCopyBytes(kSecRandomDefault, 12, &bytes)
        return Data(bytes)
    }
}

struct CloudDeleteSamplesResult {
    let localRemoved: Int
    let cloudRemoved: Int
    let cloudUpdated: Bool
    let cloudHadBackup: Bool
}

struct CloudRestoreResult {
    let added: Int
    let updated: Int
    let removed: Int
    let meta: CloudBackupMeta
    let profileName: String
    let profileAvatar: String
    let skipped: Int
}

@MainActor
enum CloudBackupRepo {

    private static let prefsKey = "jdd-cloud-sync"
    private static let tombstoneTTL: Int64 = 90 * 24 * 60 * 60 * 1000
    private static let maxTombstones = 5000
    private static let profileMaxChars = 200 * 1024

    private struct SyncState {
        var ids: [String] = []
        var tombstones: [String: Int64] = [:]
        var lastVersion: Int = 0
        var lastPushAt: Int64 = 0
    }

    private static func loadState(_ userId: String) -> SyncState {
        guard let raw = UserDefaults.standard.string(forKey: "\(prefsKey).state.\(userId)"),
              let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return SyncState()
        }
        let ids = (obj["ids"] as? [Any] ?? []).compactMap { $0 as? String }.filter { !$0.isEmpty }
        var tombs: [String: Int64] = [:]
        if let t = obj["tombstones"] as? [String: Any] {
            for (k, v) in t { tombs[k] = (v as? NSNumber)?.int64Value ?? 0 }
        }
        return SyncState(
            ids: ids,
            tombstones: tombs,
            lastVersion: (obj["lastVersion"] as? NSNumber)?.intValue ?? 0,
            lastPushAt: (obj["lastPushAt"] as? NSNumber)?.int64Value ?? 0
        )
    }

    private static func saveState(_ userId: String, _ state: SyncState) {
        let obj: [String: Any] = [
            "ids": state.ids,
            "tombstones": state.tombstones,
            "lastVersion": state.lastVersion,
            "lastPushAt": state.lastPushAt,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: obj),
           let text = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(text, forKey: "\(prefsKey).state.\(userId)")
        }
    }

    private static func recordDict(_ record: TicketRecord) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(record),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    private static func recordTime(_ obj: [String: Any]) -> Int64 {
        let updated = (obj["updatedAt"] as? NSNumber)?.int64Value
        let t = updated ?? ((obj["createdAt"] as? NSNumber)?.int64Value ?? 0)
        return t > 0 ? t : 0
    }

    static func push(records: [TicketRecord], token: String, userId: String, dek: Data,
                     profileName: String, profileAvatar: String) async throws -> (meta: CloudBackupMeta, recordCount: Int) {
        let state = loadState(userId)
        let list = records.filter { !$0.id.isEmpty }
        let currentIds = Set(list.map { $0.id })
        let now = Int64(Date().timeIntervalSince1970 * 1000)

        var tombstones: [String: Int64] = [:]
        for (id, at) in state.tombstones {
            if at <= 0 { continue }
            if now - at > tombstoneTTL { continue }
            if currentIds.contains(id) { continue }
            tombstones[id] = at
        }
        for id in state.ids where !currentIds.contains(id) {
            tombstones[id] = now
        }
        if tombstones.count > maxTombstones {
            let sorted = tombstones.sorted { $0.value < $1.value }
            let drop = tombstones.count - maxTombstones
            for pair in sorted.prefix(drop) { tombstones.removeValue(forKey: pair.key) }
        }

        var profile: [String: Any] = [:]
        if !profileName.trimmingCharacters(in: .whitespaces).isEmpty {
            profile["name"] = String(profileName.prefix(32))
        }
        if profileAvatar.hasPrefix("data:image/") {
            profile["avatar"] = String(profileAvatar.prefix(profileMaxChars))
        }
        let payload: [String: Any] = [
            "v": 1,
            "at": now,
            "device": "ios",
            "records": list.map { recordDict($0) },
            "tombstones": tombstones,
            "profile": profile,
        ]
        guard let plainData = try? JSONSerialization.data(withJSONObject: payload) else {
            throw CloudException("BACKUP_FORMAT", "备份内容无法解析")
        }
        let bytes = try BackupCrypto.seal(dek: dek, plain: plainData)
        let meta = try await CloudApi.uploadBackup(token: token, bytes: bytes, recordCount: list.count)
        saveState(userId, SyncState(ids: Array(currentIds), tombstones: tombstones,
                                    lastVersion: meta.version, lastPushAt: now))
        return (meta, list.count)
    }

    static func restore(tickets: TicketStore, token: String, userId: String, dek: Data,
                        version: Int?) async throws -> CloudRestoreResult {
        let (raw, meta) = try await CloudApi.downloadBackup(token: token, version: version)
        let text = try BackupCrypto.open(dek: dek, payload: raw)
        guard let payload = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
            throw CloudException("BACKUP_FORMAT", "备份内容无法解析")
        }
        let pv = (payload["v"] as? NSNumber)?.intValue ?? 1
        guard pv == 1 else {
            throw CloudException("BACKUP_FORMAT", "备份格式版本不支持，请升级客户端")
        }

        var map: [String: [String: Any]] = [:]
        var order: [String] = []
        for r in tickets.all() {
            map[r.id] = recordDict(r)
            order.append(r.id)
        }

        var tombs: [String: Int64] = loadState(userId).tombstones
        if let remoteT = payload["tombstones"] as? [String: Any] {
            for (id, v) in remoteT {
                let at = (v as? NSNumber)?.int64Value ?? 0
                tombs[id] = max(tombs[id] ?? 0, at)
            }
        }

        var remoteRecords: [Any] = payload["records"] as? [Any] ?? []
        if remoteRecords.isEmpty, let s = payload["records"] as? String, !s.isEmpty {
            if let arr = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [Any] {
                remoteRecords = arr
            } else if let obj = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any],
                      let arr = obj["records"] as? [Any] {
                remoteRecords = arr
            }
        }

        var changes: [String: Bool] = [:] // true = 新增，false = 更新
        var skipped = 0
        for item in remoteRecords {
            var obj = item as? [String: Any]
            if obj == nil, let s = item as? String, !s.isEmpty {
                obj = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any]
            }
            guard let obj, let id = (obj["id"] as? String).flatMap({ $0.isEmpty ? nil : $0 }) else {
                skipped += 1
                continue
            }
            let tomb = tombs[id] ?? 0
            if tomb > 0 && tomb >= recordTime(obj) { continue }
            if let cur = map[id] {
                if recordTime(obj) > recordTime(cur) {
                    map[id] = obj
                    changes[id] = false
                }
            } else {
                map[id] = obj
                if !order.contains(id) { order.append(id) }
                changes[id] = true
            }
        }

        var removedIds: [String] = []
        for (id, at) in tombs {
            guard let cur = map[id] else { continue }
            if at >= recordTime(cur) {
                map.removeValue(forKey: id)
                removedIds.append(id)
            }
        }
        for id in removedIds { changes.removeValue(forKey: id) }

        let decoder = JSONDecoder()
        var toWrite: [TicketRecord] = []
        var writtenIds: [String] = []
        for id in order {
            guard let obj = map[id] else { continue }
            guard let data = try? JSONSerialization.data(withJSONObject: obj),
                  let rec = try? decoder.decode(TicketRecord.self, from: data) else {
                skipped += 1
                continue
            }
            toWrite.append(rec)
            writtenIds.append(id)
        }
        if !toWrite.isEmpty {
            tickets.save(toWrite)
        }
        for id in removedIds { tickets.delete(id) }

        let writtenSet = Set(writtenIds)
        let added = writtenSet.filter { changes[$0] == true }.count
        let updated = writtenSet.filter { changes[$0] == false }.count

        var st = loadState(userId)
        st.tombstones = tombs
        saveState(userId, st)

        let profile = payload["profile"] as? [String: Any]
        let previewName = profile?["name"] as? String ?? ""
        let previewAvatar = (profile?["avatar"] as? String)
            .flatMap { $0.hasPrefix("data:image/") ? $0 : nil } ?? ""
        return CloudRestoreResult(
            added: added, updated: updated, removed: removedIds.count,
            meta: meta, profileName: previewName, profileAvatar: previewAvatar, skipped: skipped
        )
    }

    private static func isSampleJson(_ obj: [String: Any]) -> Bool {
        let flag = (obj["sample"] as? Bool) ?? ((obj["sample"] as? NSNumber)?.boolValue ?? false)
        let id = (obj["id"] as? String) ?? ""
        return flag || id.hasPrefix("smp-")
    }

    private static func pruneTombstones(_ tombs: inout [String: Int64], now: Int64) {
        for (id, at) in tombs where at <= 0 || now - at > tombstoneTTL {
            tombs.removeValue(forKey: id)
        }
        if tombs.count > maxTombstones {
            let sorted = tombs.sorted { $0.value < $1.value }
            let drop = tombs.count - maxTombstones
            for pair in sorted.prefix(drop) { tombs.removeValue(forKey: pair.key) }
        }
    }

    /// 删除本机示例票根，并同步从云端最新备份中移除示例、写入删除标记后上传新版本。
    /// 云端任一步失败都会抛错，本机示例不删除，便于重试（与安卓 6.3.1 同口径）。
    static func deleteSamples(tickets: TicketStore, token: String?, userId: String?, dek: Data?) async throws -> CloudDeleteSamplesResult {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let localSamples = tickets.all().filter { TicketRecord.isSample($0) }
        var removeIds: [String] = []
        var removeSet = Set<String>()
        var pendingTombs: [String: Int64] = [:]
        for rec in localSamples {
            if removeSet.insert(rec.id).inserted { removeIds.append(rec.id) }
            let rt = max(rec.updatedAt ?? 0, rec.createdAt ?? 0)
            pendingTombs[rec.id] = max(pendingTombs[rec.id] ?? 0, max(now, rt + 1))
        }

        var cloudRemoved = 0
        var cloudUpdated = false
        var cloudHadBackup = false

        if let token, let userId, let dek {
            let state = loadState(userId)
            var tombs: [String: Int64] = [:]
            for (id, at) in state.tombstones where at > 0 && now - at <= tombstoneTTL {
                tombs[id] = at
            }
            for (id, at) in pendingTombs {
                tombs[id] = max(tombs[id] ?? 0, at)
            }

            if try await CloudApi.backupMeta(token: token) != nil {
                cloudHadBackup = true
                let (raw, _) = try await CloudApi.downloadBackup(token: token)
                let text = try BackupCrypto.open(dek: dek, payload: raw)
                guard let payload = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
                    throw CloudException("BACKUP_FORMAT", "备份内容无法解析")
                }
                let pv = (payload["v"] as? NSNumber)?.intValue ?? 1
                guard pv == 1 else {
                    throw CloudException("BACKUP_FORMAT", "备份格式版本不支持，请升级客户端")
                }
                if let remoteT = payload["tombstones"] as? [String: Any] {
                    for (id, v) in remoteT {
                        let at = (v as? NSNumber)?.int64Value ?? 0
                        tombs[id] = max(tombs[id] ?? at, at)
                    }
                }

                var remoteRecords: [Any] = payload["records"] as? [Any] ?? []
                if remoteRecords.isEmpty, let s = payload["records"] as? String, !s.isEmpty {
                    if let arr = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [Any] {
                        remoteRecords = arr
                    } else if let obj = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any],
                              let arr = obj["records"] as? [Any] {
                        remoteRecords = arr
                    }
                }

                var kept: [Any] = []
                var keptIds: [String] = []
                for item in remoteRecords {
                    var obj = item as? [String: Any]
                    if obj == nil, let s = item as? String, !s.isEmpty {
                        obj = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any]
                    }
                    guard let obj else {
                        kept.append(item)
                        continue
                    }
                    let id = (obj["id"] as? String) ?? ""
                    if isSampleJson(obj) {
                        cloudRemoved += 1
                        if !id.isEmpty {
                            let added = (obj["__addedAt"] as? NSNumber)?.int64Value ?? 0
                            let at = max(now, max(recordTime(obj), added) + 1)
                            tombs[id] = max(tombs[id] ?? 0, at)
                            if removeSet.insert(id).inserted { removeIds.append(id) }
                        }
                    } else {
                        kept.append(obj)
                        if !id.isEmpty { keptIds.append(id) }
                    }
                }
                for id in keptIds { tombs.removeValue(forKey: id) }
                pruneTombstones(&tombs, now: now)

                if cloudRemoved > 0 || !localSamples.isEmpty {
                    var newPayload: [String: Any] = [
                        "v": 1,
                        "at": now,
                        "device": "ios",
                        "records": kept,
                        "tombstones": tombs,
                    ]
                    if let prof = payload["profile"] { newPayload["profile"] = prof }
                    guard let plain = try? JSONSerialization.data(withJSONObject: newPayload) else {
                        throw CloudException("BACKUP_FORMAT", "备份内容无法解析")
                    }
                    let bytes = try BackupCrypto.seal(dek: dek, plain: plain)
                    let meta = try await CloudApi.uploadBackup(token: token, bytes: bytes, recordCount: kept.count)
                    cloudUpdated = true
                    saveState(userId, SyncState(ids: keptIds, tombstones: tombs,
                                                lastVersion: meta.version, lastPushAt: now))
                } else {
                    var st = state
                    st.tombstones = tombs
                    saveState(userId, st)
                }
            } else {
                pruneTombstones(&tombs, now: now)
                var st = state
                st.tombstones = tombs
                saveState(userId, st)
            }
        }

        var localRemoved = 0
        if !removeIds.isEmpty {
            for id in removeIds {
                if tickets.record(id: id) != nil {
                    tickets.delete(id)
                    localRemoved += 1
                }
            }
        }
        return CloudDeleteSamplesResult(
            localRemoved: localRemoved,
            cloudRemoved: cloudRemoved,
            cloudUpdated: cloudUpdated,
            cloudHadBackup: cloudHadBackup
        )
    }
}

// MARK: - 登录态与资料同步

@MainActor
final class CloudAccountStore: ObservableObject {

    static let shared = CloudAccountStore()
    private static let sessionKey = "jdd-cloud-session.v1"
    private static let defaultProfileName = "TraceDot用户"
    static let maxAvatarChars = 200 * 1024

    @Published var session: CloudSession?
    /// 服务端下发的等级与特殊称号（founder / tester）。发布出来让「我的」「账号」即时刷新。
    @Published private(set) var level: Int = CloudMeta.level
    @Published private(set) var badges: [String] = CloudMeta.badges

    private init() {
        if let raw = UserDefaults.standard.string(forKey: Self.sessionKey) {
            session = CloudSessionCodec.decode(raw)
        }
        level = CloudMeta.level
        badges = CloudMeta.badges
    }

    /// 写入等级 / 徽章：同时更新本地缓存与已发布状态。
    func applyMeta(level: Int, badges: [String]) {
        CloudMeta.set(level, badges)
        self.level = CloudMeta.level
        self.badges = CloudMeta.badges
    }

    /// 拉取云端资料刷新等级 / 徽章（冷启动、回前台、进入我的页都会触发）。
    func refreshProfile() async {
        guard let token = session?.token else { return }
        if let cloud = try? await CloudApi.getProfile(token: token) {
            applyMeta(level: cloud.level, badges: cloud.badges)
        }
    }

    private func persist(_ session: CloudSession?) {
        self.session = session
        if let session, let text = CloudSessionCodec.encode(session) {
            UserDefaults.standard.set(text, forKey: Self.sessionKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.sessionKey)
        }
    }

    func login(email: String, password: String) async throws -> CloudSession {
        let result = try await CloudApi.login(email: email, password: password)
        persist(result)
        return result
    }

    func register(email: String, password: String) async throws -> CloudApi.RegisterResult {
        let result = try await CloudApi.register(email: email, password: password)
        persist(result.session)
        return result
    }

    func recover(email: String, recoveryCode: String, nextPassword: String) async throws -> CloudApi.RegisterResult {
        let result = try await CloudApi.recover(email: email, recoveryCode: recoveryCode, nextPassword: nextPassword)
        persist(result.session)
        return result
    }

    func signOut() async {
        if let s = session { await CloudApi.logout(token: s.token) }
        CloudApi.dek = nil
        applyMeta(level: 1, badges: [])
        persist(nil)
    }

    func unlockDek(password: String) throws {
        guard let s = session else { throw CloudException("LOCKED", "请先登录云端账号") }
        try CloudApi.unlockDek(password: password, vault: s.vault)
    }

    /// 登录后：云端有资料就覆盖本地；云端为空而本机有昵称/头像时推上去。
    func afterLogin(_ session: CloudSession, settings: AppSettings) async {
        let trimmedLocal = settings.profileName.trimmingCharacters(in: .whitespaces)
        let localName = trimmedLocal == Self.defaultProfileName ? "" : trimmedLocal
        let localAvatar = settings.profileAvatar
        guard let cloud = try? await CloudApi.getProfile(token: session.token) else { return }
        applyMeta(level: cloud.level, badges: cloud.badges)
        let trimmedCloud = cloud.nickname.trimmingCharacters(in: .whitespaces)
        let cloudName = trimmedCloud == Self.defaultProfileName ? "" : trimmedCloud
        let cloudAvatar = cloud.avatar.trimmingCharacters(in: .whitespaces)

        if !cloudName.isEmpty || !cloudAvatar.isEmpty {
            settings.profileName = cloudName.isEmpty ? localName : cloudName
            settings.profileAvatar = cloudAvatar.isEmpty ? localAvatar : cloudAvatar
        } else if !localName.isEmpty || Self.avatarForCloud(localAvatar) != "" {
            try? await CloudApi.saveProfile(token: session.token, name: localName, avatar: Self.avatarForCloud(localAvatar))
        }
    }

    static func avatarForCloud(_ local: String) -> String {
        local.hasPrefix("data:image/") ? local : ""
    }

    /// 把当前本机资料推到云端；失败返回可读原因，成功返回 nil。
    func pushProfile(token: String, name: String, avatar: String) async -> String? {
        let cleanName = name.trimmingCharacters(in: .whitespaces) == Self.defaultProfileName
            ? "" : name.trimmingCharacters(in: .whitespaces)
        let cloudAvatar = Self.avatarForCloud(avatar)
        if cleanName.isEmpty && cloudAvatar.isEmpty { return nil }
        if cloudAvatar.count > Self.maxAvatarChars { return "头像超过 200KB" }
        do {
            try await CloudApi.saveProfile(token: token, name: String(cleanName.prefix(32)), avatar: cloudAvatar)
            return nil
        } catch let e as CloudException {
            return e.message
        } catch {
            return "云端保存失败，请稍后重试"
        }
    }
}
