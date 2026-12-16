import SwiftUI

/// 一键导出全部票面：逐张用 5.5 渲染器出 PNG，落进临时目录后交给系统分享。
/// 失败张数如实显示，绝不拿占位图冒充票面。
struct TicketImagesSheet: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var done = 0
    @State private var failed = 0
    @State private var total = 0
    @State private var urls: [URL] = []
    @State private var running = false
    @State private var started = false

    var body: some View {
        let c = JddPalette.of(scheme)
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(running ? "正在出图 \(done) / \(total)" : (started ? "已出图 \(urls.count) 张" : "共 \(total) 张票根"))
                    .font(JddFont.sectionTitle)
                    .foregroundColor(c.text)

                ProgressView(value: total == 0 ? 0 : Double(done), total: Double(max(total, 1)))
                    .tint(c.blue)

                if failed > 0 {
                    Text("\(failed) 张没有出图（渲染器返回失败），已跳过。")
                        .font(JddFont.caption)
                        .foregroundColor(c.danger)
                }

                if !urls.isEmpty && !running {
                    ShareLink(items: urls) {
                        HStack(spacing: 6) {
                            Image(systemName: JddIcon.download).font(.system(size: 13, weight: .semibold))
                            Text("分享 / 存储 \(urls.count) 张 PNG").font(JddFont.button).kerning(0.96)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: JddRadius.r3).fill(c.blue))
                    }
                }

                Text("票面由 5.5 的 canvas 渲染器出图，与珍藏册里看到的一致；PNG 落在临时目录，分享后可存进「照片」或「文件」。")
                    .font(JddFont.caption)
                    .foregroundColor(c.text3)

                Spacer(minLength: 0)

                JddButton(title: running ? "出图中…" : "关闭", kind: .secondary, enabled: !running) { dismiss() }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(JddPageBackground(scheme: scheme))
            .navigationTitle("导出票面")
            .navigationBarTitleDisplayMode(.inline)
        }
        .task { await run() }
    }

    @MainActor
    private func run() async {
        guard !running else { return }
        running = true
        started = true
        let records = app.records
        total = records.count
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("迹点点票面", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        for (index, record) in records.enumerated() {
            if let image = await TicketFaceRenderer.shared.image(for: record, mode: "album"),
               let data = image.pngData() {
                let name = String(format: "%03d-%@.png", index + 1, Self.safeName(record))
                let url = dir.appendingPathComponent(name)
                if (try? data.write(to: url, options: .atomic)) != nil {
                    urls.append(url)
                } else {
                    failed += 1
                }
            } else {
                failed += 1
            }
            done += 1
        }
        running = false
    }

    private static func safeName(_ record: TicketRecord) -> String {
        let raw = "\(AlbumModel.kindLabel(record.kindValue))\(AlbumModel.titleOf(record))\(record.date ?? "")"
        let bad = CharacterSet(charactersIn: "\\/:*?\"<>|")
        return raw.components(separatedBy: bad).joined(separator: "-")
    }
}
