import SwiftUI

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

    @Environment(\.colorScheme) private var scheme

    /// 底部留 12% 给最南端钉点的光晕与选中胶囊。
    private static let spare: CGFloat = 1.12
    static var aspect: CGFloat { ChinaMap.mapW / (ChinaMap.mapH * spare) }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height / Self.spare
            let planeH = min(h, w * ChinaMap.mapH / ChinaMap.mapW)
            ZStack(alignment: .topLeading) {
                ChinaLandCanvas(full: full)
                    .frame(width: w, height: planeH)

                ForEach(Array(stats.pins.enumerated()), id: \.element.id) { index, pin in
                    MapPinView(
                        pin: pin,
                        selected: pin.name == selected,
                        home: pin.name == stats.pins.max(by: { $0.count < $1.count })?.name,
                        full: full,
                        index: index,
                        onTap: { selected = pin.name }
                    )
                    .position(
                        x: w * (pin.x - ChinaMap.mapX) / ChinaMap.mapW,
                        y: planeH * (pin.y - ChinaMap.mapY) / ChinaMap.mapH
                    )
                }
            }
            .frame(width: w, height: planeH, alignment: .topLeading)
        }
        .aspectRatio(Self.aspect, contentMode: .fit)
    }
}

/// 只画陆地的画布：轮廓投影 → 渐变填充 → 海岸线描边。
private struct ChinaLandCanvas: View {
    let full: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let land = ChinaMap.paths.land
        let dark = scheme == .dark
        Canvas { ctx, size in
            guard size.width > 1, size.height > 1 else { return }
            var c = ctx
            c.scaleBy(x: size.width / ChinaMap.mapW, y: size.height / ChinaMap.mapH)

            // 沿轮廓外侧的投影：陆地不透明，投影只会从图形外侧透出来
            c.drawLayer { layer in
                layer.addFilter(.blur(radius: 9))
                layer.translateBy(x: 0, y: 6)
                layer.fill(land, with: .color(dark
                    ? Color(hex: 0x6E93C4, alpha: 0.18)
                    : Color(hex: 0x2E7FF2, alpha: 0.20)))
            }

            c.fill(land, with: .linearGradient(
                Gradient(colors: dark
                    ? [MapInk.darkTop, MapInk.darkMid, MapInk.darkBottom]
                    : [MapInk.landTop, MapInk.landMid, MapInk.landBottom]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: ChinaMap.mapH)
            ))
            c.stroke(land, with: .color(dark ? MapInk.darkStroke : MapInk.landStroke),
                     lineWidth: full ? 1.9 : 2.1)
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
    let onTap: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var appeared = false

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
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .scaleEffect(appeared ? 1 : 0.6)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            guard !appeared else { return }
            let delay = Double(index) * 0.055
            withAnimation(.easeOut(duration: 0.5).delay(delay)) { appeared = true }
        }
    }
}

/// 南海诸岛附图：右下角小卡，图下居中标注。
struct NanhaiInset: View {
    var width: CGFloat = 50
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = JddPalette.of(scheme)
        let dark = scheme == .dark
        let isl = ChinaMap.paths.nanhaiIsl
        let jd = ChinaMap.paths.nanhaiJd

        VStack(spacing: 0) {
            Canvas { ctx, size in
                guard size.width > 1 else { return }
                var g = ctx
                g.scaleBy(x: size.width / ChinaMap.nanhaiW, y: size.height / ChinaMap.nanhaiH)
                g.fill(isl, with: .color(dark ? MapInk.darkIslFill : MapInk.islFill))
                g.stroke(isl, with: .color(dark ? MapInk.darkIslStroke : MapInk.islStroke), lineWidth: 1.2)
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
