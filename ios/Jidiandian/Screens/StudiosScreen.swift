import SwiftUI

/// S08 工坊索引：页头 + 状态行 + 四张索引卡（左色条、标题、字段胶囊、右侧图标）。
struct StudiosScreen: View {

    let onOpen: (WorkshopKind) -> Void

    @Environment(\.colorScheme) private var scheme

    private struct Studio: Identifiable {
        var id: WorkshopKind { kind }
        let kind: WorkshopKind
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
    ]

    var body: some View {
        let c = JddPalette.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    JddPageHeader(title: "工坊", subtitle: "把一张票据，做成可以收藏的样子")
                    JddIconButton(icon: JddIcon.scan, desc: "扫描票面", tint: c.blue) {}
                        .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 16)

                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).fill(c.blue).frame(width: 5, height: 5)
                    Text("4 个工坊已就绪 · 票面渲染在下一批次接入")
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
            onOpen(studio.kind)
        } label: {
            HStack(alignment: .top, spacing: 0) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent.opacity(0.9))
                    .frame(width: 3)
                    .padding(.vertical, 14)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(studio.kind.title)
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

/// 工坊页尚未实现：这里给出明确的边界说明，不用假表单骗点击。
struct WorkshopPlaceholderView: View {
    let kind: WorkshopKind
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 14) {
            Text(kind.title)
                .font(JddFont.pageTitle)
                .foregroundColor(c.text)

            Text("录入表单（车次 / 席别 / 票价 / 检票口 …）与票面出图都依赖 5.5 的 canvas 渲染器；本批次先把 iOS 工程的骨架、数据层与五个主页面跑通，工坊在下一批次用 WKWebView 载入同一套 JS 渲染器接入。")
                .font(JddFont.body)
                .foregroundColor(c.text2)

            VStack(alignment: .leading, spacing: 8) {
                bullet("记录字段已就绪", "TicketRecord 与安卓 Room 实体逐字段对齐，保存后珍藏册 / 地图 / 账本立即生效。")
                bullet("票面渲染待接入", "十种票面复用 5.5 的 bpass / ticket / transit / venue 四套渲染器。")
                bullet("示例票根待接入", "样例 40 张会随渲染器一起进入珍藏册。")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: JddRadius.r4).fill(c.card))
            .overlay(RoundedRectangle(cornerRadius: JddRadius.r4).stroke(c.line2, lineWidth: 1))

            JddButton(title: "返回工坊", kind: .secondary) { dismiss() }
                .padding(.top, 6)

            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(JddPageBackground(scheme: scheme))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func bullet(_ title: String, _ body: String) -> some View {
        let c = JddPalette.of(scheme)
        return VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(JddFont.cardTitle)
                .foregroundColor(c.text)
            Text(body)
                .font(JddFont.caption)
                .foregroundColor(c.text3)
        }
    }
}
