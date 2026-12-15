import SwiftUI

// MARK: - 图标

/// 语义图标名 → SF Symbols。安卓端是 Lucide 线性图标，这里取同义的 SF Symbols。
enum JddIcon {
    static let map = "map"
    static let calendar = "calendar"
    static let ticket = "ticket"
    static let user = "person"
    static let plus = "plus"
    static let train = "tram.fill"
    static let plane = "airplane"
    static let bus = "bus.fill"
    static let film = "film"
    static let sparkles = "sparkles"
    static let trophy = "trophy"
    static let distance = "ruler"
    static let chart = "chart.bar"
    static let mail = "envelope"
    static let cloud = "icloud"
    static let settings = "gearshape"
    static let expand = "arrow.up.left.and.arrow.down.right"
    static let chevronRight = "chevron.right"
    static let chevronLeft = "chevron.left"
    static let chevronDown = "chevron.down"
    static let download = "square.and.arrow.down"
    static let trash = "trash"
    static let scan = "viewfinder"
    static let edit = "square.and.pencil"
    static let megaphone = "megaphone"
    static let check = "checkmark"
    static let close = "xmark"
}

// MARK: - 卡片

private struct JddCardModifier: ViewModifier {
    let radius: CGFloat
    let elevated: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let c = JddPalette.of(scheme)
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(c.card))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(c.line2, lineWidth: 1)
            )
            .jddShadow(elevated ? 6 : 2, scheme: scheme)
    }
}

extension View {
    /// 页面内的卡片：纸白底（深色走 surface2）、细描边、极淡投影。
    func jddCard(radius: CGFloat = JddRadius.r4, elevated: Bool = false) -> some View {
        modifier(JddCardModifier(radius: radius, elevated: elevated))
    }
}

// MARK: - 分区标题

/// 原型 `.sec-head`：橙色竖条 + 17/600 标题。
struct JddSectionHead: View {
    let title: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 2)
                .fill(c.orange)
                .frame(width: 3, height: 13)
            Text(title)
                .font(JddFont.sectionTitle)
                .kerning(1)
                .foregroundColor(c.text)
        }
    }
}

// MARK: - 按钮

/// 圆形图标按钮：38pt，surface 底 + 细描边。
struct JddIconButton: View {
    let icon: String
    let desc: String
    var tint: Color? = nil
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(tint ?? c.text2)
                .frame(width: 38, height: 38)
                .background(Circle().fill(c.surface))
                .overlay(Circle().stroke(c.line2, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(desc)
    }
}

enum JddButtonKind {
    case primary, secondary, danger
}

/// 主按钮：48 高、12 圆角，主色实底反白字。
struct JddButton: View {
    let title: String
    var icon: String? = nil
    var kind: JddButtonKind = .primary
    var enabled: Bool = true
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: { if enabled { action() } }) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                }
                Text(title)
                    .font(JddFont.button)
                    .kerning(0.96)
            }
            .foregroundColor(foreground(c))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: JddRadius.r3, style: .continuous).fill(background(c)))
            .overlay(
                RoundedRectangle(cornerRadius: JddRadius.r3, style: .continuous)
                    .stroke(kind == .secondary ? c.line : Color.clear, lineWidth: 1)
            )
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func background(_ c: JddPalette) -> Color {
        switch kind {
        case .primary: return c.blue
        case .secondary: return c.surface
        case .danger: return c.dangerSoft
        }
    }

    private func foreground(_ c: JddPalette) -> Color {
        switch kind {
        case .primary: return .white
        case .secondary: return c.text
        case .danger: return c.danger
        }
    }
}

// MARK: - 我的：分组与行

/// 设置类分组：小标题 + 一张卡里的若干行。
struct JddGroup<Content: View>: View {
    let title: String
    let en: String
    let content: () -> Content

    @Environment(\.colorScheme) private var scheme

    init(title: String, en: String = "", @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.en = en
        self.content = content
    }

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title)
                    .font(JddFont.groupTitle)
                    .kerning(0.72)
                    .foregroundColor(c.text2)
                if !en.isEmpty {
                    Text(en)
                        .font(JddFont.eyebrow)
                        .kerning(1.6)
                        .foregroundColor(c.text3)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .background(RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous).fill(c.card))
            .overlay(
                RoundedRectangle(cornerRadius: JddRadius.r4, style: .continuous)
                    .stroke(c.line2, lineWidth: 1)
            )
        }
    }
}

/// 分组内的一行：图标 + 标题 + 副标题 + 右侧箭头（可带未读角标）。
struct JddGroupRow: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var badge: Int = 0
    var divider: Bool = true
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var pressed = false

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(c.blue)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 8).fill(c.blueSoft))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(JddFont.cardTitle)
                            .foregroundColor(c.text)
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 8)

                    if badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(c.orange))
                    }

                    Image(systemName: JddIcon.chevronRight)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(c.text3)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 56)

                if divider {
                    Rectangle()
                        .fill(c.line2)
                        .frame(height: 1)
                        .padding(.leading, 52)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(pressed ? c.surface2 : Color.clear)
    }
}

// MARK: - 液态玻璃底栏

struct JddTabItem: Identifiable {
    let id: String
    let label: String
    let icon: String
}

/// 底栏：前四项在液态玻璃胶囊内，工坊以独立圆形加号放在最右侧。
/// 几何与安卓一致——栏高 64、内边距 4、内容高 56、50% 胶囊；距底 = 安全区 + 12。
struct JddTabBar: View {

    let items: [JddTabItem]
    let current: String
    let onSelect: (String) -> Void

    @Environment(\.colorScheme) private var scheme
    @Namespace private var indicator

    private var mainItems: [JddTabItem] { items.filter { $0.id != "studios" } }

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 12) {
            GeometryReader { geo in
                let count = max(mainItems.count, 1)
                let cellW = geo.size.width / CGFloat(count)
                let index = max(mainItems.firstIndex { $0.id == current } ?? 0, 0)

                ZStack(alignment: .leading) {
                    // 选中胶囊：横跨整个格子（宽度随格子），高度 52 → 真正的横向胶囊
                    Capsule()
                        .fill(c.blueSoft.opacity(0.55))
                        .overlay(Capsule().stroke(c.blue.opacity(0.16), lineWidth: 1))
                        .frame(width: max(cellW - 6, 0), height: 52)
                        .offset(x: cellW * CGFloat(index) + 3)
                        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: index)

                    HStack(spacing: 0) {
                        ForEach(mainItems) { item in
                            tabCell(item, cellW: cellW, palette: c)
                        }
                    }
                }
            }
            .frame(height: 56)
            .padding(4)
            .background(
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.28), lineWidth: 1))
            .jddShadow(16, scheme: scheme)

            // 工坊：主题色实心圆 + 反白加号
            Button {
                onSelect("studios")
            } label: {
                Image(systemName: JddIcon.plus)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(.white)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(current == "studios" ? c.blueDeep : c.blue))
                    .overlay(
                        Circle().stroke(.white.opacity(current == "studios" ? 0.9 : 0), lineWidth: 2)
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("工坊")
            .jddShadow(16, scheme: scheme)
        }
        .padding(.horizontal, 14)
        .frame(height: 64)
    }

    @ViewBuilder
    private func tabCell(_ item: JddTabItem, cellW: CGFloat, palette c: JddPalette) -> some View {
        let selected = item.id == current
        Button {
            onSelect(item.id)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: item.icon)
                    .font(.system(size: 19, weight: .regular))
                    .frame(height: 22)
                Text(item.label)
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .frame(height: 13)
            }
            .foregroundColor(selected ? c.blue : c.text3)
            .frame(width: cellW, height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 常用小件

/// 小号胶囊（原型 `.chip.sm`）：25 高、r13、10sp。
struct JddChip: View {
    let text: String
    var active: Bool = false
    var action: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        Button(action: action) {
            Text(text)
                .font(JddFont.caption)
                .kerning(0.4)
                .foregroundColor(active ? .white : c.text2)
                .padding(.horizontal, 10)
                .frame(height: 25)
                .background(Capsule().fill(active ? c.blue : c.bg))
                .overlay(Capsule().stroke(active ? Color.clear : c.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// 页头：大标题 + 一行副题。
struct JddPageHeader: View {
    let title: String
    let subtitle: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(JddFont.pageTitle)
                .foregroundColor(c.text)
            Text(subtitle)
                .font(JddFont.body)
                .foregroundColor(c.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 整数千分位（原型 toLocaleString）。
func fmtInt(_ v: Double) -> String {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.numberStyle = .decimal
    f.maximumFractionDigits = 0
    return f.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v.rounded()))"
}
