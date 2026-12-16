import Foundation
import UniformTypeIdentifiers

/// 导入导出：与安卓 `RecordRepository.exportJson / importJson` 同一套外层结构
/// （`{schema: "trip-ledger.records.v1", exportedAt, records: [...]}`），两端备份可以直接互灌。
enum DataPort {

    static let schema = "trip-ledger.records.v1"

    // MARK: - 导出

    static func writeExport(records: [TicketRecord]) -> URL? {
        let payload = Envelope(
            schema: schema,
            exportedAt: Int64(Date().timeIntervalSince1970 * 1000),
            records: records
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("迹点点票根-\(WsDate.today()).json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: - 导入

    /// 读取一个备份文件。兼容三种形态：外层 envelope、纯数组、5.5 的 `{records:[…]}`。
    static func readRecords(from url: URL) -> [TicketRecord]? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return TicketStore.decode(data)
    }

    static var importTypes: [UTType] {
        var types: [UTType] = [.json]
        if let txt = UTType(filenameExtension: "txt") { types.append(txt) }
        return types
    }

    // MARK: - 示例票根

    /// 示例票根合并：已存在的同一 id 跳过，返回真正新增的条数。
    /// 与安卓一致：逐张预生成封面流缩略图 `thumb` 后一次性合并入库，首帧即可显示真实票面。
    @MainActor
    static func importSamples(
        into store: TicketStore,
        onProgress: ((Int, Int) -> Void)? = nil
    ) async -> Int {
        let existing = Set(store.records.map { $0.id })
        let samples = SampleTickets.build().filter { !existing.contains($0.id) }
        guard !samples.isEmpty else { return 0 }
        let total = samples.count
        var output: [TicketRecord] = []
        for (index, form) in samples.enumerated() {
            var saved = form
            if let thumb = await TicketFaceRenderer.shared.thumbDataURL(for: form) {
                saved.thumb = thumb
            }
            output.append(saved)
            onProgress?(index + 1, total)
        }
        store.save(output)
        return output.count
    }

    private struct Envelope: Codable {
        let schema: String
        let exportedAt: Int64
        let records: [TicketRecord]
    }
}
