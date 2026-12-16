import Foundation
import PDFKit
import UIKit
import Vision

/// 票面图片识别 / PDF 导入（iOS 版）：
/// 用 Vision `VNRecognizeTextRequest` + PDFKit 取文字，再走 `TicketTextParse` 的离线规则解析成票根。
enum TicketOcr {

    // MARK: - 图片 OCR

    /// 图片缩到最长边 1600px 后走 Vision 逐行识别（对应安卓 `imageDataUrl` + 视觉转录）。
    static func recognizeText(from image: UIImage) async -> String {
        let scaled = downscale(image, maxSide: 1600)
        guard let cg = scaled.cgImage else { return "" }
        return await withCheckedContinuation { (cont: CheckedContinuation<String, Never>) in
            let lock = NSLock()
            var resumed = false
            func finish(_ s: String) {
                lock.lock()
                defer { lock.unlock() }
                if resumed { return }
                resumed = true
                cont.resume(returning: s)
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { req, _ in
                    let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                    let lines = obs.compactMap { $0.topCandidates(1).first?.string }
                    finish(lines.joined(separator: "\n"))
                }
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "en-US"]
                request.usesLanguageCorrection = true
                let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    finish("")
                }
            }
        }
    }

    private static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let w = image.size.width
        let h = image.size.height
        let longest = max(w, h)
        if longest <= maxSide || longest <= 0 { return image }
        let scale = maxSide / longest
        let target = CGSize(width: max(1, w * scale), height: max(1, h * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    // MARK: - PDF 文本层（PDFKit）

    struct PdfExtracted {
        let text: String
        let lines: [String]
    }

    /// 用 PDFKit 抽文本层；扫描件没有文本返回 nil，由调用方渲染首页走 OCR 兜底。
    static func extractPdf(_ url: URL) -> PdfExtracted? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { return nil }
        var lines: [String] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i), let s = page.string, !s.isEmpty else { continue }
            lines.append(contentsOf: s.components(separatedBy: .newlines))
        }
        if lines.isEmpty { return nil }
        let text = lines.joined(separator: "\n")
            .replacingOccurrences(of: "(?m)^(站\\s*)+", with: " ", options: .regularExpression)
        let compact = text.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        if compact.count < 4 { return nil }
        return PdfExtracted(text: lines.joined(separator: "\n"), lines: lines)
    }

    /// 扫描版 PDF：把第一页渲成 1240 宽的图片。
    static func pdfFirstPageImage(_ url: URL) -> UIImage? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let doc = PDFDocument(url: url), let page = doc.page(at: 0) else { return nil }
        let box = page.bounds(for: .mediaBox)
        guard box.width > 0 else { return nil }
        let width: CGFloat = 1240
        let height = max(1, width * box.height / box.width)
        return page.thumbnail(of: CGSize(width: width, height: height), for: .mediaBox)
    }

    /// 导入一张 PDF：先走文本层离线解析；无文本层（扫描件）自动转图片 OCR。
    static func importPdf(_ url: URL) async -> TicketTextParse.ParsedTicket? {
        if let extracted = extractPdf(url) {
            let ys = [Float](repeating: 0, count: extracted.lines.count)
            let direct = TicketTextParse.parsePdf(extracted.text, lines: extracted.lines, ys: ys)
            if direct.hasAnything { return direct }
        }
        guard let image = pdfFirstPageImage(url) else { return nil }
        let text = await recognizeText(from: image)
        let ocr = parseRail(text)
        return ocr.hasAnything ? ocr : nil
    }

    // MARK: - 火车票

    /// OCR 转录文本 → 铁路票面字段。
    static func parseRail(_ transcript: String) -> TicketTextParse.ParsedTicket {
        var primary = TicketTextParse.parseTicketText(transcript)
        if !(primary.startStation ?? "").isEmpty && !(primary.endStation ?? "").isEmpty {
            return primary
        }
        guard let fallback = TicketTextParse.parsePasteText(transcript) else { return primary }
        if (primary.startStation ?? "").isEmpty { primary.startStation = fallback.startStation }
        if (primary.endStation ?? "").isEmpty { primary.endStation = fallback.endStation }
        if (primary.date ?? "").isEmpty { primary.date = fallback.date }
        if (primary.price ?? "").isEmpty { primary.price = fallback.price }
        if (primary.ticketNo ?? "").isEmpty { primary.ticketNo = fallback.ticketNo }
        if (primary.ticketMachineId ?? "").isEmpty { primary.ticketMachineId = fallback.ticketMachineId }
        return primary
    }

    // MARK: - 登机牌

    struct ParsedFlight {
        var flightNo: String?
        var airlineCode: String?
        var cityFrom: String?
        var cityTo: String?
        var airportFrom: String?
        var airportTo: String?
        var fromCode: String?
        var toCode: String?
        var termFrom: String?
        var termTo: String?
        var date: String?
        var boarding: String?
        var takeoff: String?
        var gate: String?
        var seat: String?
        var cabin: String?
        var seq: String?
        var etkt: String?
        var nameCn: String?
        var pinyin: String?

        var hasAnything: Bool {
            let list = [flightNo, cityFrom, cityTo, date, boarding, takeoff, gate, seat]
            return list.contains { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).count > 0 }
        }
    }

    private static let months: [String: String] = [
        "JAN": "01", "FEB": "02", "MAR": "03", "APR": "04", "MAY": "05", "JUN": "06",
        "JUL": "07", "AUG": "08", "SEP": "09", "OCT": "10", "NOV": "11", "DEC": "12",
    ]

    private struct Airport {
        let name: String
        let city: String
        let code: String
    }

    private static let airports: [String: Airport] = {
        guard let text = BundleResource.text("airports", "txt") else { return [:] }
        var out: [String: Airport] = [:]
        for line in text.components(separatedBy: .newlines) {
            let p = line.split(separator: "|", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard p.count >= 4 else { continue }
            let code = p[0].uppercased()
            let city = p[1]
            let en = p[2]
            let ap = p[3]
            let name = !ap.isEmpty ? ap : (!city.isEmpty ? city : en)
            if !code.isEmpty && !name.isEmpty {
                out[code] = Airport(name: name, city: city, code: code)
            }
        }
        return out
    }()

    /// OCR 转录文本 → 登机牌字段（航班号、机场三字码、时间、登机口、座位等）。
    static func parseFlight(_ transcript: String) -> ParsedFlight {
        let t = transcript.replacingOccurrences(of: "\u{00a0}", with: " ").replacingOccurrences(of: "\u{3000}", with: " ")
        let upper = t.uppercased()
        var out = ParsedFlight()
        let known = airports

        if let m = Rx("(?<![A-Z0-9])([A-Z0-9]{2})\\s?(\\d{3,4})(?![A-Z0-9])").first(upper) {
            let carrier = m.g[1]
            let digits = carrier.contains { $0.isNumber }
            let letters = carrier.allSatisfy { $0.isLetter }
            if digits || letters {
                out.flightNo = carrier + m.g[2]
                out.airlineCode = carrier
            }
        }

        // 日期：25OCT / 25 OCT 2026 / 2026-10-25
        if let m = Rx("(\\d{4})[-/.](\\d{1,2})[-/.](\\d{1,2})").first(t) {
            let y = Int(m.g[1]) ?? 0, mo = Int(m.g[2]) ?? 0, d = Int(m.g[3]) ?? 0
            out.date = String(format: "%04d-%02d-%02d", y, mo, d)
        } else {
            let all = Rx("(?<![0-9])(\\d{1,2})\\s*([A-Z]{3})\\s*(\\d{2,4})?(?![0-9A-Z])").all(upper)
            if let m = all.first(where: { months[$0[2]] != nil }) {
                let month = months[m[2]] ?? ""
                let day = Int(m[1]) ?? 0
                let nowYear = Calendar.current.component(.year, from: Date())
                let year: Int = {
                    guard let v = Int(m[3]) else { return nowYear }
                    return v < 100 ? 2000 + v : v
                }()
                if (1...31).contains(day) {
                    out.date = String(format: "%04d", year) + "-" + month + "-" + String(format: "%02d", day)
                }
            }
        }
        if let m = Rx("(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*日").first(t) {
            let y = Calendar.current.component(.year, from: Date())
            out.date = String(format: "%04d-%02d-%02d", y, Int(m.g[1]) ?? 0, Int(m.g[2]) ?? 0)
        }

        func timeNear(_ labels: [String]) -> String? {
            for label in labels {
                let esc = NSRegularExpression.escapedPattern(for: label)
                if let m = Rx(esc + "[^0-9]{0,16}(\\d{1,2})\\s*[:：]\\s*(\\d{2})").first(upper) {
                    return String(format: "%02d", Int(m.g[1]) ?? 0) + ":" + m.g[2]
                }
            }
            return nil
        }
        out.boarding = timeNear(["登机时间", "BOARDING TIME", "BOARDING", "登机"])
        out.takeoff = timeNear(["起飞时间", "DEPARTURE TIME", "DEPARTURE", "DEP", "起飞"])
        let times = Rx("(?<![0-9])(\\d{1,2})\\s*[:：]\\s*(\\d{2})(?![0-9])").all(upper)
        if out.boarding == nil, let t0 = times.first {
            out.boarding = String(format: "%02d", Int(t0[1]) ?? 0) + ":" + t0[2]
        }
        if out.takeoff == nil, times.count >= 2 {
            out.takeoff = String(format: "%02d", Int(times[1][1]) ?? 0) + ":" + times[1][2]
        }

        if let m = Rx("(?:GATE|登机口|闸口)[:：\\s]*([A-Z]?\\d{1,3})(?![A-Z0-9])").first(upper) {
            out.gate = m.g[1]
        }
        if let m = Rx("(?:SEAT|座位)[:：\\s]*([0-9]{1,2}\\s?[A-Z])(?![A-Z])").first(upper) {
            out.seat = m.g[1].replacingOccurrences(of: " ", with: "")
        }
        if let m = Rx("(?:CLASS|舱位|舱等)[:：\\s]*([A-Z])(?![A-Z])").first(upper) {
            out.cabin = m.g[1]
        }
        if let m = Rx("(?:SEQ|序号)[:：\\s]*(\\d{1,4})(?![0-9])").first(upper) {
            out.seq = m.g[1]
        }
        if let m = Rx("(?:ETKT|电子客票号|票号)[:：\\s]*(\\d{3}[-\\s]?\\d{10})").first(upper) {
            out.etkt = m.g[1].replacingOccurrences(of: " ", with: "")
        } else if let m = Rx("(?<![0-9])(\\d{3}-\\d{10})(?![0-9])").first(t) {
            out.etkt = m.g[1]
        }
        if let m = Rx("(?:姓名|NAME)[:：\\s]*([\\u4e00-\\u9fa5]{2,4})").first(t) {
            out.nameCn = m.g[1]
        }
        if out.nameCn == nil, let m = Rx("([\\u4e00-\\u9fa5]{2,4})\\s*(?:先生|女士|MS|MR)?").first(t) {
            let candidate = m.g[1]
            if !candidate.contains("登机") && !candidate.contains("航班") && !candidate.contains("出发")
                && !candidate.contains("到达") && !candidate.contains("座位") && !candidate.contains("序号") {
                out.nameCn = candidate
            }
        }
        if let m = Rx("(?:NAME|姓名)[:：\\s]*([A-Z]{2,}(?:\\s+[A-Z]{2,}){1,2})").first(upper) {
            out.pinyin = m.g[1]
        }

        // 三字码：先看 FROM/TO 标签，再退化为全文前两个机场码
        func assignFrom(_ code: String) {
            if out.fromCode != nil { return }
            guard let ap = known[code] else { return }
            out.fromCode = code
            out.airportFrom = ap.name
            out.cityFrom = ap.city.isEmpty ? stripAirportSuffix(ap.name) : ap.city
        }
        func assignTo(_ code: String) {
            if out.toCode != nil { return }
            guard let ap = known[code] else { return }
            if out.fromCode == code { return }
            out.toCode = code
            out.airportTo = ap.name
            out.cityTo = ap.city.isEmpty ? stripAirportSuffix(ap.name) : ap.city
        }
        if let m = Rx("(?:FROM|出发|始发|自)[^A-Z]{0,12}([A-Z]{3})(?![A-Z])").first(upper) {
            assignFrom(m.g[1])
        }
        if let m = Rx("(?:TO|到达|目的地|前往)[^A-Z]{0,12}([A-Z]{3})(?![A-Z])").first(upper) {
            assignTo(m.g[1])
        }
        if out.fromCode == nil || out.toCode == nil {
            let codes = Rx("(?<![A-Z0-9])([A-Z]{3})(?![A-Z0-9])").all(upper)
                .map { $0[1] }
                .filter { known[$0] != nil }
            for code in codes {
                if out.fromCode == nil { assignFrom(code) } else { assignTo(code) }
            }
        }
        let terms = Rx("(T\\d)(?![0-9])").all(upper).map { $0[1] }
        if let first = terms.first { out.termFrom = first }
        if terms.count > 1 { out.termTo = terms[1] }
        return out
    }

    private static func stripAirportSuffix(_ s: String) -> String {
        s.hasSuffix("机场") ? String(s.dropLast(2)) : s
    }
}
