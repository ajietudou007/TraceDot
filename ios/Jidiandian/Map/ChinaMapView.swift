import SwiftUI
import UIKit

/// 底图墨色：浅色冷蓝渐变 + 海岸线；深色压到低饱和冷灰蓝。
/// 与安卓 `MapBaseRenderer` 的取值一致。
enum MapInk {
    static let landTop = Color(hex: 0xE1EDFC)
    static let landMid = Color(hex: 0xD6E5F8)
    static let landBottom = Color(hex: 0xCADCF2)
    static let landStroke = Color(hex: 0x608AAF, alpha: 0.72)
    static let islFill = Color(hex: 0xCBDEF4)
    static let islStroke = Color(hex: 0x608AAF, alpha: 0.70)
    static let jdStroke = Color(hex: 0x2E7FF2, alpha: 0.60)

    static let darkTop = Color(hex: 0x1E2B3A)
    static let darkMid = Color(hex: 0x1B2735)
    static let darkBottom = Color(hex: 0x172230)
    static let darkStroke = Color(hex: 0x3A5170)
    static let darkIslFill = Color(hex: 0x1E2C3D)
    static let darkIslStroke = Color(hex: 0x3A5170)
    static let darkJdStroke = Color(hex: 0x4B8FE6)
}

/// 地图平面：底图 + 城市钉点。不套卡片、不画城市连线，只让轮廓铺满宽度。
struct ChinaMapView: View {

    let stats: MapStats
    @Binding var selected: String
    var full: Bool = false
    /// 全屏横屏用：按可用高度等比放大（对齐安卓 `JddMapPlane(fillHeight = true)`）。
    var fillHeight: Bool = false
    /// 导出图片用：不做钉点入场动画，直接定格绘制。
    var skipIntro: Bool = false

    @Environment(\.colorScheme) private var scheme
    @State private var entered = false
    @State private var animatePins = false

    /// 底部留 12% 给最南端钉点的光晕与选中胶囊。
    private static let spare: CGFloat = 1.12
    static var aspect: CGFloat { ChinaMap.mapW / (ChinaMap.mapH * spare) }

    private var introKey: Int {
        stats.pins.reduce(into: 17) { acc, pin in
            acc = acc &* 31 &+ pin.name.hashValue &+ pin.count &* 7
        }
    }

    var body: some View {
        let homeName = stats.pins.max(by: { $0.count < $1.count })?.name
        Group {
            if fillHeight {
                GeometryReader { geo in
                    // 高度优先：容器宽度 = 可用高度 × 地图宽高比（含底部 12% 余量）
                    let targetW = geo.size.height / Self.spare * (ChinaMap.mapW / ChinaMap.mapH)
                    let w = min(geo.size.width, targetW)
                    let planeH = w * ChinaMap.mapH / ChinaMap.mapW
                    plane(w: w, planeH: planeH, homeName: homeName)
                        .frame(width: w, height: planeH, alignment: .topLeading)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                }
            } else {
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height / Self.spare
                    let planeH = min(h, w * ChinaMap.mapH / ChinaMap.mapW)
                    plane(w: w, planeH: planeH, homeName: homeName)
                }
                .aspectRatio(Self.aspect, contentMode: .fit)
            }
        }
        .onAppear {
            guard !entered else { return }
            if MapIntroMemory.played && MapIntroMemory.key == introKey {
                // 切回地图页不重播钉点入场动画（与安卓 MapIntroMemory 一致），避免切换卡顿
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { entered = true }
            } else {
                MapIntroMemory.played = true
                MapIntroMemory.key = introKey
                animatePins = true
                entered = true
            }
        }
    }

    private func plane(w: CGFloat, planeH: CGFloat, homeName: String?) -> some View {
        ZStack(alignment: .topLeading) {
            ChinaLandCanvas(full: full)
                .frame(width: w, height: planeH)

            ForEach(stats.pins.indices, id: \.self) { index in
                let pin = stats.pins[index]
                // 用 offset 定位而不是 position：钉点的出现动画只缩放/淡入自身，
                // 不会被布局变化带偏（之前 position 参与动画时钉点会从左上角飞下来）
                MapPinView(
                    pin: pin,
                    selected: pin.name == selected,
                    home: pin.name == homeName,
                    full: full,
                    index: index,
                    entered: skipIntro || entered,
                    animate: animatePins && !skipIntro,
                    onTap: { selected = pin.name }
                )
                .offset(
                    x: w * (pin.x - ChinaMap.mapX) / ChinaMap.mapW - 17,
                    y: planeH * (pin.y - ChinaMap.mapY) / ChinaMap.mapH - 17
                )
            }
        }
        .frame(width: w, height: planeH, alignment: .topLeading)
    }
}

private enum MapIntroMemory {
    static var played = false
    static var key = 0
}

/// 陆地底图：随包预渲染好的 PNG（由 1 万多顶点的 map-land.svg 离线烘焙而来，已消除省界回描毛刺）。
/// 运行时只解码位图，不再解析 50 万字符 SVG，也不再重画复杂路径（对齐安卓 `MapBaseRenderer.baseImage`）。
enum ChinaLandImage {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(dark: Bool, full: Bool) -> UIImage? {
        let key = dark ? "dark" : "light"
        if let hit = cache.object(forKey: key as NSString) { return hit }
        let name = dark ? "map-land-dark" : "map-land-light"
        var candidates: [URL] = []
        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("AppResources/\(name).png"))
            candidates.append(res.appendingPathComponent("\(name).png"))
        }
        if let url = Bundle.main.url(forResource: name, withExtension: "png") {
            candidates.append(url)
        }
        for url in candidates {
            if let img = UIImage(contentsOfFile: url.path) {
                cache.setObject(img, forKey: key as NSString)
                return img
            }
        }
        return nil
    }

    static func warmUp() {
        DispatchQueue.global(qos: .utility).async {
            _ = image(dark: false, full: false)
            _ = image(dark: true, full: false)
        }
    }
}

/// 只画陆地的底图：直接复用预渲染位图，外侧加一圈柔和投影。
private struct ChinaLandCanvas: View {
    let full: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        Group {
            if let img = ChinaLandImage.image(dark: dark, full: full) {
                Image(uiImage: img)
                    .resizable()
                    .interpolation(.high)
                    .shadow(
                        color: dark ? Color(hex: 0x6E93C4, alpha: 0.18) : Color(hex: 0x2E7FF2, alpha: 0.20),
                        radius: 3.2,
                        x: 0,
                        y: 2.2
                    )
            } else {
                Color.clear
            }
        }
        .allowsHitTesting(false)
    }
}

/// 单颗钉点：主场橙、其余蓝，白色描边；只有选中的城市挂牌。
private struct MapPinView: View {
    let pin: MapPin
    let selected: Bool
    let home: Bool
    let full: Bool
    let index: Int
    let entered: Bool
    let animate: Bool
    let onTap: () -> Void

    @Environment(\.colorScheme) private var scheme
    /// 0 → 1 的入场进度：从自身位置由小到大冒出来，不涉及位移。
    @State private var progress: CGFloat = 0

    private var accent: Color { home ? Color(hex: 0xF26A21) : JddPalette.of(scheme).blue }

    private var dotSize: CGFloat {
        let base: CGFloat = home ? 11 : (pin.level == 0 ? 7 : 8)
        return base + (full ? 1 : 0) + (selected ? 1.5 : 0)
    }

    private var glow: CGFloat { home ? 58 : 34 }

    var body: some View {
        ZStack {
            if pin.level > 0 {
                Circle()
                    .fill(RadialGradient(
                        colors: [accent.opacity(home ? 0.42 : 0.30), accent.opacity(0)],
                        center: .center,
                        startRadius: 0,
                        endRadius: glow / 2
                    ))
                    .frame(width: glow, height: glow)
            }

            if pin.level == 0 {
                Circle()
                    .fill(scheme == .dark ? JddPalette.of(scheme).surface3 : .white)
                    .overlay(Circle().stroke(JddPalette.of(scheme).line3, lineWidth: 1.3))
                    .frame(width: dotSize, height: dotSize)
            } else {
                Circle()
                    .fill(accent)
                    .overlay(Circle().stroke(.white, lineWidth: home ? 2.4 : 1.8))
                    .frame(width: dotSize, height: dotSize)
                if selected {
                    Circle()
                        .stroke(accent.opacity(0.35), lineWidth: 1)
                        .frame(width: dotSize + 10, height: dotSize + 10)
                }
            }

            if selected {
                Text(pin.name)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(scheme == .dark ? JddPalette.of(scheme).text : Color(hex: 0x1D3A63))
                    .shadow(color: scheme == .dark ? Color(hex: 0x0E141D) : .white, radius: 3)
                    .fixedSize()
                    .offset(y: -15)
            }
        }
        // 命中区固定 34×34，与安卓一致：钉点本身很小，点按区域不能跟着缩
        .frame(width: 34, height: 34)
        // 只对自身做缩放 + 淡入（Animatable modifier 不触碰外部定位）
        .modifier(PinPopIn(progress: progress))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .onAppear {
            if entered {
                progress = 1
            }
        }
        .onChange(of: entered) { value in
            guard value else { return }
            if animate {
                // 就从各自在地图上的位置一个一个弹出来
                withAnimation(.spring(response: 0.42, dampingFraction: 0.62).delay(Double(index) * 0.045)) {
                    progress = 1
                }
            } else {
                progress = 1
            }
        }
    }
}

/// 钉点「冒出来」动画：从中心由小到大弹出 + 快速淡入。
private struct PinPopIn: ViewModifier, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(0.25 + 0.75 * progress)
            .opacity(Double(min(1, progress * 1.6)))
    }
}

/// 南海诸岛附图：右下角小卡，图下居中标注。
struct NanhaiInset: View {
    var width: CGFloat = 50
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        let dark = scheme == .dark
        let isl = Path(ChinaMap.paths.nanhaiIsl)
        let jd = Path(ChinaMap.paths.nanhaiJd)

        VStack(spacing: 0) {
            Canvas { ctx, size in
                guard size.width > 1 else { return }
                var g = ctx
                g.scaleBy(x: size.width / ChinaMap.nanhaiW, y: size.height / ChinaMap.nanhaiH)
                g.stroke(isl, with: .color(dark ? MapInk.darkIslStroke : MapInk.islStroke),
                         style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                g.fill(isl, with: .color(dark ? MapInk.darkIslFill : MapInk.islFill))
                g.stroke(jd, with: .color(dark ? MapInk.darkJdStroke : MapInk.jdStroke), lineWidth: 2.4)
            }
            .aspectRatio(ChinaMap.nanhaiW / ChinaMap.nanhaiH, contentMode: .fit)

            Text("南海诸岛")
                .font(.system(size: 10, weight: .semibold))
                .kerning(0.8)
                .foregroundColor(c.text2)
                .padding(.top, 1)
                .padding(.bottom, 1)
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: 6).fill(c.surface.opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(c.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .jddShadow(2, scheme: scheme)
    }
}
