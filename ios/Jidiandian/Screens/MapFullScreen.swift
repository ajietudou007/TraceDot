import SwiftUI

/// 全屏地图：只有地图与一条数据栏，左上是返回，底部是图例。
struct MapFullScreen: View {

    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var selected = ""

    private var stats: MapStats { MapStatsBuilder.build(app.records) }

    var body: some View {
        let c = JddPalette.of(scheme)
        let s = stats
        ZStack {
            JddPageBackground(scheme: scheme).ignoresSafeArea()

            VStack(spacing: 0) {
                // 顶栏
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: JddIcon.chevronLeft)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(c.text)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(c.surface.opacity(0.9)))
                            .overlay(Circle().stroke(c.line2, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("退出全屏")

                    VStack(alignment: .leading, spacing: 2) {
                        Text("行程地图")
                            .font(JddFont.sectionTitle)
                            .foregroundColor(c.text)
                        Text(s.hasAny ? "\(s.visited) 座城市 · \(s.total) 张票根" : "还没有票根")
                            .font(JddFont.caption)
                            .foregroundColor(c.text3)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer(minLength: 0)

                ChinaMapView(stats: s, selected: $selected, full: true)
                    .padding(.horizontal, 4)

                Spacer(minLength: 0)

                // 数据栏
                HStack(spacing: 0) {
                    dataCell("总里程", fmtInt(s.km), "km", c: c)
                    divider(c)
                    dataCell("到访城市", "\(s.visited)", "座", c: c)
                    divider(c)
                    dataCell("票根", "\(s.total)", "张", c: c)
                }
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.card))
                .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))
                .jddShadow(6, scheme: scheme)
                .padding(.horizontal, 16)

                // 图例
                HStack(spacing: 14) {
                    legendDot(.white, stroke: c.line3, label: "未到访")
                    legendDot(Color(hex: 0x2E7FF2), stroke: .white, label: "到过 1–2")
                    legendDot(Color(hex: 0xE0552A), stroke: .white, label: "常来 3–4")
                    legendDot(Color(hex: 0xF26A21), stroke: .white, label: "主场 5+")
                }
                .padding(.top, 10)
                .padding(.bottom, 18)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if selected.isEmpty {
                selected = s.pins.max(by: { $0.count < $1.count })?.name ?? ""
            }
        }
    }

    private func dataCell(_ label: String, _ value: String, _ unit: String, c: JddPalette) -> some View {
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 2) {
                Text(value)
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .foregroundColor(c.text)
                Text(unit)
                    .font(.system(size: 9))
                    .foregroundColor(c.text3)
                    .padding(.bottom, 1)
            }
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(c.text3)
        }
        .frame(maxWidth: .infinity)
    }

    private func divider(_ c: JddPalette) -> some View {
        Rectangle().fill(c.line2).frame(width: 1, height: 26)
    }

    private func legendDot(_ fill: Color, stroke: Color, label: String) -> some View {
        let c = JddPalette.of(scheme)
        return HStack(spacing: 5) {
            Circle()
                .fill(fill)
                .overlay(Circle().stroke(stroke, lineWidth: 1.4))
                .frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(c.text2)
        }
    }
}
