import SwiftUI

/// 票根详情：5.5 的只读信息分组 + 删除。
/// 票面出图（canvas 渲染器）在工坊批次接入，这里先给一张纸面摘要。
struct TicketDetailView: View {

    let recordId: String

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var showDelete = false

    private var record: TicketRecord? { app.tickets.record(id: recordId) }

    var body: some View {
        let c = JddPalette.of(scheme)
        Group {
            if let record {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        paperSummary(record)

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(AlbumModel.detailRows(record).enumerated()), id: \.offset) { index, row in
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
                                if index != AlbumModel.detailRows(record).count - 1 {
                                    Rectangle().fill(c.line2).frame(height: 1).padding(.leading, 14)
                                }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
                        .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous)
                            .stroke(c.line2, lineWidth: 1))

                        Text("票面重绘与编辑在工坊批次接入（复用 5.5 的 canvas 渲染器）。")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)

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

    /// 纸面摘要：与票根行同一套纸墨，只是放大成一张卡。
    private func paperSummary(_ record: TicketRecord) -> some View {
        let dark = scheme == .dark
        let c = JddPalette.of(scheme)
        let ink = dark ? c.text : Color(hex: 0x132F58)
        let weak = dark ? c.text3 : Color(hex: 0x66748A)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(AlbumModel.kindLabel(record.kindValue))
                    .font(.system(size: 10, weight: .semibold))
                    .kerning(1.2)
                    .foregroundColor(skinColor(record.kindValue))
                Spacer()
                Text(record.date ?? "日期未知")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundColor(weak)
            }
            .padding(.bottom, 12)

            Text(AlbumModel.titleOf(record))
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(ink)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(AlbumModel.subtitle(record))
                .font(JddFont.caption)
                .foregroundColor(weak)
                .padding(.top, 6)

            HStack(alignment: .bottom) {
                Text(AlbumModel.priceText(record.price))
                    .font(.system(size: 24, weight: .semibold).monospacedDigit())
                    .foregroundColor(ink)
                Spacer()
                Text(record.km.map { "\(Int($0)) km" } ?? "—")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundColor(weak)
            }
            .padding(.top, 16)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(dark ? c.surface2 : Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(dark ? c.line2 : Color(hex: 0x132F58, alpha: 0.16), lineWidth: 1))
        .jddShadow(6, scheme: scheme)
    }
}
