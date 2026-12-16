import SwiftUI

// MARK: - 颜色工具

extension Color {
    /// 0xRRGGBB 形式的十六进制色值，与安卓 `Color(0xFFxxxxxx)` 一一对应。
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

// MARK: - 色板

/// 与 `JddTokens.kt` 的 LightPalette / DarkPalette 对齐。
/// 深色模式只反外壳、不反票面：`paper` 在两套色板里都是纯白。
struct JddPalette {
    let isDark: Bool

    let bg: Color
    let surface: Color
    let surface2: Color
    let surface3: Color
    let paper: Color
    /// 深墨蓝：浅色下用于票面 / 计划标题，深色下抬成浅字。
    let navy: Color

    let text: Color
    let text2: Color
    let text3: Color

    let line: Color
    let line2: Color
    let line3: Color

    var blue: Color
    var blueDeep: Color
    var blueSoft: Color

    let orange: Color
    let orangeDeep: Color
    let orangeSoft: Color

    let ok: Color
    let warn: Color
    let danger: Color
    let dangerSoft: Color

    let heat0: Color
    let heat1: Color
    let heat2: Color
    let heat3: Color
    let heat4: Color

    let chart1: Color
    let chart2: Color
    let chart3: Color

    /// 页面内的卡片底：浅色沿用纸白，深色落到 surface2，避免纯白卡在暗场里压过正文。
    var card: Color { isDark ? surface2 : paper }

    static let light = JddPalette(
        isDark: false,
        bg: Color(hex: 0xFFFFFF),
        surface: Color(hex: 0xFAFBFD),
        surface2: Color(hex: 0xF4F6FA),
        surface3: Color(hex: 0xEDF1F6),
        paper: Color(hex: 0xFFFFFF),
        navy: Color(hex: 0x132F58),
        text: Color(hex: 0x14243D),
        text2: Color(hex: 0x4E5F7A),
        text3: Color(hex: 0x66748A),
        line: Color(hex: 0x132F58, alpha: 0.16),
        line2: Color(hex: 0x132F58, alpha: 0.08),
        line3: Color(hex: 0x132F58, alpha: 0.28),
        blue: Color(hex: 0x2E7FF2),
        blueDeep: Color(hex: 0x1E66D0),
        blueSoft: Color(hex: 0xE9F1FE),
        orange: Color(hex: 0xFE7030),
        orangeDeep: Color(hex: 0xD8551C),
        orangeSoft: Color(hex: 0xFFF0E7),
        ok: Color(hex: 0x147A52),
        warn: Color(hex: 0x9A6200),
        danger: Color(hex: 0xA63B2E),
        dangerSoft: Color(hex: 0xF7E9E5),
        heat0: Color(hex: 0xE9EEF4),
        heat1: Color(hex: 0xFBDCC8),
        heat2: Color(hex: 0xFBAF86),
        heat3: Color(hex: 0xF87F46),
        heat4: Color(hex: 0xE8551C),
        chart1: Color(hex: 0x2E7FF2),
        chart2: Color(hex: 0xA9C8F6),
        chart3: Color(hex: 0xD7E6FB)
    )

    static let dark = JddPalette(
        isDark: true,
        bg: Color(hex: 0x0E141D),
        surface: Color(hex: 0x151D28),
        surface2: Color(hex: 0x1C2634),
        surface3: Color(hex: 0x243040),
        paper: Color(hex: 0xFFFFFF),
        navy: Color(hex: 0xE8EEF7),
        text: Color(hex: 0xE4EBF5),
        text2: Color(hex: 0xC6D2E2),
        text3: Color(hex: 0xA9B7CB),
        line: Color(hex: 0xFFFFFF, alpha: 0.16),
        line2: Color(hex: 0xFFFFFF, alpha: 0.08),
        line3: Color(hex: 0xFFFFFF, alpha: 0.28),
        blue: Color(hex: 0x6AA5F8),
        blueDeep: Color(hex: 0x4A8FF0),
        blueSoft: Color(hex: 0x1B2C44),
        orange: Color(hex: 0xFF8A55),
        orangeDeep: Color(hex: 0xE26B33),
        orangeSoft: Color(hex: 0x35251C),
        ok: Color(hex: 0x5BC796),
        warn: Color(hex: 0xE0AE5A),
        danger: Color(hex: 0xE88C7D),
        dangerSoft: Color(hex: 0x331E1A),
        heat0: Color(hex: 0x243040),
        heat1: Color(hex: 0x4A3428),
        heat2: Color(hex: 0x7A4A2E),
        heat3: Color(hex: 0xB25F33),
        heat4: Color(hex: 0xE8551C),
        chart1: Color(hex: 0x4A8FF0),
        chart2: Color(hex: 0x2F5C96),
        chart3: Color(hex: 0x22395C)
    )

    static func of(_ scheme: ColorScheme) -> JddPalette {
        let base: JddPalette = scheme == .dark ? .dark : .light
        guard let seed = JddColorSeed.seed(for: JddRuntime.colorMode) else { return base }
        var p = base
        let dark = scheme == .dark
        // 与安卓 jddSeedScheme 同口径推导主色槽：浅色 primary = seed，深色抬亮 42%
        let primary = dark ? JddColorSeed.mix(seed, 0xFFFFFF, 0.42) : seed
        p.blue = Color(hex: primary)
        p.blueDeep = Color(hex: dark ? JddColorSeed.mix(seed, 0xFFFFFF, 0.30) : JddColorSeed.mix(seed, 0x000000, 0.16))
        p.blueSoft = Color(hex: dark ? JddColorSeed.mix(seed, 0x000000, 0.55) : JddColorSeed.mix(seed, 0xFFFFFF, 0.80))
        return p
    }
}

/// 运行时外观状态：由 AppSettings 写入，供调色板与字号即时读取。
enum JddRuntime {
    static var colorMode: String = "dynamic"
    static var fontScale: Double = 1.0
}

/// 主题色种子（与安卓 `JddColorOptions` 一一对应）。
enum JddColorSeed {
    static let options: [(key: String, label: String, seed: UInt32?)] = [
        ("dynamic", "系统", nil),
        ("blue", "蓝", 0x2E6FD6),
        ("teal", "青", 0x1F9AA8),
        ("green", "绿", 0x2E9E6B),
        ("purple", "紫", 0x7A5AF8),
        ("pink", "粉", 0xD6456F),
        ("orange", "橙", 0xE07A2F)
    ]

    static func seed(for key: String) -> UInt32? {
        options.first { $0.key == key }?.seed
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        let ar = Double((a >> 16) & 0xFF), ag = Double((a >> 8) & 0xFF), ab = Double(a & 0xFF)
        let br = Double((b >> 16) & 0xFF), bg = Double((b >> 8) & 0xFF), bb = Double(b & 0xFF)
        let r = UInt32((ar + (br - ar) * t).rounded())
        let g = UInt32((ag + (bg - ag) * t).rounded())
        let bl = UInt32((ab + (bb - ab) * t).rounded())
        return (r << 16) | (g << 8) | bl
    }
}

// MARK: - 字号

/// 与安卓 `JddType` 同一套语义：标题一律 600，正文与辅助一律 400。
enum JddFont {
    /// 全局字号倍率（由「界面与显示 → 字体大小」90/100/112/124% 写入）。
    static var scale: CGFloat { CGFloat(JddRuntime.fontScale) }

    /// 一级页标题：24 / Medium（M3 headlineSmall 尺度）。
    static var pageTitle: Font { .system(size: 24 * scale, weight: .medium) }
    /// 二级页标题 / 分区标题：17 / 600。
    static var sectionTitle: Font { .system(size: 17 * scale, weight: .semibold) }
    static var detailTitle: Font { .system(size: 17 * scale, weight: .semibold) }
    /// 卡标题 / 行标题：14 / 600。
    static var cardTitle: Font { .system(size: 14 * scale, weight: .semibold) }
    /// 分组小标题：12 / 600，字距 .06em。
    static var groupTitle: Font { .system(size: 12 * scale, weight: .semibold) }
    /// 分组右侧小注：10 / 600，字距 .16em。
    static var eyebrow: Font { .system(size: 10 * scale, weight: .semibold) }
    /// 正文：14 / 400；小正文：12 / 400；辅助：10 / 400。
    static var body: Font { .system(size: 14 * scale) }
    static var bodySm: Font { .system(size: 12 * scale) }
    static var caption: Font { .system(size: 10 * scale) }
    /// 数值：17 / 600。
    static var value: Font { .system(size: 17 * scale, weight: .semibold) }
    /// 按钮文字：12 / 600，字距 .08em。
    static var button: Font { .system(size: 12 * scale, weight: .semibold) }

    // 旧名保留，供早期文件直接引用
    static var display: Font { .system(size: 26 * scale, weight: .semibold) }
    static var title: Font { .system(size: 17 * scale, weight: .semibold) }
    static var row: Font { .system(size: 14 * scale, weight: .semibold) }
    static var bodySemi: Font { .system(size: 14 * scale, weight: .semibold) }
    static var micro: Font { .system(size: 10 * scale, weight: .semibold) }
    static var statNumber: Font { .system(size: 26 * scale, weight: .semibold) }
}

// MARK: - 尺度

enum JddSpace {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24
    static let s7: CGFloat = 32

    /// 行程地图 / 详情页统一的左右页边距。
    static let pageH: CGFloat = 20
    /// 内容底部留白：避开悬浮底栏。
    static let contentBottom: CGFloat = 112
}

enum JddRadius {
    static let r1: CGFloat = 4
    static let r2: CGFloat = 8
    static let r3: CGFloat = 12
    static let r4: CGFloat = 16
    static let r5: CGFloat = 24
}

enum JddMotion {
    static let press: Double = 0.09
    static let state: Double = 0.14
    static let move: Double = 0.20
    static let enter: Double = 0.32
}

// MARK: - 阴影

extension View {
    /// 与安卓 ElevTint 对齐：色相固定 rgba(20,36,61)，只改透明度。
    func jddShadow(_ radius: CGFloat, scheme: ColorScheme) -> some View {
        let alpha = scheme == .dark ? 0.55 : 0.08
        return shadow(
            color: Color(hex: 0x14243D, alpha: alpha),
            radius: radius,
            x: 0,
            y: max(1, radius * 0.45)
        )
    }
}

// MARK: - 页面背景（底色 + 弥散光）

struct JddPageBackground: View {
    let scheme: ColorScheme

    var body: some View {
        let c = JddPalette.of(scheme)
        ZStack {
            c.bg
            if scheme == .dark {
                RadialGradient(
                    colors: [Color(hex: 0x5E9EFF, alpha: 0.16), .clear],
                    center: UnitPoint(x: 0.85, y: 0.05),
                    startRadius: 8,
                    endRadius: 320
                )
                RadialGradient(
                    colors: [Color(hex: 0xFF9E66, alpha: 0.08), .clear],
                    center: UnitPoint(x: 0.1, y: 0.95),
                    startRadius: 8,
                    endRadius: 300
                )
            } else {
                RadialGradient(
                    colors: [Color(hex: 0x5E9EFF, alpha: 0.30), .clear],
                    center: UnitPoint(x: 0.85, y: 0.04),
                    startRadius: 8,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [Color(hex: 0xFF9E66, alpha: 0.18), .clear],
                    center: UnitPoint(x: 0.05, y: 0.92),
                    startRadius: 8,
                    endRadius: 300
                )
                RadialGradient(
                    colors: [Color(hex: 0x72C4E8, alpha: 0.14), .clear],
                    center: UnitPoint(x: 0.95, y: 0.72),
                    startRadius: 8,
                    endRadius: 260
                )
            }
        }
        .ignoresSafeArea()
    }
}
