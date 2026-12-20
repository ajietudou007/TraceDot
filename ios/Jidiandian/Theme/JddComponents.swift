import SwiftUI
import UIKit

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
    var danger: Bool = false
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
                        .foregroundColor(danger ? c.danger : c.blue)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 8).fill(danger ? c.danger.opacity(0.12) : c.blueSoft))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(JddFont.cardTitle)
                            .foregroundColor(danger ? c.danger : c.text)
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(JddFont.caption)
                                .foregroundColor(c.text3)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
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

/// 底栏：前四项在一个液态玻璃胶囊内，工坊以独立圆形加号放在最右侧。
/// 几何与安卓一致——栏高 64、内边距 4、内容高 56、50% 胶囊；距底 = 安全区 + 12。
/// iOS 26+ 直接使用苹果原生 Liquid Glass（`glassEffect` / `GlassEffectContainer`），
/// 低版本用 `JddGlassBackdrop` 手工还原同一套双光源与折射描边。
struct JddTabBar: View {

    let items: [JddTabItem]
    let current: String
    let onSelect: (String) -> Void

    @Environment(\.colorScheme) private var scheme

    private var mainItems: [JddTabItem] { items.filter { $0.id != "studios" } }

    var body: some View {
        let c = JddPalette.of(scheme)
        HStack(spacing: 12) {
            mainBar(c)
            studioButton(c)
        }
        .padding(.horizontal, 14)
        .frame(height: 64)
    }

    // MARK: 主栏（液态玻璃胶囊）

    @ViewBuilder
    private func mainBar(_ c: JddPalette) -> some View {
        let content = GeometryReader { geo in
            let count = max(mainItems.count, 1)
            let cellW = geo.size.width / CGFloat(count)
            let selectedIndex = mainItems.firstIndex { $0.id == current }

            ZStack(alignment: .leading) {
                // 只有选中的是一级 tab 时才显示选中胶囊；选中工坊时不能落到第 0 项
                if let index = selectedIndex {
                    selectedPill(cellW: cellW, palette: c)
                        .offset(x: cellW * CGFloat(index) + 4)
                        .transition(.opacity)
                }

                HStack(spacing: 0) {
                    ForEach(mainItems) { item in
                        tabCell(item, cellW: cellW, palette: c)
                    }
                }
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.82), value: selectedIndex)
        }
        .frame(height: 56)
        .padding(4)

        if #available(iOS 26.0, *) {
            // 苹果原生 Liquid Glass：用 .clear 更通透，像系统通知气泡那样能清楚透出下方内容并带边缘折射
            GlassEffectContainer(spacing: 10) {
                content
                    .glassEffect(.clear.interactive(), in: Capsule(style: .continuous))
            }
        } else {
            content
                .background(JddGlassBackdrop(shape: Capsule(style: .continuous)))
                .jddShadow(18, scheme: scheme)
        }
    }

    /// 选中胶囊：横跨整个格子（宽度随格子），高度 50。
    @ViewBuilder
    private func selectedPill(cellW: CGFloat, palette c: JddPalette) -> some View {
        let shape = Capsule(style: .continuous)
        let w = max(cellW - 8, 0)
        if #available(iOS 26.0, *) {
            // 原生玻璃上的选中态：更淡的主色 + 顶部斜向高光，透明但能看出选中
            ZStack {
                shape.fill(c.blue.opacity(scheme == .dark ? 0.26 : 0.14))
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(scheme == .dark ? 0.18 : 0.36), location: 0.0),
                            .init(color: Color.white.opacity(0), location: 0.55)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                shape.stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.42 : 0.92),
                            c.blue.opacity(0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .frame(width: w, height: 50)
        } else {
            // 低版本回退：高通透主色 + 表面斜向高光 + 反光描边，避免厚磨砂感
            ZStack {
                shape.fill(
                    LinearGradient(
                        colors: [
                            c.blue.opacity(scheme == .dark ? 0.30 : 0.20),
                            c.blue.opacity(scheme == .dark ? 0.16 : 0.09)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                shape.fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.20 : 0.46),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.18, y: 0.0),
                        startRadius: 0,
                        endRadius: 90
                    )
                )
                shape.stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.46 : 0.92),
                            c.blue.opacity(0.26)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .frame(width: w, height: 50)
            .shadow(color: c.blue.opacity(0.16), radius: 8, y: 2)
        }
    }

    @ViewBuilder
    private func tabCell(_ item: JddTabItem, cellW: CGFloat, palette c: JddPalette) -> some View {
        let selected = item.id == current
        Button {
            onSelect(item.id)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: item.icon)
                    .font(.system(size: 19, weight: selected ? .semibold : .regular))
                    .frame(height: 22)
                Text(item.label)
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .frame(height: 13)
            }
            .foregroundColor(selected ? c.blue : c.text3)
            .frame(width: cellW, height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(JddPressScaleStyle(scale: 0.94))
    }

    // MARK: 工坊按钮

    @ViewBuilder
    private func studioButton(_ c: JddPalette) -> some View {
        let selected = current == "studios"
        Button {
            onSelect("studios")
        } label: {
            ZStack {
                // 选中态：按钮外圈出现一圈选中光环
                Circle()
                    .stroke(c.blue.opacity(selected ? 0.42 : 0), lineWidth: 3)
                    .padding(-5)
                    .scaleEffect(selected ? 1 : 0.84)
                    .opacity(selected ? 1 : 0)
                    .animation(.spring(response: 0.34, dampingFraction: 0.72), value: selected)

                studioCircle(c, selected: selected)
            }
            .frame(width: 64, height: 64)
            .contentShape(Circle())
        }
        .buttonStyle(JddPressScaleStyle())
        .accessibilityLabel("工坊")
    }

    @ViewBuilder
    private func studioCircle(_ c: JddPalette, selected: Bool) -> some View {
        let shape = Circle()
        let ring = shape
            .stroke(Color.white.opacity(selected ? 0.95 : 0), lineWidth: 2.5)
            .padding(3)

        if #available(iOS 26.0, *) {
            // 原生液态玻璃圆形按钮：.clear + 半透明主题色染色，保留通透感；选中时叠一圈反白内环
            Image(systemName: JddIcon.plus)
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 64, height: 64)
                .glassEffect(.clear.tint(c.blue.opacity(selected ? 0.92 : 0.82)).interactive(), in: shape)
                .overlay(ring)
                .shadow(color: c.blue.opacity(0.26), radius: 9, y: 4)
        } else {
            // 低版本回退：主题色液态玻璃球（通透渐变 + 顶部高光 + 底部折射亮边）
            ZStack {
                JddGlassBackdrop(shape: shape)
                shape.fill(
                    LinearGradient(
                        colors: [
                            c.blue.opacity(0.86),
                            (selected ? c.blueDeep : c.blue).opacity(0.94)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                shape.fill(
                    RadialGradient(
                        colors: [Color.white.opacity(0.58), Color.clear],
                        center: UnitPoint(x: 0.26, y: 0.12),
                        startRadius: 0,
                        endRadius: 34
                    )
                )
                shape.inset(by: 1).stroke(
                    LinearGradient(
                        colors: [Color.clear, Color.white.opacity(0.48)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.2
                )
                Image(systemName: JddIcon.plus)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(color: c.blueDeep.opacity(0.30), radius: 2, y: 1)
            }
            .frame(width: 64, height: 64)
            .overlay(ring)
            .jddShadow(16, scheme: scheme)
        }
    }
}

// MARK: - 液态玻璃

/// 底栏 / 浮层的液态玻璃底：背景模糊 + 薄白染色 + 左上主高光 + 右下补光 + 内外双描边。
/// iOS 16+ 没有原生 Liquid Glass，这里按安卓 `LiquidGlass` 的双光源与折射描边手工还原。
struct JddGlassBackdrop<S: InsettableShape>: View {
    let shape: S
    var tint: Double = 1

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            // 背景：大幅提高饱和度、微提亮，让透出的底色像透过液体被放大，而不是糊成一片灰白
            GlassBlurView(dark: dark)
                .saturation(dark ? 1.6 : 2.15)
                .brightness(dark ? 0.01 : 0.02)
                .clipShape(shape)

            // 玻璃体：极薄白雾，尽量透明
            shape.fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity((dark ? 0.05 : 0.07) * tint),
                        Color.white.opacity((dark ? 0.015 : 0.02) * tint)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // 斜向液态高光带：掠过表面的一道清晰亮带
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0), location: 0.0),
                        .init(color: .white.opacity((dark ? 0.10 : 0.22) * tint), location: 0.13),
                        .init(color: .white.opacity(0), location: 0.34)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // 左上方主高光斑（聚拢、更锐的镜面反光）
            shape.fill(
                RadialGradient(
                    colors: [
                        Color.white.opacity((dark ? 0.22 : 0.48) * tint),
                        Color.white.opacity(0)
                    ],
                    center: UnitPoint(x: 0.12, y: 0.0),
                    startRadius: 0,
                    endRadius: 110
                )
            )

            // 右下角折射环境色，带一点主色，模拟玻璃边缘色散
            shape.fill(
                RadialGradient(
                    colors: [
                        Color(hex: 0x4A9BFF).opacity((dark ? 0.10 : 0.14) * tint),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.92, y: 1.0),
                    startRadius: 0,
                    endRadius: 110
                )
            )

            // 底部内折射亮边：液体在底缘聚出的折射光
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.52),
                        .init(color: Color.white.opacity((dark ? 0.08 : 0.16) * tint), location: 0.88),
                        .init(color: Color.white.opacity((dark ? 0.14 : 0.28) * tint), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            // 外圈描边：左上锐利亮边、右下强反光，模拟玻璃厚度与折射
            shape.stroke(
                LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(dark ? 0.60 : 1.0), location: 0.0),
                        .init(color: Color.white.opacity(dark ? 0.14 : 0.42), location: 0.28),
                        .init(color: Color.white.opacity(dark ? 0.06 : 0.14), location: 0.62),
                        .init(color: Color.white.opacity(dark ? 0.42 : 0.82), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            )

            // 内圈高光细线：贴边的一道镜面
            shape.inset(by: 1.6).stroke(
                LinearGradient(
                    stops: [
                        .init(color: Color.white.opacity(dark ? 0.30 : 0.68), location: 0.0),
                        .init(color: Color.white.opacity(0), location: 0.50),
                        .init(color: Color.white.opacity(dark ? 0.10 : 0.24), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )

            // 极淡内阴影压边，给透镜一点厚度
            shape.inset(by: 0.75).stroke(
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color(hex: 0x14243D).opacity(dark ? 0.22 : 0.08)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.2
            )
        }
        .compositingGroup()
    }
}

private struct GlassBlurView: UIViewRepresentable {
    let dark: Bool

    func makeUIView(context: Context) -> UIVisualEffectView {
        let view = UIVisualEffectView(effect: nil)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {
        let style: UIBlurEffect.Style = dark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight
        uiView.effect = UIBlurEffect(style: style)
    }
}

/// 按压缩放反馈（安卓 `JddPressScale`）。
struct JddPressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.93

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: JddMotion.press), value: configuration.isPressed)
    }
}

// MARK: - 特殊称号徽章

/// 云端特殊称号：founder=创始用户，tester=测试达人（对齐安卓 ProfileBadges.SpecialTitleBadge）。
/// 图标取自随包资源 `AppResources/badges/ic_badge_*.png`；未知称号退回文字胶囊。
struct JddTitleBadge: View {
    let badge: String
    var height: CGFloat = 24
    @Environment(\.colorScheme) private var scheme

    private static var imageCache: [String: UIImage] = [:]

    private var label: String {
        switch badge {
        case "founder": return "创始用户"
        case "tester": return "测试达人"
        default: return badge
        }
    }

    private var known: Bool { badge == "founder" || badge == "tester" }

    private static func loadImage(_ name: String) -> UIImage? {
        if let hit = imageCache[name] { return hit }
        let file = "ic_badge_\(name)"
        var candidates: [URL] = []
        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("AppResources/badges/\(file).png"))
            candidates.append(res.appendingPathComponent("badges/\(file).png"))
        }
        if let url = Bundle.main.url(forResource: file, withExtension: "png") {
            candidates.append(url)
        }
        for url in candidates {
            if let img = UIImage(contentsOfFile: url.path) {
                imageCache[name] = img
                return img
            }
        }
        return nil
    }

    var body: some View {
        if known, let img = Self.loadImage(badge) {
            Image(uiImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(height: height)
                .accessibilityLabel(label)
        } else {
            let c = JddPalette.of(scheme)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(c.orangeDeep)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(c.orange.opacity(0.14)))
        }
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

/// 整数千分位（原型 toLocaleString）。格式化器复用，避免列表/频密刷新时反复创建。
private let fmtIntFormatter: NumberFormatter = {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.numberStyle = .decimal
    f.maximumFractionDigits = 0
    return f
}()

func fmtInt(_ v: Double) -> String {
    fmtIntFormatter.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v.rounded()))"
}
