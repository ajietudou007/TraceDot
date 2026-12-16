import Foundation

/// 票根本地存储：与安卓「本地优先 + 单文件快照 + 可导出恢复」同一套契约。
///
/// 落盘位置 `Application Support/Jidiandian/trip-ledger.records.json`，
/// 外层的 `schema` 就是安卓 `RecordRepository` 导出的 `trip-ledger.records.v1`，
/// 两端的备份文件因此可以互换（导入导出在下一批次接入）。
final class TicketStore: ObservableObject {

    static let schema = "trip-ledger.records.v1"

    @Published private(set) var records: [TicketRecord] = []
    /// 每次记录集合变更自增：供统计结果等派生数据做轻量缓存键。
    private(set) var revision: Int = 0

    private let fileURL: URL
    private let queue = DispatchQueue(label: "com.jidiandian.tickets", qos: .utility)

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultURL()
        load()
    }

    // MARK: - 读写

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            records = []
            return
        }
        if let list = Self.decode(data) {
            records = list
        } else {
            records = []
        }
        revision &+= 1
    }

    func all() -> [TicketRecord] { records }

    func record(id: String?) -> TicketRecord? {
        guard let id else { return nil }
        return records.first { $0.id == id }
    }

    /// 新增或覆盖（按 id 对齐）。写入是整体快照，避免半条记录落盘。
    func save(_ record: TicketRecord) {
        var list = records
        if let index = list.firstIndex(where: { $0.id == record.id }) {
            list[index] = record
        } else {
            list.append(record)
        }
        records = list
        revision &+= 1
        persist(list)
    }

    func save(_ list: [TicketRecord]) {
        var merged = records
        for record in list {
            if let index = merged.firstIndex(where: { $0.id == record.id }) {
                merged[index] = record
            } else {
                merged.append(record)
            }
        }
        records = merged
        revision &+= 1
        persist(merged)
    }

    func delete(_ id: String) {
        let list = records.filter { $0.id != id }
        records = list
        revision &+= 1
        persist(list)
    }

    func clear() {
        records = []
        revision &+= 1
        persist([])
    }

    // MARK: - 落盘

    private func persist(_ list: [TicketRecord]) {
        let url = fileURL
        queue.async {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                let payload = ExportEnvelope(
                    schema: TicketStore.schema,
                    exportedAt: Int64(Date().timeIntervalSince1970 * 1000),
                    records: list
                )
                let data = try encoder.encode(payload)
                try data.write(to: url, options: .atomic)
            } catch {
                // 落盘失败不阻断界面：下一次保存会重写整份快照
            }
        }
    }

    private struct ExportEnvelope: Codable {
        let schema: String
        let exportedAt: Int64
        let records: [TicketRecord]
    }

    /// 兼容三种形态：外层 envelope、纯数组、5.5 的 `{records:[…]}`。
    static func decode(_ data: Data) -> [TicketRecord]? {
        let decoder = JSONDecoder()
        if let env = try? decoder.decode(ExportEnvelope.self, from: data) {
            return env.records
        }
        if let list = try? decoder.decode([TicketRecord].self, from: data) {
            return list
        }
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let raw = obj["records"],
           let inner = try? JSONSerialization.data(withJSONObject: raw) {
            return try? decoder.decode([TicketRecord].self, from: inner)
        }
        return nil
    }

    private static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("Jidiandian", isDirectory: true)
            .appendingPathComponent("trip-ledger.records.json")
    }
}
