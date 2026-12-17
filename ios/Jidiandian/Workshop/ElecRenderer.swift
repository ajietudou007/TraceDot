import UIKit
import CoreText

/// 电子水牌（车头点阵屏）渲染器，几何比例与安卓 ElecRenderer.kt 一致
enum ElecRenderer {

    private static let fonts = ElecFonts()

    private static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> UIColor {
        UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a / 255)
    }

    static func v(_ f: [String: String], _ k: String, _ d: String) -> String {
        let t = (f[k] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? d : t
    }

    static func num(_ f: [String: String], _ k: String, _ d: CGFloat) -> CGFloat {
        if let x = Double((f[k] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)), x > 0 {
            return CGFloat(x)
        }
        return d
    }

    static func bgUIColor(_ tplId: String) -> UIColor {
        switch tplId {
        case "afz": return plateColor(0xFF031019)
        case "crh2a": return plateColor(0xFF050605)
        case "crh3c": return plateColor(0xFF080503)
        default: return plateColor(0xFF041220)
        }
    }

    /// 渲染一帧；timeMs 为动画时间，staticMode=true 时用于静帧（完整居中显示站名）。
    /// - Parameter scale: 相对 1200 宽的输出比例（1 = 原尺寸，0.5 = 600 宽）
    static func render(tplId: String, fields f: [String: String], timeMs: Int64, staticMode: Bool, scale: CGFloat = 1) -> UIImage {
        let t = ElecCatalog.templates.first { $0.id == tplId } ?? ElecCatalog.templates[0]
        let W = CGFloat(t.w)
        let H = CGFloat(t.h)
        let factor = max(0.05, scale)
        let outW = max(2, Int((W * factor).rounded()))
        let outH = max(2, Int((H * factor).rounded()))
        let outSize = CGSize(width: outW, height: outH)
        let actualF = CGFloat(outW) / W

        let styleId = t.id
        let warm = styleId == "crh2a" || styleId == "crh3c"
        let bg: UIColor
        let ink: UIColor
        let sub: UIColor
        switch styleId {
        case "afz":
            bg = plateColor(0xFF031019); ink = plateColor(0xFF3FD4F2); sub = plateColor(0xFFBFEFFF)
        case "crh2a":
            bg = plateColor(0xFF050605); ink = plateColor(0xFFE89434); sub = plateColor(0xFF3EC95A)
        case "crh3c":
            bg = plateColor(0xFF080503); ink = plateColor(0xFFE9A942); sub = plateColor(0xFFEAB35E)
        default:
            bg = plateColor(0xFF041220); ink = plateColor(0xFF3FD4F2); sub = plateColor(0xFF9FE9FB)
        }

        // 暖色屏：先画离屏层，再采样成圆点阵
        var layerImage: UIImage?
        if warm {
            let lf = UIGraphicsImageRendererFormat()
            lf.scale = 1
            lf.opaque = false
            layerImage = UIGraphicsImageRenderer(size: outSize, format: lf).image { rctx in
                let ctx = rctx.cgContext
                ctx.scaleBy(x: actualF, y: actualF)
                let st = ElecDrawState(scale: scale, styleId: styleId)
                paintBoard(ctx, W: W, H: H, tplId: styleId, f: f, ms: timeMs, staticMode: staticMode,
                           sceneW: W, sceneH: H, bg: bg, ink: ink, sub: sub, isLayer: true, st: st)
            }
        }

        let mf = UIGraphicsImageRendererFormat()
        mf.scale = 1
        mf.opaque = true
        return UIGraphicsImageRenderer(size: outSize, format: mf).image { rctx in
            let ctx = rctx.cgContext
            ctx.scaleBy(x: actualF, y: actualF)
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
            ctx.setFillColor(bg.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

            if !warm {
                let st = ElecDrawState(scale: scale, styleId: styleId)
                paintBoard(ctx, W: W, H: H, tplId: styleId, f: f, ms: timeMs, staticMode: staticMode,
                           sceneW: W, sceneH: H, bg: bg, ink: ink, sub: sub, isLayer: false, st: st)
            } else if let layer = layerImage {
                flushDots(ctx: ctx, outW: outW, outH: outH, layer: layer, styleId: styleId, factor: actualF)
            }

            // CRH3C 车头图标
            if styleId == "crh3c", let icon = ElecAssets.carIcon {
                let icW = W * 0.149
                let icH = icW * (83.0 / 144.0)
                let ix = W * 0.389
                let iy = H * 0.377 - icH * 0.5
                ctx.saveGState()
                ctx.interpolationQuality = .none
                icon.draw(in: CGRect(x: ix, y: iy, width: icW, height: icH))
                ctx.restoreGState()
            }

            // 边框
            let framed = (f["frame"] ?? "1") != "0"
            if framed {
                ctx.setStrokeColor((warm ? rgba(220, 160, 70, 71) : rgba(110, 215, 242, 71)).cgColor)
                ctx.setLineWidth(2)
                ctx.stroke(CGRect(x: 6, y: 6, width: W - 12, height: H - 12))
            }
        }
    }

    // MARK: - 主绘制

    private static func paintBoard(
        _ ctx: CGContext, W: CGFloat, H: CGFloat, tplId styleId: String, f: [String: String],
        ms: Int64, staticMode: Bool, sceneW: CGFloat, sceneH: CGFloat,
        bg: UIColor, ink: UIColor, sub: UIColor, isLayer: Bool, st: ElecDrawState
    ) {
        let no = v(f, "no", "G1")
        let car = v(f, "car", "1")
        let sa = v(f, "seatA", "1")
        let sb = v(f, "seatB", "10")
        let tm = v(f, "time", "12:25")
        let cn = v(f, "cn", "北京南站—上海虹桥站")
        let en = v(f, "en", "Beijingnan Station—Shanghaihongqiao Station")
        let cnDur = num(f, "cnDur", 10) * 1000
        let enDur = num(f, "enDur", 10) * 1000
        let sc = !staticMode && (f["scroll"] ?? "1") != "0"

        let total = cnDur + enDur
        var ph = total > 0 ? CGFloat(ms).truncatingRemainder(dividingBy: total) : 0
        if ph < 0 { ph += total }
        let inCn = ph < cnDur
        let txt = inCn ? cn : en
        let phaseMs = inCn ? ph : (ph - cnDur)

        func text(_ s: String, _ x: CGFloat, _ baseline: CGFloat) {
            st.draw(ctx, s, x: x, baseline: baseline, strokePass: isLayer && styleId != "crh2a")
        }

        func fitSize(_ s: String, _ size: Int, _ maxW: CGFloat) -> Int {
            st.setText(CGFloat(size), 700, .white, .left)
            let w = st.measure(s)
            if w > maxW { return max(1, Int((CGFloat(size) * maxW / w).rounded(.down))) }
            return size
        }

        func marq(_ s: String, _ baseSize: Int, _ cx: CGFloat, _ baseline: CGFloat, _ color: UIColor,
                  _ maxW: CGFloat, _ clipX: CGFloat?) {
            var size = baseSize
            st.setText(CGFloat(size), 500, color, .left)
            var tw = st.measure(s)
            var x: CGFloat = 0
            var moving = sc
            if staticMode {
                moving = false
                if tw > maxW {
                    let avail = clipX != nil ? max(40, W - clipX! - H * 0.04) : maxW
                    size = max(10, Int((CGFloat(baseSize) * avail / tw).rounded(.down)))
                    st.setText(CGFloat(size), 500, color, .left)
                    tw = st.measure(s)
                }
                x = clipX != nil ? clipX! + max(0, (W - clipX! - tw) / 2) : cx - tw / 2
            } else if !sc {
                if tw <= maxW { x = cx - tw / 2 } else { moving = true }
            }
            if moving {
                let d = max(300, inCn ? cnDur : enDur)
                let pp = phaseMs / d
                x = W - pp * (W + tw)
            }
            if let clip = clipX {
                ctx.saveGState()
                ctx.clip(to: CGRect(x: clip, y: 0, width: W - clip, height: H))
            }
            text(s, x, baseline)
            if clipX != nil { ctx.restoreGState() }
        }

        // 背景已在外部填充，这里只画内容（层绘制时透明背景）

        if styleId == "bfz" {
            drawGradientsBFZ(ctx, W, H)
            drawShapesBFZ(ctx, W, H)

            st.setText(H * 0.34, 700, ink, .left)
            text(no, W * 0.305, H * 0.50)

            let seat1 = sa + "排 ↔ " + sb + "排"
            let sS1 = fitSize(seat1, Int((H * 0.26).rounded()), W * 0.40)
            st.setText(CGFloat(sS1), 700, plateColor(0xFFA8ECFB), .right)
            text(seat1, W * 0.975, H * 0.495)

            ctx.setStrokeColor(rgba(95, 215, 245, 140).cgColor)
            ctx.setLineWidth(H * 0.008)
            ctx.move(to: CGPoint(x: W * 0.355, y: H * 0.625))
            ctx.addLine(to: CGPoint(x: W * 0.995, y: H * 0.625))
            ctx.strokePath()

            let cx = W * 0.135
            let cy = H * 0.47
            let r = H * 0.345
            let noEdge = W * 0.305 + H * 0.01
            marq(txt, Int((H * 0.27).rounded()), W * 0.665, H * 0.895, ink, W * 0.60, noEdge)

            let rot = Double(ms) / 2600.0 * Double.pi * 2.0
            func arc(_ radius: CGFloat, _ lw: CGFloat, _ color: UIColor, _ start: Double, _ sweep: Double) {
                ctx.saveGState()
                ctx.setStrokeColor(color.cgColor)
                ctx.setLineWidth(lw)
                ctx.setLineCap(.round)
                let path = UIBezierPath(arcCenter: CGPoint(x: cx, y: cy), radius: radius,
                                        startAngle: CGFloat(start), endAngle: CGFloat(start + sweep), clockwise: true)
                ctx.addPath(path.cgPath)
                ctx.strokePath()
                ctx.restoreGState()
            }
            arc(r, H * 0.035, rgba(88, 222, 250, 230), rot, 3.62)
            arc(r, H * 0.035, rgba(238, 252, 255, 242), rot + 3.74, 6.10 - 3.74)
            arc(r - H * 0.075, H * 0.013, rgba(150, 238, 255, 140), rot * -1.45 + 0.50, 2.75 - 0.50)
            arc(r - H * 0.075, H * 0.013, rgba(150, 238, 255, 102), rot * -1.45 + 3.30, 5.10 - 3.30)
            arc(r - H * 0.135, H * 0.009, rgba(190, 246, 255, 77), rot * 1.20 + 2.10, 5.55 - 2.10)

            st.setText(H * 0.50, 700, plateColor(0xFF3FD8F7), .center)
            text(car, cx, cy + H * 0.145)
        }

        if styleId == "afz" {
            drawGradientAFZ(ctx, W, H)

            st.setText(H * 0.29, 700, ink, .left)
            text(no, W * 0.335, H * 0.38)

            let seat2 = sa + "排 ↔ " + sb + "排"
            let sS2 = fitSize(seat2, Int((H * 0.28).rounded()), W * 0.42)
            st.setText(CGFloat(sS2), 700, plateColor(0xFFC6F0FF), .right)
            text(seat2, W * 0.975, H * 0.385)

            let noEdge2 = W * 0.335 + H * 0.01
            let t2 = txt.replacingOccurrences(of: "[—–-]+", with: " >>>> ", options: .regularExpression)
            marq(t2, Int((H * 0.33).rounded()), W * 0.635, H * 0.89, ink, W * 0.64, noEdge2)

            st.setText(H * 0.52, 600, ink, .left)
            text(car, W * 0.085, H * 0.73)
        }

        if styleId == "crh2a" {
            // 径向柔光
            let center = CGPoint(x: W * 0.5, y: H * 0.5)
            let colors = [rgba(60, 48, 16, 56).cgColor, rgba(0, 0, 0, 0).cgColor] as CFArray
            let locs: [CGFloat] = [0, 1]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locs) {
                ctx.saveGState()
                ctx.clip(to: CGRect(x: 0, y: 0, width: W, height: H))
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: W * 0.65, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                ctx.restoreGState()
            }

            let nSize = fitSize(no, Int((H * 0.34).rounded()), W * 0.40)
            st.setText(CGFloat(nSize), 300, sub, .left)
            let nw = st.measure(no)
            text(no, W * 0.50 - nw / 2, H * 0.36)

            marq(txt, Int((H * 0.48).rounded()), W * 0.48, H * 0.84, ink, W * 0.86, nil)
        }

        if styleId == "crh3c" {
            st.setText(H * 0.24, 400, ink, .left)
            text(no, W * 0.012, H * 0.27)

            st.setText(H * 0.24, 400, sub, .right)
            text(tm, W * 0.985, H * 0.265)

            st.setText(H * 0.18, 400, ink, .left)
            text(car, W * 0.569, H * 0.485)

            marq(txt, Int((H * 0.30).rounded()), W * 0.50, H * 0.88, ink, W * 0.96, nil)
        }
    }

    // MARK: - 渐变

    private static func fillLinear(_ ctx: CGContext, rect: CGRect, start: CGPoint, end: CGPoint, colors: [CGColor], locs: [CGFloat]) {
        guard let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locs) else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawLinearGradient(grad, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    private static func fillRadial(_ ctx: CGContext, rect: CGRect, center: CGPoint, radius: CGFloat, colors: [CGColor], locs: [CGFloat]) {
        guard let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locs) else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    private static func drawGradientsBFZ(_ ctx: CGContext, _ W: CGFloat, _ H: CGFloat) {
        let rect = CGRect(x: 0, y: 0, width: W, height: H)
        fillRadial(ctx, rect: rect, center: CGPoint(x: W * 0.68, y: H * 0.33), radius: W * 0.82,
                   colors: [rgba(34, 102, 166, 140).cgColor, rgba(16, 54, 94, 89).cgColor, rgba(3, 14, 26, 0).cgColor],
                   locs: [0, 0.5, 1])
        fillLinear(ctx, rect: rect, start: CGPoint(x: 0, y: H), end: CGPoint(x: W * 0.40, y: 0),
                   colors: [rgba(2, 9, 16, 140).cgColor, rgba(2, 9, 16, 0).cgColor], locs: [0, 1])
    }

    private static func drawShapesBFZ(_ ctx: CGContext, _ W: CGFloat, _ H: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(rgba(150, 225, 255, 51).cgColor)
        ctx.setLineWidth(1.8)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let p1 = UIBezierPath()
        p1.move(to: CGPoint(x: W * 0.18, y: H * 1.04))
        p1.addLine(to: CGPoint(x: W * 0.74, y: H * 0.50))
        p1.addLine(to: CGPoint(x: W * 1.02, y: H * 0.62))
        ctx.addPath(p1.cgPath)
        ctx.strokePath()
        let p2 = UIBezierPath()
        p2.move(to: CGPoint(x: W * 0.55, y: H * 1.04))
        p2.addLine(to: CGPoint(x: W * 0.88, y: H * 0.26))
        p2.addLine(to: CGPoint(x: W * 1.02, y: H * 0.10))
        ctx.addPath(p2.cgPath)
        ctx.strokePath()

        ctx.setFillColor(rgba(88, 168, 232, 23).cgColor)
        let p3 = UIBezierPath()
        p3.move(to: CGPoint(x: W * 0.18, y: H * 1.04))
        p3.addLine(to: CGPoint(x: W * 0.74, y: H * 0.50))
        p3.addLine(to: CGPoint(x: W * 0.88, y: H * 0.26))
        p3.addLine(to: CGPoint(x: W * 0.55, y: H * 1.04))
        p3.close()
        ctx.addPath(p3.cgPath)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private static func drawGradientAFZ(_ ctx: CGContext, _ W: CGFloat, _ H: CGFloat) {
        let rect = CGRect(x: 0, y: 0, width: W, height: H)
        fillLinear(ctx, rect: rect, start: CGPoint(x: 0, y: 0), end: CGPoint(x: W, y: H),
                   colors: [rgba(10, 34, 52, 89).cgColor, rgba(5, 18, 28, 31).cgColor, rgba(2, 8, 12, 0).cgColor],
                   locs: [0, 0.65, 1])
    }

    // MARK: - 点阵采样

    private static func flushDots(ctx: CGContext, outW: Int, outH: Int, layer: UIImage, styleId: String, factor: CGFloat) {
        guard let cg = layer.cgImage else { return }
        var pixels = [UInt8](repeating: 0, count: outW * outH * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let pctx = CGContext(
            data: &pixels, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: outW * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return }
        // 离屏层 UIImage 为 UIKit 方向；用 UIKit 上下文重绘一遍拿到正向 RGBA
        UIGraphicsPushContext(pctx)
        pctx.translateBy(x: 0, y: CGFloat(outH))
        pctx.scaleBy(x: 1, y: -1)
        layer.draw(in: CGRect(x: 0, y: 0, width: outW, height: outH))
        UIGraphicsPopContext()

        let basePitch = styleId == "crh2a" ? 10.0 : 8.0
        let cell = max(3, Int((basePitch * factor).rounded()))
        let dr = max(1.2, CGFloat(cell) * 0.40) / factor
        let stp = cell > 8 ? 3 : 2
        let gw = outW / cell
        let gh = outH / cell
        var groups: [UInt32: [CGFloat]] = [:]
        for gy in 0..<gh {
            let y0 = gy * cell
            for gx in 0..<gw {
                let x0 = gx * cell
                var mx: UInt32 = 0
                var col: UInt32 = 0
                var yy = y0
                while yy < y0 + cell {
                    var xx = x0
                    while xx < x0 + cell {
                        if yy < outH && xx < outW {
                            let idx = (yy * outW + xx) * 4
                            let al = UInt32(pixels[idx + 3])
                            if al > mx {
                                mx = al
                                let r = UInt32(pixels[idx]) << 16
                                let g = UInt32(pixels[idx + 1]) << 8
                                let b = UInt32(pixels[idx + 2])
                                col = 0xFF000000 | r | g | b
                            }
                        }
                        xx += stp
                    }
                    yy += stp
                }
                if mx < 215 { continue }
                var arr = groups[col] ?? []
                arr.append(CGFloat(x0) + CGFloat(cell) * 0.5)
                arr.append(CGFloat(y0) + CGFloat(cell) * 0.5)
                groups[col] = arr
            }
        }
        var i = 0
        for (c, pts) in groups {
            let color = plateColor(c)
            ctx.setFillColor(color.cgColor)
            while i < pts.count {
                let cx = pts[i] / factor
                let cy = pts[i + 1] / factor
                ctx.fillEllipse(in: CGRect(x: cx - dr, y: cy - dr, width: dr * 2, height: dr * 2))
                i += 2
            }
            i = 0
        }
    }
}

// MARK: - 字体与素材

final class ElecFonts {
    private var names: [Int: String] = [:]

    init() {
        for w in [400, 500, 700] {
            guard let url = PlateResources.url("plate/fonts/notosans_sc_\(w).otf"),
                  let provider = CGDataProvider(url: url as CFURL),
                  let cg = CGFont(provider) else { continue }
            var err: Unmanaged<CFError>?
            CTFontManagerRegisterGraphicsFont(cg, &err)
            if let name = cg.postScriptName as String? { names[w] = name }
        }
    }

    func font(weight: Int, size: CGFloat) -> UIFont {
        let bucket: Int
        if weight >= 600 { bucket = 700 } else if weight >= 500 { bucket = 500 } else { bucket = 400 }
        if let n = names[bucket], let f = UIFont(name: n, size: size) { return f }
        return UIFont.systemFont(ofSize: size, weight: bucket >= 600 ? .bold : (bucket >= 500 ? .medium : .regular))
    }
}

enum ElecAssets {
    private static let icon: UIImage? = {
        guard let url = PlateResources.url("plate/ed-crh3c-car.png") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }()
    static var carIcon: UIImage? { icon }
}

/// 每帧绘制状态（文本字体/颜色/对齐）
final class ElecDrawState {
    let scale: CGFloat
    let styleId: String
    private var font: UIFont
    private var color: UIColor = .white
    private var align: NSTextAlignment = .left

    init(scale: CGFloat, styleId: String) {
        self.scale = scale
        self.styleId = styleId
        self.font = ElecRenderer.font(weight: 400, size: 20)
    }

    func setText(_ size: CGFloat, _ weight: Int, _ color: UIColor, _ align: NSTextAlignment) {
        // 字号按输出比例缩放：调用方传入的是设计像素（基于 1200 宽设计稿）
        self.font = ElecRenderer.font(weight: weight, size: size)
        self.color = color
        self.align = align
    }

    func measure(_ s: String) -> CGFloat {
        if s.isEmpty { return 0 }
        return (s as NSString).size(withAttributes: [.font: font]).width
    }

    func draw(_ ctx: CGContext, _ s: String, x: CGFloat, baseline: CGFloat, strokePass: Bool) {
        if s.isEmpty { return }
        let w = measure(s)
        var dx = x
        switch align {
        case .center: dx = x - w / 2
        case .right: dx = x - w
        default: break
        }
        let topY = baseline - font.ascender
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        if strokePass {
            let sw = font.pointSize * 0.03
            attrs[.strokeWidth] = (sw / max(font.pointSize, 1)) * 100
            attrs[.strokeColor] = color
            (s as NSString).draw(at: CGPoint(x: dx, y: topY), withAttributes: attrs)
            attrs.removeValue(forKey: .strokeWidth)
            attrs.removeValue(forKey: .strokeColor)
        }
        (s as NSString).draw(at: CGPoint(x: dx, y: topY), withAttributes: attrs)
    }
}

private extension ElecRenderer {
    static func font(weight: Int, size: CGFloat) -> UIFont {
        ElecFontsHolder.shared.font(weight: weight, size: size)
    }
}

enum ElecFontsHolder {
    static let shared = ElecFonts()
}
