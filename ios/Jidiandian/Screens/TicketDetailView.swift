import SwiftUI

/// 票根详情：5.5 渲染器出的真实票面 + 只读信息分组 + 编辑 / 删除。
struct TicketDetailView: View {

    let recordId: String

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var showDelete = false

    private var record: TicketRecord? { app.tickets.record(id: recordId) }

    private var detailRows: [(String, String)] {
        guard let record else { return [] }
        return AlbumModel.detailRows(record)
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        Group {
            if let record {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        TicketFaceView(record: record)

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(detailRows.indices, id: \.self) { index in
                                let row = detailRows[index]
                                HStack(alignment: .top, spacing: 12) {
                                    Text(row.0)
                                        .font(JddFont.caption)
                                        .foregroundColor(c.text3)
                                        .frame(width: 76, alignment: .leading)
                                    Text(row.1)
                                        .font(JddFont.body)
                                        .foregroundColor(c.text)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.vertical, 11)
                                .padding(.horizontal, 14)
                                if index != detailRows.count - 1 {
                                    Rectangle().fill(c.line2).frame(height: 1).padding(.leading, 14)
                                }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
                        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous)
                            .stroke(c.line2, lineWidth: 1))

                        Text("票面由 5.5 的 canvas 渲染器现场出图；编辑后回到这里会重绘。")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)

                        JddButton(title: "编辑这张票根", icon: JddIcon.edit, kind: .secondary) {
                            app.push(.workshop(WorkshopKind.of(record), record.id))
                        }

                        JddButton(title: "删除这张票根", kind: .danger) { showDelete = true }
                            .padding(.top, 4)
                    }
                    .padding(20)
                    .padding(.bottom, 24)
                }
                .background(JddPageBackground(scheme: scheme))
            } else {
                VStack(spacing: 8) {
                    Text("这张票根已经不在珍藏册里")
                        .font(JddFont.cardTitle)
                        .foregroundColor(c.text)
                    JddButton(title: "返回", kind: .secondary) { dismiss() }
                        .frame(width: 160)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(JddPageBackground(scheme: scheme))
            }
        }
        .navigationTitle(record.map { AlbumModel.kindLabel($0.kindValue) } ?? "票根")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .confirmationDialog("删除这张票根？", isPresented: $showDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                app.tickets.delete(recordId)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
    }

}
