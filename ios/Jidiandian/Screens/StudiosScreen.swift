import SwiftUI

/// S08 工坊索引：页头 + 状态行 + 四张索引卡（左色条、标题、字段胶囊、右侧图标）。
struct StudiosScreen: View {

    let onOpen: (WorkshopKind) -> Void
    let onOpenPlate: () -> Void

    @Environment(\.colorScheme) private var scheme

    private struct Studio: Identifiable {
        var id: String { kind?.rawValue ?? "plate" }
        let kind: WorkshopKind?
        var title: String { kind?.title ?? "列车水牌制作" }
        let desc: String
        let color: UInt32
        let icon: String
        let chips: [String]
    }

    private let studios: [Studio] = [
        Studio(kind: .rail, desc: "车次、席别、票价与检票信息，按 12306 票面排版。",
               color: 0xFF1A4FA6, icon: JddIcon.train, chips: ["高铁票", "普速票", "电子客票"]),
        Studio(kind: .flight, desc: "航班、舱位、登机口，保留撕口与行李联。",
               color: 0xFF2E7FF2, icon: JddIcon.plane, chips: ["登机牌", "行李票"]),
        Studio(kind: .transit, desc: "公交、地铁、出租、客运、船票五种票面。",
               color: 0xFF505A6A, icon: JddIcon.bus, chips: ["地铁", "公交", "客运"]),
        Studio(kind: .venue, desc: "电影、景区、演唱会，三种票面可换。",
               color: 0xFFFE7030, icon: JddIcon.film, chips: ["电影票", "景区票", "演唱会"]),
        Studio(kind: nil, desc: "等级配色、站名拼音、车次信息，六套水牌模板高清导出。",
               color: 0xFFB23A2E, icon: "photo", chips: ["车厢水牌", "电子水牌", "高清导出"]),
    ]

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    JddPageHeader(title: "工坊", subtitle: "把一张票据，做成可以收藏的样子")
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 16)

                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).fill(c.blue).frame(width: 5, height: 5)
                    Text("5 个工坊已就绪 · 票面与列车水牌实时渲染")
                        .font(JddFont.caption)
                        .kerning(1.2)
                        .foregroundColor(c.text3)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)

                ForEach(studios) { studio in
                    studioCard(studio)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 10)
                }

                Text("字段取自老版本各工坊录入页 · 存入后进入珍藏册与账本")
                    .font(JddFont.caption)
                    .kerning(0.8)
                    .foregroundColor(c.text3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 26)
                    .padding(.top, 4)
            }
            .padding(.bottom, JddSpace.contentBottom)
        }
        .scrollIndicators(.hidden)
        .background(JddPageBackground(scheme: scheme))
    }
    private func studioCard(_ studio: Studio) -> some View {
        let c = JddPalette.of(scheme)
        let accent = Color(hex: studio.color)
        return Button {
            if let kind = studio.kind {
                onOpen(kind)
            } else {
                onOpenPlate()
            }
        } label: {
            HStack(alignment: .top, spacing: 0) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent.opacity(0.9))
                    .frame(width: 3)
                    .padding(.vertical, 14)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(studio.title)
                                .font(JddFont.sectionTitle)
                                .kerning(0.7)
                                .foregroundColor(c.text)
                            Text(studio.desc)
                                .font(JddFont.bodySm)
                                .foregroundColor(c.text2)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 10)
                        Image(systemName: studio.icon)
                            .font(.system(size: 18))
                            .foregroundColor(accent)
                            .frame(width: 42, height: 42)
                            .background(RoundedRectangle(cornerRadius: 13).fill(c.surface))
                            .overlay(RoundedRectangle(cornerRadius: 13).stroke(c.line, lineWidth: 1))
                    }

                    HStack(spacing: 5) {
                        ForEach(studio.chips, id: \.self) { chip in
                            Text(chip)
                                .font(JddFont.caption)
                                .kerning(0.6)
                                .foregroundColor(c.text3)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(c.line, lineWidth: 1))
                        }
                    }
                    .padding(.top, 12)
                }
                .padding(.leading, 15)
                .padding(.trailing, 16)
                .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.bg))
            .overlay(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).stroke(c.line, lineWidth: 1))
            .jddShadow(2, scheme: scheme)
        }
        .buttonStyle(.plain)
    }
}
