import Foundation
import UIKit

/// 电影海报匹配（OMDb）。与安卓 `VenueWorkshopScreen.kt` 同口径：
/// 片名清洗 → AI 转英文（失败退回原名）→ `?t=` → 未命中再 `?s=` 取首条带 Poster 的结果。
enum MoviePoster {

    private static let omdbKey = "d16f76c2"
    private static let omdbApi = "https://www.omdbapi.com/"

    /// 去掉年份括号 / 书名号 / 引号 / 多余空白。
    static func cleanTitle(_ name: String) -> String {
        var s = name
        s = s.replacingOccurrences(of: "[（(]\\s*(19|20)\\d{2}\\s*[)）]", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "[《》\"'“”]", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func getJSON(_ url: URL) async -> [String: Any]? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 6
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj
    }

    private static func encode(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s
    }

    private static func omdbFind(_ name: String) async -> String? {
        let tail = "&type=movie&apikey=\(omdbKey)"
        let q = encode(name)
        if let one = await getJSON(URL(string: "\(omdbApi)?t=\(q)\(tail)") ?? URL(string: omdbApi)!),
           (one["Response"] as? String) == "True",
           let poster = one["Poster"] as? String, !poster.isEmpty, poster != "N/A" {
            return poster
        }
        guard let list = await getJSON(URL(string: "\(omdbApi)?s=\(q)\(tail)") ?? URL(string: omdbApi)!),
              let arr = list["Search"] as? [[String: Any]] else { return nil }
        for item in arr {
            let p = item["Poster"] as? String ?? ""
            if !p.isEmpty && p != "N/A" { return p }
        }
        return nil
    }

    /// 联网匹配海报图：返回图片原始字节（失败返回 nil）。
    static func fetchPosterData(raw: String, translate: (String) async -> String?) async -> Data? {
        let clean = cleanTitle(raw)
        if clean.isEmpty { return nil }
        let ai = await translate(clean)
        let keyword = cleanTitle(ai ?? clean)
        var queries: [String] = []
        for q in [keyword, clean] where !q.isEmpty && !queries.contains(q) { queries.append(q) }

        let started = Date()
        var found: String?
        for q in queries {
            if Date().timeIntervalSince(started) > 8 { break }
            if let hit = await omdbFind(q) { found = hit; break }
        }
        guard let src = found, let url = URL(string: src) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              UIImage(data: data) != nil else { return nil }
        return data
    }

    /// 海报转 data URL：限宽 900，JPEG 86，随记录一起入库。
    static func toDataUrl(_ image: UIImage) -> String? {
        let w = image.size.width
        let h = image.size.height
        guard w > 0, h > 0 else { return nil }
        let target: UIImage
        if w > 900 {
            let th = max(1, h * 900 / w)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            target = UIGraphicsImageRenderer(size: CGSize(width: 900, height: th), format: format).image { _ in
                image.draw(in: CGRect(x: 0, y: 0, width: 900, height: th))
            }
        } else {
            target = image
        }
        guard let data = target.jpegData(compressionQuality: 0.86) else { return nil }
        return "data:image/jpeg;base64," + data.base64EncodedString()
    }

    static func decode(_ url: String?) -> UIImage? {
        guard let url, let range = url.range(of: "base64,") else { return nil }
        let b64 = String(url[range.upperBound...])
        guard !b64.isEmpty, let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else { return nil }
        return UIImage(data: data)
    }
}
