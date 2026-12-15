import Foundation

/// 与安卓 `DateText` 同一套归一规则。
///
/// 5.5 备份里的 `date` 是自由文本，实际出现过 `2024-05-06`、`2024-5-6`、`2024/05/06`、`2024-05`，
/// 所以读到的任何形态都不能直接下标切串，统一先归一；识别不了返回 nil，由调用方兜底。
enum DateText {

    private static let parts = try! NSRegularExpression(pattern: "(\\d{4})\\D*(\\d{1,2})?\\D*(\\d{1,2})?")

    /// 归一成 `yyyy-MM-dd`；无法构成合法日期返回 nil。
    static func isoDate(_ raw: String?) -> String? {
        guard let t = split(raw), let month = t.1, let day = t.2 else { return nil }
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        var c = DateComponents()
        c.year = t.0
        c.month = month
        c.day = day
        let cal = Calendar(identifier: .gregorian)
        guard let date = cal.date(from: c) else { return nil }
        // 回读校验：2 月 31 日这类会被 Calendar 顺延，必须比对回来
        let back = cal.dateComponents([.year, .month, .day], from: date)
        guard back.year == t.0, back.month == month, back.day == day else { return nil }
        return String(format: "%04d-%02d-%02d", t.0, month, day)
    }

    /// 归一成 `yyyy-MM`；只有年份也能识别，缺月时为 01。
    static func isoMonth(_ raw: String?) -> String? {
        guard let t = split(raw) else { return nil }
        let month = t.1 ?? 1
        guard (1...12).contains(month) else { return nil }
        return String(format: "%04d-%02d", t.0, month)
    }

    /// 年份；识别不了返回 nil。
    static func year(_ raw: String?) -> String? {
        guard let t = split(raw) else { return nil }
        return String(t.0)
    }

    /// 解析成 `Date`（本地零点），失败返回 nil。
    static func date(_ raw: String?) -> Date? {
        guard let iso = isoDate(raw) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: iso)
    }

    private static func split(_ raw: String?) -> (Int, Int?, Int?)? {
        let text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count < 4 { return nil }
        let ns = text as NSString
        guard let m = parts.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        // 只匹配到合法前缀的输入（如 2024-05-061）直接拒绝
        let end = m.range.location + m.range.length
        if end < ns.length, let ch = ns.substring(with: NSRange(location: end, length: 1)).first, ch.isNumber {
            return nil
        }
        func group(_ i: Int) -> Int? {
            let r = m.range(at: i)
            if r.location == NSNotFound { return nil }
            return Int(ns.substring(with: r))
        }
        guard let y = group(1), (1900...2200).contains(y) else { return nil }
        return (y, group(2), group(3))
    }
}
