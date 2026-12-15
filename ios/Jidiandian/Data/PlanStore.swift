import Foundation

/// 「我的旅游计划」的数据结构，字段与 V5.5.0 的 plan 对象逐项对齐：
/// id / title / need / days / weather / tips / packing / createdAt / ai / wantDays / truncated。
struct PlanItem: Codable, Hashable {
    var time: String = ""
    var type: String = "spot"
    var title: String = ""
    var note: String = ""
}

struct PlanDay: Codable, Hashable {
    var day: Int = 1
    var theme: String = ""
    var items: [PlanItem] = []
}

struct PlanWeather: Codable, Hashable {
    var day: Int = 1
    var text: String = "未知"
    var high: Double? = nil
    var low: Double? = nil
}

struct TravelPlan: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var need: String = ""
    var days: [PlanDay] = []
    var weather: [PlanWeather] = []
    var tips: [String] = []
    var packing: [String: [String]] = [:]
    var createdAt: String = ""
    var ai: Bool = true
    var wantDays: Int? = nil
    var truncated: Bool = false

    /// 列表副标题里的「N 天」。
    var dayCount: Int { days.count }

    /// 列表副标题里的「M 个地点」：只数 type=spot。
    var spotCount: Int { days.reduce(0) { $0 + $1.items.filter { $0.type == "spot" }.count } }

    var createdDate: String { String(createdAt.prefix(10)) }

    /// 行李分组按 5.5 的固定分组序展示，AI 多给的组排在后面。
    var packingGroups: [(String, [String])] {
        let known = TravelPlan.packingOrder.compactMap { key -> (String, [String])? in
            guard let v = packing[key], !v.isEmpty else { return nil }
            return (key, v)
        }
        let extra = packing
            .filter { !TravelPlan.packingOrder.contains($0.key) && !$0.value.isEmpty }
            .sorted { $0.key < $1.key }
            .map { ($0.key, $0.value) }
        return known + extra
    }

    static let packingOrder = ["证件", "衣物", "电子", "其他"]
}

/// 5.5 的 type 白名单，其余一律退化为 spot。
let planTypes: Set<String> = ["spot", "food", "hotel", "move"]

/// 行动类型的中文标签。
func planTypeLabel(_ type: String) -> String {
    switch type {
    case "food": return "美食"
    case "hotel": return "住宿"
    case "move": return "交通"
    default: return "行程点"
    }
}

/// 与 5.5 的 id 规则一致：p + base36 时间戳 + 4 位 base36 随机。
func newPlanId() -> String {
    let alphabet = Array("0123456789abcdefghijklmnopqrstuvwxyz")
    let suffix = String((0..<4).map { _ in alphabet[Int.random(in: 0..<36)] })
    return "p" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + suffix
}

/// 与 5.5 的 createdAt 一致：ISO 8601（UTC，带毫秒）。
func nowIso() -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f.string(from: Date())
}

/// 计划存储：单文件 JSON 快照，与安卓 DataStore 里的数组形状一致。
final class PlanStore: ObservableObject {

    @Published private(set) var plans: [TravelPlan] = []

    private let fileURL: URL
    private let queue = DispatchQueue(label: "com.jidiandian.plans", qos: .utility)

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultURL()
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            plans = []
            return
        }
        let decoder = JSONDecoder()
        plans = (try? decoder.decode([TravelPlan].self, from: data)) ?? []
    }

    func plan(id: String?) -> TravelPlan? {
        guard let id else { return nil }
        return plans.first { $0.id == id }
    }

    func save(_ plan: TravelPlan) {
        var list = plans
        if let index = list.firstIndex(where: { $0.id == plan.id }) {
            list[index] = plan
        } else {
            list.insert(plan, at: 0)
        }
        plans = list
        persist(list)
    }

    func delete(_ id: String) {
        let list = plans.filter { $0.id != id }
        plans = list
        persist(list)
    }

    func clear() {
        plans = []
        persist([])
    }

    private func persist(_ list: [TravelPlan]) {
        let url = fileURL
        queue.async {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                let data = try encoder.encode(list)
                try data.write(to: url, options: .atomic)
            } catch {
                // 与票根一致：失败不阻断界面，下一次保存重写整份快照
            }
        }
    }

    private static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("Jidiandian", isDirectory: true)
            .appendingPathComponent("trip-ledger.plans.json")
    }
}
