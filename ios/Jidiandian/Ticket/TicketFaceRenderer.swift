import CryptoKit
import UIKit
import WebKit

/// 5.5 票面光栅化器（iOS 版）。
///
/// 与安卓 `TicketRenderer.kt` 同一套契约：外壳全原生，票面交给一个离屏 WKWebView
/// 跑 5.5 的 canvas 渲染器（ticket / bpass / transit / venue 四套 JS + bwip + MiSans），
/// 取 dataURL 后落成 UIImage。渲染器、底图、字体、二维码库全部随 App 投递，离线可用。
///
/// 缓存：Caches/ticket-cache/<key>.png，key = 渲染版本 + mode + 渲染字段 JSON 的 SHA-1。
/// thumb 模式同时降采样到 480 宽，用于珍藏册封面流首帧。
@MainActor
final class TicketFaceRenderer {

    static let shared = TicketFaceRenderer()

    /// 渲染器版本：换渲染器资源时手动 +1，旧缓存整体失效。
    private let version = "6.0.1-ios1"
    private let thumbWidth: CGFloat = 480
    private let failedTTL: TimeInterval = 60
    private let renderTimeout: UInt64 = 20_000_000_000

    private var webView: WKWebView?
    private var root: URL?
    private var ready = false

    private var seq = 0
    private var activeId: String?
    private var pending: ((String?) -> Void)?

    private let mem = NSCache<NSString, UIImage>()
    private var failed: [String: Date] = [:]

    private init() {
        mem.countLimit = 40
    }

    // MARK: - 对外入口

    /// 渲染一张票面。失败返回 nil（调用方展示兜底文案，绝不伪造票面）。
    func image(for record: TicketRecord, mode: String) async -> UIImage? {
        guard let json = Self.renderJson(record) else { return nil }
        let key = cacheKey(json: json, mode: mode)
        if let hit = mem.object(forKey: key as NSString) { return hit }
        if let disk = await Self.readDisk(key) {
            mem.setObject(disk, forKey: key as NSString)
            return disk
        }
        if let at = failed[key], Date().timeIntervalSince(at) < failedTTL { return nil }

        guard let view = await prepare(),
              let dataUrl = await renderOnWebView(view, json: json, mode: mode),
              let decoded = Self.decode(dataUrl) else {
            failed[key] = Date()
            return nil
        }
        let out = mode == "thumb" ? Self.fitWidth(decoded, maxWidth: thumbWidth) : decoded
        // 工坊预览随输入变化，只进内存不落盘；落盘与裁剪放到后台，避免阻塞主线程
        if mode != "preview" {
            Task.detached(priority: .utility) { Self.saveDisk(key, image: out) }
        }
        mem.setObject(out, forKey: key as NSString)
        failed.removeValue(forKey: key)
        return out
    }

    /// 保存时顺手生成封面流缩略图（JPEG dataURL），写回记录的 `thumb`。
    func thumbDataURL(for record: TicketRecord) async -> String? {
        guard let img = await image(for: record, mode: "thumb"),
              let data = img.jpegData(compressionQuality: 0.86) else { return nil }
        return "data:image/jpeg;base64," + data.base64EncodedString()
    }

    func clearAll() {
        mem.removeAllObjects()
        failed.removeAll()
        let dir = Self.cacheDir()
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
    }

    // MARK: - WebView

    private func prepare() async -> WKWebView? {
        if let view = webView, ready { return view }

        if webView == nil {
            guard let root = Self.resourceRoot() else { return nil }
            self.root = root
            let config = WKWebViewConfiguration()
            config.setURLSchemeHandler(TicketSchemeHandler(root: root), forURLScheme: Self.scheme)
            let ucc = WKUserContentController()
            ucc.add(TicketBridgeHandler(), name: Self.bridgeName)
            ucc.addUserScript(WKUserScript(
                source: Self.bootstrapJS,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            ))
            config.userContentController = ucc

            let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 420, height: 420), configuration: config)
            view.isOpaque = false
            view.backgroundColor = .clear
            webView = view
            let entry = URL(string: "\(Self.scheme)://local/www/ticket-harness.html")!
            view.load(URLRequest(url: entry))
        }

        guard let view = webView else { return nil }
        // harness 就绪等待：最多 6 秒（与安卓 120 × 50ms 同口径）
        for _ in 0..<120 {
            if let value = try? await view.evaluateJavaScript("window.jddHarnessReady===true"),
               (value as? Bool) == true {
                ready = true
                return view
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return nil
    }

    private func renderOnWebView(_ view: WKWebView, json: String, mode: String) async -> String? {
        // 串行化：同一时刻只跑一张，避免回调串图
        var guardCount = 0
        while activeId != nil && guardCount < 600 {
            guardCount += 1
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        if activeId != nil { return nil }

        seq += 1
        let id = String(seq)
        let script = "window.jddRenderToBridge(\(Self.jsString(id)),\(Self.jsString(json)),\(Self.jsString(mode)))"

        return await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            activeId = id
            pending = { value in cont.resume(returning: value) }
            view.evaluateJavaScript(script) { _, _ in }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: self.renderTimeout)
                self.finish(id: id, dataUrl: nil)
            }
        }
    }

    /// 桥回传结果：只有 id 匹配当前请求才认，防止异步串图。
    fileprivate func finish(id: String, dataUrl: String?) {
        guard id == activeId, let cb = pending else { return }
        activeId = nil
        pending = nil
        cb(dataUrl)
    }

    // MARK: - 缓存

    private func cacheKey(json: String, mode: String) -> String {
        let raw = "\(version)|\(mode)|\(json)"
        let digest = Insecure.SHA1.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func readDisk(_ key: String) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            let url = cacheDir().appendingPathComponent("\(key).png")
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return UIImage(contentsOfFile: url.path)
        }.value
    }

    private nonisolated static func saveDisk(_ key: String, image: UIImage) {
        guard let data = image.pngData() else { return }
        let dir = cacheDir()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent("\(key).png"), options: .atomic)
        prune()
    }

    private nonisolated static func prune() {
        let dir = cacheDir()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]
        ), files.count > 300 else { return }
        let sorted = files.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
        for url in sorted.prefix(sorted.count - 300) { try? FileManager.default.removeItem(at: url) }
    }

    private nonisolated static func cacheDir() -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("ticket-cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 工具

    /// 送到渲染器的 JSON：去掉 thumb / adjust / tk（不影响票面，且避免传大段 base64）。
    /// 纯函数，非隔离：视图在渲染 key 里也要用它。
    nonisolated static func renderJson(_ record: TicketRecord) -> String? {
        var copy = record
        copy.thumb = nil
        copy.adjust = nil
        copy.tk = nil
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(copy) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func decode(_ dataUrl: String) -> UIImage? {
        guard let comma = dataUrl.firstIndex(of: ",") else { return nil }
        let base64 = String(dataUrl[dataUrl.index(after: comma)...])
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else { return nil }
        return UIImage(data: data)
    }

    private static func fitWidth(_ src: UIImage, maxWidth: CGFloat) -> UIImage {
        guard src.size.width > maxWidth, src.size.width > 0 else { return src }
        let scale = maxWidth / src.size.width
        let size = CGSize(width: maxWidth, height: max(1, (src.size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            src.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// JS 字符串字面量：JSON 的字符串编码本身就是合法的 JS 字面量。
    private static func jsString(_ value: String) -> String {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode([value]),
           let text = String(data: data, encoding: .utf8),
           text.count >= 2 {
            return String(text.dropFirst().dropLast())
        }
        return "\"\""
    }

    // MARK: - 资源

    static let scheme = "jdd-ticket"
    static let bridgeName = "jddBridge"

    static func resourceRoot() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("AppResources/ticket", isDirectory: true))
            candidates.append(res.appendingPathComponent("ticket", isDirectory: true))
        }
        if let direct = Bundle.main.url(forResource: "ticket", withExtension: nil) {
            candidates.append(direct)
        }
        for url in candidates {
            let probe = url.appendingPathComponent("www/ticket-harness.html")
            if fm.fileExists(atPath: probe.path) { return url }
        }
        return nil
    }

    /// 文档开始前注入：站库文本（绕开自定义协议不支持 fetch 的限制）、fetch 垫片、原生桥。
    private static var bootstrapJS: String {
        var stations = ""
        if let root = resourceRoot() {
            let url = root.appendingPathComponent("data/stations.txt")
            stations = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        }
        let literal = jsString(stations)
        return """
        (function () {
          window.__JDD_STATIONS = \(literal);
          var origFetch = window.fetch ? window.fetch.bind(window) : null;
          window.fetch = function (input, init) {
            var url = String(input && input.url ? input.url : input);
            if (url.indexOf('/data/stations.txt') >= 0) {
              return Promise.resolve(new Response(window.__JDD_STATIONS || '', {
                status: 200,
                headers: { 'content-type': 'text/plain; charset=utf-8' }
              }));
            }
            if (origFetch) return origFetch(input, init);
            return Promise.reject(new Error('fetch unavailable'));
          };
          window.JddBridge = {
            onResult: function (id, dataUrl) {
              try { window.webkit.messageHandlers.\(bridgeName).postMessage({ t: 'r', id: id, dataUrl: dataUrl }); } catch (e) {}
            },
            onError: function (id, message) {
              try { window.webkit.messageHandlers.\(bridgeName).postMessage({ t: 'e', id: id, msg: String(message == null ? '' : message) }); } catch (e) {}
            }
          };
        })();
        """
    }
}

// MARK: - JS → 原生

private final class TicketBridgeHandler: NSObject, WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == TicketFaceRenderer.bridgeName,
              let body = message.body as? [String: Any] else { return }
        let id = body["id"] as? String ?? ""
        let type = body["t"] as? String ?? ""
        let dataUrl = body["dataUrl"] as? String
        Task { @MainActor in
            TicketFaceRenderer.shared.finish(id: id, dataUrl: type == "r" ? dataUrl : nil)
        }
    }
}

// MARK: - 自定义协议（把 bundle 里的 Resources/ticket 目录映射成可用的同源资源）

final class TicketSchemeHandler: NSObject, WKURLSchemeHandler {

    private let root: URL

    init(root: URL) {
        self.root = root.standardizedFileURL
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        var path = url.path
        if path.hasPrefix("/") { path.removeFirst() }
        path = path.removingPercentEncoding ?? path
        let fileURL = root.appendingPathComponent(path).standardizedFileURL
        // 越界保护
        guard fileURL.path.hasPrefix(root.path),
              let data = try? Data(contentsOf: fileURL) else {
            let response = HTTPURLResponse(
                url: url, statusCode: 404, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/plain"]
            )!
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(Data("not found".utf8))
            urlSchemeTask.didFinish()
            return
        }
        let response = HTTPURLResponse(
            url: url, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": Self.mimeType(fileURL.pathExtension),
                "Access-Control-Allow-Origin": "*",
                "Cache-Control": "no-cache",
            ]
        )!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    private static func mimeType(_ ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "txt": return "text/plain; charset=utf-8"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "webp": return "image/webp"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        default: return "application/octet-stream"
        }
    }
}
