import UIKit
import CoreText

/// 列车水牌 · 原生渲染器（几何比例与安卓 PlateRenderer.kt 一致）
/// 设计坐标：宽固定 1000，高按模板比例（5 / 5.5 / 5.18 / 5.2）。
enum PlateFontKind {
    case csj, zhj, times, arial
}

final class PlateFonts {
    static let shared = PlateFonts()
    private var names: [String: String] = [:]
    private var descriptors: [String: UIFont] = [:]

    private init() {
        register(.csj, "hycsj.ttf")
        register(.zhj, "hyzhj.ttf")
        register(.times, "times_roman.ttf")
        register(.arial, "arialbd.ttf")
    }

    private func file(of kind: PlateFontKind) -> String {
        switch kind {
        case .csj: return "hycsj.ttf"
        case .zhj: return "hyzhj.ttf"
        case .times: return "times_roman.ttf"
        case .arial: return "arialbd.ttf"
        }
    }

    private func register(_ kind: PlateFontKind, _ file: String) {
        guard let url = PlateResources.url("plate/fonts/\(file)"),
              let provider = CGDataProvider(url: url as CFURL),
              let cg = CGFont(provider) else { return }
        var err: Unmanaged<CFError>?
        CTFontManagerRegisterGraphicsFont(cg, &err)
        if let name = cg.postScriptName as String? {
            names[self.file(of: kind)] = name
        }
    }

    func font(_ kind: PlateFontKind, size: CGFloat) -> UIFont {
        let f = file(of: kind)
        let key = "\(f)-\(size)"
        if let hit = descriptors[key] { return hit }
        let font: UIFont
        if let name = names[f], let custom = UIFont(name: name, size: size) {
            font = custom
        } else {
            let weight: UIFont.Weight = (kind == .arial) ? .bold : .regular
            font = UIFont.systemFont(ofSize: size, weight: weight)
        }
        descriptors[key] = font
        return font
    }
}

enum PlateAlign {
    case left, center, right
}

final class PlateRenderContext {
    let ctx: CGContext
    let W: CGFloat = 1000
    let phColor = UIColor(red: 22 / 255, green: 34 / 255, blue: 52 / 255, alpha: 0.30)
    let black = UIColor.black
    let white = UIColor.white
    private var logoImage: UIImage?

    init(ctx: CGContext) {
        self.ctx = ctx
        if let url = PlateResources.url("plate/logo.png") {
            logoImage = UIImage(contentsOfFile: url.path)
        }
    }

    func font(_ kind: PlateFontKind, _ px: CGFloat) -> UIFont {
        PlateFonts.shared.font(kind, size: px)
    }

    func measureW(_ text: String, _ px: CGFloat, _ kind: PlateFontKind) -> CGFloat {
        if text.isEmpty { return 0 }
        let f = font(kind, px)
        return (text as NSString).size(withAttributes: [.font: f]).width
    }

    private func drawString(_ text: String, x: CGFloat, topY: CGFloat, font: UIFont, color: UIColor, strokeWidth: CGFloat? = nil) {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        if let sw = strokeWidth {
            // 正数 = 只描边；数值为字号的百分比
            attrs[.strokeWidth] = (sw / max(font.pointSize, 1)) * 100
            attrs[.strokeColor] = color
        }
        (text as NSString).draw(at: CGPoint(x: x, y: topY), withAttributes: attrs)
    }

    /// 与安卓 fitDraw 同口径：按宽度自适应缩小，支持 fakeBold
    func fitDraw(
        _ text: String, x: CGFloat, y: CGFloat, px: CGFloat, kind: PlateFontKind,
        color: UIColor, align: PlateAlign = .center,
        maxW: CGFloat = .greatestFiniteMagnitude, maxScale: CGFloat = 1,
        minScale: CGFloat = 0.28, fakeBold: Bool = false
    ) {
        if text.isEmpty { return }
        let f = font(kind, px)
        let mw = max((text as NSString).size(withAttributes: [.font: f]).width, 1)
        var s = min(maxScale, maxW / mw)
        if !s.isFinite || s <= 0 { s = maxScale }
        if s < minScale { s = minScale }
        let half = (f.ascender + f.descender) / 2
        let topY = y + half - f.ascender
        ctx.saveGState()
        ctx.translateBy(x: x, y: 0)
        ctx.scaleBy(x: s, y: 1)
        let dx: CGFloat
        switch align {
        case .left: dx = 0
        case .center: dx = -mw / 2
        case .right: dx = -mw
        }
        if fakeBold {
            drawString(text, x: dx, topY: topY, font: f, color: color, strokeWidth: max(0.6, px * 0.028))
        }
        drawString(text, x: dx, topY: topY, font: f, color: color)
        ctx.restoreGState()
    }

    func drawStation(
        _ value: String, _ placeholder: String, x: CGFloat, y: CGFloat, px: CGFloat,
        align: PlateAlign = .center, maxW: CGFloat, maxScale: CGFloat = 1
    ) {
        let isBlank = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let text = isBlank ? placeholder : value
        if text.isEmpty { return }
        fitDraw(text, x: x, y: y, px: px, kind: .csj, color: isBlank ? phColor : black,
                align: align, maxW: maxW, maxScale: maxScale, minScale: 0.22)
    }

    func drawStrip(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, bg: UIColor, text: String, px: CGFloat, padX: CGFloat) {
        if w <= 1 || h <= 1 { return }
        ctx.setFillColor(bg.cgColor)
        ctx.fill(CGRect(x: x, y: y, width: w, height: h))
        if !text.isEmpty {
            fitDraw(text, x: x + w / 2, y: y + h / 2 + h * 0.01, px: px, kind: .times, color: white,
                    align: .center, maxW: max(4, w - padX * 2), maxScale: 1, minScale: 0.3)
        }
    }

    func drawLogo(x: CGFloat, y: CGFloat, size: CGFloat) {
        guard let img = logoImage else { return }
        img.draw(in: CGRect(x: x, y: y, width: size, height: size))
    }

    func fillRect(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, color: UIColor) {
        ctx.setFillColor(color.cgColor)
        ctx.fill(CGRect(x: x, y: y, width: w, height: h))
    }
}

enum PlateRenderer {
    static let W: CGFloat = 1000

    static func dimsOf(_ key: String, _ d: [String: String]) -> (base: CGFloat, h: CGFloat) {
        let tpl = PlateCatalog.templates.first { $0.key == key } ?? PlateCatalog.templates[0]
        let base = W / tpl.aspect
        var h = base
        if key == "t3" && d.pflag("exMode") { h = base + 0.14 * base }
        if key == "t4" && d.pflag("exMode") { h = base + 0.23 * base }
        return (base, h)
    }

    static func render(key: String, d: [String: String], outWidth: Int = 2000) -> UIImage {
        let tpl = PlateCatalog.templates.first { $0.key == key } ?? PlateCatalog.templates[0]
        let base = W / tpl.aspect
        let totalH: CGFloat
        switch key {
        case "t3": totalH = base + (d.pflag("exMode") ? 0.14 * base : 0)
        case "t4": totalH = base + (d.pflag("exMode") ? 0.23 * base : 0)
        default: totalH = base
        }
        let bw = max(outWidth, 200)
        let bh = max(2, Int((CGFloat(bw) * totalH / W).rounded()))
        let size = CGSize(width: bw, height: bh)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { rctx in
            let ctx = rctx.cgContext
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(bw), height: CGFloat(bh)))
            let k = CGFloat(bw) / W
            ctx.saveGState()
            ctx.scaleBy(x: k, y: k)
            let rc = PlateRenderContext(ctx: ctx)
            let rad = min(0.04 * base, 12)
            let clip = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: W, height: totalH), cornerRadius: rad)
            ctx.saveGState()
            ctx.addPath(clip.cgPath)
            ctx.clip()
            switch key {
            case "standard": paintStandard(rc, base, d)
            case "t1": paintT1(rc, base, d)
            case "t2": paintT2(rc, base, d, isAdd: false)
            case "t2a": paintT2(rc, base, d, isAdd: true)
            case "t3": paintT3(rc, base, d)
            case "t4": paintT4(rc, base, d)
            default: paintStandard(rc, base, d)
            }
            ctx.restoreGState()
            ctx.setStrokeColor(UIColor(red: 193 / 255, green: 193 / 255, blue: 193 / 255, alpha: 1).cgColor)
            ctx.setLineWidth(max(1.2, 0.015 * base))
            ctx.addPath(clip.cgPath)
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    // MARK: - 标准

    private static func paintStandard(_ rc: PlateRenderContext, _ H: CGFloat, _ d: [String: String]) {
        let W = rc.W
        let cn = d.pflag("cnNum")
        let lv = d.levelInfo()
        let lvR = d.pflag("diff") ? d.rightColoredInfo() : lv
        let logoSize = (cn ? 0.60 : 0.64) * H
        let logoTop = (cn ? 0.075 : 0.080) * H
        rc.drawLogo(x: 500 - logoSize / 2, y: logoTop, size: logoSize)

        let edge = 0.0417 * H
        let gapIcon = 0.1667 * H
        let lx0 = edge
        let lx1 = 500 - logoSize / 2 - gapIcon
        let rx0 = 500 + logoSize / 2 + gapIcon
        let rx1 = W - edge

        if d.pflag("exMode") {
            let smallPx = 0.24 * H
            let y1 = 0.212 * H
            let y2 = 0.470 * H
            rc.drawStation(d.ps("start"), "始发站", x: (lx0 + lx1) / 2, y: y1, px: smallPx, align: .center, maxW: lx1 - lx0, maxScale: 1.1)
            rc.drawStation(d.ps("startEx"), "始发站2", x: (lx0 + lx1) / 2, y: y2, px: smallPx, align: .center, maxW: lx1 - lx0, maxScale: 1.1)
            rc.drawStation(d.ps("end"), "终到站", x: (rx0 + rx1) / 2, y: y1, px: smallPx, align: .center, maxW: rx1 - rx0, maxScale: 1.1)
            rc.drawStation(d.ps("endEx"), "终到站2", x: (rx0 + rx1) / 2, y: y2, px: smallPx, align: .center, maxW: rx1 - rx0, maxScale: 1.1)
        } else {
            let bigPx = 0.4444 * H
            let yBig = (d.pflag("diff") ? 0.408 : 0.372) * H
            rc.drawStation(d.ps("start"), "始发站", x: (lx0 + lx1) / 2, y: yBig, px: bigPx, align: .center, maxW: lx1 - lx0)
            rc.drawStation(d.ps("end"), "终到站", x: (rx0 + rx1) / 2, y: yBig, px: bigPx, align: .center, maxW: rx1 - rx0)
        }

        let stripH = 0.2644 * H
        let stripY = H - 0.0769 * H - stripH
        let stripPad = 0.0278 * H
        let stripPx = 0.1806 * H
        let stripGap = (cn ? 0.1667 : 0.125) * H
        let lxEnd = 500 - logoSize / 2 - stripGap
        let rxStart = 500 + logoSize / 2 + stripGap
        let leftPy = d.pflag("exMode") ? d.ps("startEnEx") : d.ps("startEn")
        let rightPy = d.pflag("exMode") ? d.ps("endEnEx") : d.ps("endEn")
        rc.drawStrip(x: 0, y: stripY, w: lxEnd, h: stripH, bg: plateColor(lv.color), text: leftPy, px: stripPx, padX: stripPad)
        rc.drawStrip(x: rxStart, y: stripY, w: W - rxStart, h: stripH, bg: plateColor(lvR.color), text: rightPy, px: stripPx, padX: stripPad)

        let lvPx = 0.1389 * H
        let lvY = (d.pflag("diff") ? 0.074 : 0.0903) * H + lvPx * 0.62
        let halves = PlateText.halves(lv.level)
        let leftLv = d.pflag("diff") ? lv.level : halves.0
        let rightLv = d.pflag("diff") ? lvR.level : halves.1
        let lvGap = (cn ? 0.0278 : 0.0556) * H
        let lvMaxW = 500 - logoSize / 2 - 0.04 * H
        rc.fitDraw(leftLv, x: 500 - logoSize / 2 + lvGap, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .right, maxW: lvMaxW, maxScale: 1.15)
        rc.fitDraw(rightLv, x: 500 + logoSize / 2 - lvGap, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .left, maxW: lvMaxW, maxScale: 1.15)

        if cn {
            let px1 = 0.125 * H
            let px2 = 0.1111 * H
            let n1 = d.ps("num1")
            let n2 = d.ps("num2")
            if !n1.isEmpty && !n2.isEmpty {
                rc.fitDraw(n1, x: 500, y: 0.798 * H, px: px1, kind: .csj, color: rc.black, align: .center, maxW: W * 0.5)
                rc.fitDraw(n2, x: 500, y: 0.912 * H, px: px2, kind: .times, color: rc.black, align: .center, maxW: W * 0.5, maxScale: 1, minScale: 0.28, fakeBold: true)
            } else if !n1.isEmpty {
                rc.fitDraw(n1, x: 500, y: 0.858 * H, px: px1, kind: .csj, color: rc.black, align: .center, maxW: W * 0.5)
            } else if !n2.isEmpty {
                rc.fitDraw(n2, x: 500, y: 0.858 * H, px: px2, kind: .times, color: rc.black, align: .center, maxW: W * 0.5, maxScale: 1, minScale: 0.28, fakeBold: true)
            }
        } else {
            let nPx = 0.0833 * H
            let n1 = d.ps("num1")
            let n2 = d.ps("num2")
            if !n1.isEmpty && !n2.isEmpty {
                rc.fitDraw(n1, x: 500, y: 0.822 * H, px: nPx, kind: .arial, color: rc.black, align: .center, maxW: W * 0.42, maxScale: 1.05)
                rc.fitDraw(n2, x: 500, y: 0.906 * H, px: nPx, kind: .arial, color: rc.black, align: .center, maxW: W * 0.42, maxScale: 1.05)
            } else if !n1.isEmpty {
                rc.fitDraw(n1, x: 500, y: 0.864 * H, px: nPx, kind: .arial, color: rc.black, align: .center, maxW: W * 0.42, maxScale: 1.05)
            } else if !n2.isEmpty {
                rc.fitDraw(n2, x: 500, y: 0.864 * H, px: nPx, kind: .arial, color: rc.black, align: .center, maxW: W * 0.42, maxScale: 1.05)
            }
        }
    }

    // MARK: - 套跑1

    private static func paintT1(_ rc: PlateRenderContext, _ H: CGFloat, _ d: [String: String]) {
        let lv = d.levelInfo()
        let W = rc.W
        let logoSize = 0.7097 * H
        let logoTop = 0.0942 * H
        rc.drawLogo(x: 500 - logoSize / 2, y: logoTop, size: logoSize)

        let mSide = 0.0605 * H
        let gapIcon = 0.1361 * H
        let lx0 = mSide
        let lx1 = 500 - logoSize / 2 - gapIcon
        let rx0 = 500 + logoSize / 2 + gapIcon
        let rx1 = W - mSide
        let namePx = 0.4444 * H
        let nameY = 0.1663 * H + namePx * 0.56
        let dashW = 0.2117 * H
        let dashH = 0.0605 * H
        let dashM = 0.0756 * H
        let stripH = 0.2499 * H
        let stripY = H - 0.1119 * H - stripH
        let stripPx = 0.1538 * H
        let numW = 0.4045 * H
        let numPx = 0.0809 * H

        func side(_ x0: CGFloat, _ x1: CGFloat, _ cnA: String, _ pyA: String, _ cnB: String, _ pyB: String,
                  _ n1: String, _ n2: String, _ phA: String, _ phB: String) {
            let bw = x1 - x0
            let boxW = (bw - dashW - 2 * dashM) / 2
            let cx1 = x0 + boxW / 2
            let dashX = x0 + boxW + dashM
            let cx2 = dashX + dashW + dashM + boxW / 2
            rc.drawStation(cnA, phA, x: cx1, y: nameY, px: namePx, align: .center, maxW: boxW * 0.98, maxScale: 0.9)
            rc.drawStation(cnB, phB, x: cx2, y: nameY, px: namePx, align: .center, maxW: boxW * 0.98, maxScale: 0.9)
            rc.fillRect(x: dashX, y: nameY - dashH / 2, w: dashW, h: dashH, color: plateColor(0xFFCF4A53))
            let stripW = (bw - numW) / 2
            rc.drawStrip(x: x0, y: stripY, w: stripW, h: stripH, bg: plateColor(lv.color), text: pyA, px: stripPx, padX: 0.02 * H)
            rc.drawStrip(x: x0 + stripW + numW, y: stripY, w: stripW, h: stripH, bg: plateColor(lv.color), text: pyB, px: stripPx, padX: 0.02 * H)
            let ncx = x0 + stripW + numW / 2
            if !n1.isEmpty && !n2.isEmpty {
                rc.fitDraw(n1, x: ncx, y: stripY + stripH * 0.32, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: numW * 0.94, maxScale: 1.05)
                rc.fitDraw(n2, x: ncx, y: stripY + stripH * 0.68, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: numW * 0.94, maxScale: 1.05)
            } else if !n1.isEmpty {
                rc.fitDraw(n1, x: ncx, y: stripY + stripH * 0.5, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: numW * 0.94, maxScale: 1.05)
            } else if !n2.isEmpty {
                rc.fitDraw(n2, x: ncx, y: stripY + stripH * 0.5, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: numW * 0.94, maxScale: 1.05)
            }
        }
        side(lx0, lx1, d.ps("s1"), d.ps("se1"), d.ps("e1"), d.ps("ee1"), d.ps("n11"), d.ps("n12"), "始发站1", "终到站1")
        side(rx0, rx1, d.ps("s2"), d.ps("se2"), d.ps("e2"), d.ps("ee2"), d.ps("n21"), d.ps("n22"), "始发站2", "终到站2")

        let lvPx = 0.1439 * H
        let lvY = 0.19 * H
        let halves = PlateText.halves(lv.level)
        rc.fitDraw(halves.0, x: 500 - logoSize / 2 - 0.01 * H, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .right, maxW: lx1 - lx0, maxScale: 1.15)
        rc.fitDraw(halves.1, x: 500 + logoSize / 2 + 0.01 * H, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .left, maxW: rx1 - rx0, maxScale: 1.15)
    }

    // MARK: - 套跑2 / 套跑2(补)

    private static func paintT2(_ rc: PlateRenderContext, _ H: CGFloat, _ d: [String: String], isAdd: Bool) {
        let lv = d.levelInfo()
        let W = rc.W
        let logoSize = 0.726 * H
        let logoTop = 0.0865 * H
        rc.drawLogo(x: 500 - logoSize / 2, y: logoTop, size: logoSize)
        let gap = 0.1324 * H
        let colBottom = H - 0.0816 * H
        let lx0: CGFloat = 0
        let lx1 = 500 - logoSize / 2 - gap
        let rx0 = 500 + logoSize / 2 + gap
        let rx1 = W

        func drawBig(_ x0: CGFloat, _ x1: CGFloat, _ cn: String, _ py: String, _ ph: String) {
            let cw = x1 - x0
            let px = 0.4444 * H
            rc.drawStation(cn, ph, x: (x0 + x1) / 2, y: 0.368 * H, px: px, align: .center, maxW: cw - 0.06 * H)
            let sh = 0.28 * H
            rc.drawStrip(x: x0, y: colBottom - sh, w: cw, h: sh, bg: plateColor(lv.color), text: py, px: 0.1806 * H, padX: 0.03 * H)
        }

        func drawRows(_ x0: CGFloat, _ x1: CGFloat, _ rows: [(String, String, String)], alignRight: Bool) {
            let rowH = colBottom / 2
            for i in 0..<rows.count {
                let (cn, py, ph) = rows[i]
                let top = CGFloat(i) * rowH
                let cy = top + rowH / 2
                if !isAdd {
                    let sh = 0.1838 * H
                    rc.drawStrip(x: x0, y: top + rowH - sh, w: x1 - x0, h: sh, bg: plateColor(lv.color), text: py, px: 0.1458 * H, padX: 0.022 * H)
                    rc.drawStation(cn, ph, x: (x0 + x1) / 2, y: top + (rowH - sh) / 2, px: 0.25 * H, align: .center, maxW: x1 - x0 - 0.05 * H, maxScale: 1.2)
                } else {
                    let rowX0 = alignRight ? x0 + 0.1284 * H : x0 + 0.214 * H
                    let rowX1 = alignRight ? x1 - 0.214 * H : x1 - 0.1284 * H
                    let rowW = rowX1 - rowX0
                    let namePx = 0.3333 * H
                    let isBlank = cn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    let text = isBlank ? ph : cn
                    let rawW = rc.measureW(text, namePx, .csj)
                    let drawW = min(rawW * 0.8, rowW * 0.62)
                    let sh2 = 0.1712 * H
                    let gapN = 0.0535 * H
                    let color = isBlank ? rc.phColor : rc.black
                    if alignRight {
                        rc.fitDraw(text, x: rowX1, y: cy, px: namePx, kind: .csj, color: color, align: .right, maxW: rowW * 0.62, maxScale: 0.8, minScale: 0.22)
                        let sx1 = rowX1 - drawW - gapN
                        rc.drawStrip(x: rowX0, y: cy - sh2 / 2, w: sx1 - rowX0, h: sh2, bg: plateColor(lv.color), text: py, px: 0.1212 * H, padX: 0.022 * H)
                    } else {
                        rc.fitDraw(text, x: rowX0, y: cy, px: namePx, kind: .csj, color: color, align: .left, maxW: rowW * 0.62, maxScale: 0.8, minScale: 0.22)
                        let sx0 = rowX0 + drawW + gapN
                        rc.drawStrip(x: sx0, y: cy - sh2 / 2, w: rowX1 - sx0, h: sh2, bg: plateColor(lv.color), text: py, px: 0.1212 * H, padX: 0.022 * H)
                    }
                }
            }
        }

        if !d.pflag("flipped") {
            drawRows(lx0, lx1, [(d.ps("s1"), d.ps("se1"), "始发站1"), (d.ps("s2"), d.ps("se2"), "始发站2")], alignRight: true)
            drawBig(rx0, rx1, d.ps("e1"), d.ps("ee1"), "终到站")
        } else {
            drawBig(lx0, lx1, d.ps("s1"), d.ps("se1"), "始发站")
            drawRows(rx0, rx1, [(d.ps("e1"), d.ps("ee1"), "终到站1"), (d.ps("e2"), d.ps("ee2"), "终到站2")], alignRight: false)
        }

        let lvPx = 0.1389 * H
        let lvY = 0.0956 * H + lvPx * 0.62
        let halves = PlateText.halves(lv.level)
        rc.fitDraw(halves.0, x: 500 - logoSize / 2 + 0.044 * H, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .right, maxW: 500 - logoSize / 2, maxScale: 1.15)
        rc.fitDraw(halves.1, x: 500 + logoSize / 2 - 0.044 * H, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .left, maxW: 500 - logoSize / 2, maxScale: 1.15)

        let nPx = 0.0833 * H
        let n1 = d.ps("n1")
        let n2 = d.ps("n2")
        if !n1.isEmpty && !n2.isEmpty {
            rc.fitDraw(n1, x: 500, y: 0.824 * H, px: nPx, kind: .arial, color: rc.black, align: .center, maxW: W * 0.5, maxScale: 1.05)
            rc.fitDraw(n2, x: 500, y: 0.908 * H, px: nPx, kind: .arial, color: rc.black, align: .center, maxW: W * 0.5, maxScale: 1.05)
        } else if !n1.isEmpty {
            rc.fitDraw(n1, x: 500, y: 0.866 * H, px: nPx, kind: .arial, color: rc.black, align: .center, maxW: W * 0.5, maxScale: 1.05)
        } else if !n2.isEmpty {
            rc.fitDraw(n2, x: 500, y: 0.866 * H, px: nPx, kind: .arial, color: rc.black, align: .center, maxW: W * 0.5, maxScale: 1.05)
        }
    }

    // MARK: - 套跑3

    private static func paintT3(_ rc: PlateRenderContext, _ H: CGFloat, _ d: [String: String]) {
        let lv1 = d.levelInfo()
        let lv2 = d.rightNameInfo()
        let W = rc.W
        let iconSize = 0.633 * H
        let lvPx = 0.1439 * H
        let l1 = PlateText.halves(lv1.level)
        let l2 = PlateText.halves(lv2.level)
        let w11 = rc.measureW(l1.0, lvPx, .zhj) * 1.15
        let w12 = rc.measureW(l1.1, lvPx, .zhj) * 1.15
        let w21 = rc.measureW(l2.0, lvPx, .zhj) * 1.15
        let w22 = rc.measureW(l2.1, lvPx, .zhj) * 1.15
        let lg = 0.012 * H
        let logo1W = w11 + lg + iconSize + lg + w12
        let logo2W = w21 + lg + iconSize + lg + w22
        let align = d.pflag("align")
        let pad = align ? 0 : 0.0457 * H
        let stationW = (W - 2 * pad - logo1W - logo2W) / 3
        var x = pad
        let box1X0 = x
        let box1X1 = x + stationW
        x += stationW
        let lg1Cx = x + logo1W / 2
        x += logo1W
        let box2X0 = x
        let box2X1 = x + stationW
        x += stationW
        let lg2Cx = x + logo2W / 2
        x += logo2W
        let box3X0 = x
        let box3X1 = x + stationW

        let stPx = 0.4317 * H
        let stY = 0.1583 * H + stPx * 0.56
        rc.drawStation(d.ps("s"), "始发站", x: (box1X0 + box1X1) / 2, y: stY, px: stPx, align: .center, maxW: stationW - 0.05 * H, maxScale: 0.9)
        rc.drawStation(d.ps("m"), "终到/始发站", x: (box2X0 + box2X1) / 2, y: stY, px: stPx, align: .center, maxW: stationW - 0.05 * H, maxScale: 0.9)
        rc.drawStation(d.ps("e"), "终到站", x: (box3X0 + box3X1) / 2, y: stY, px: stPx, align: .center, maxW: stationW - 0.05 * H, maxScale: 0.9)

        let sm = align ? 0 : 0.0432 * H
        let stripH = 0.2499 * H
        let stripY = H - 0.1119 * H - stripH
        let stripPx = 0.1871 * H
        rc.drawStrip(x: box1X0 + sm, y: stripY, w: (box1X1 - sm) - (box1X0 + sm), h: stripH, bg: plateColor(lv1.color), text: d.ps("se"), px: stripPx, padX: 0.0216 * H)
        rc.drawStrip(x: box2X0 + sm, y: stripY, w: (box2X1 - sm) - (box2X0 + sm), h: stripH, bg: plateColor(lv1.color), text: d.ps("me"), px: stripPx, padX: 0.0216 * H)
        rc.drawStrip(x: box3X0 + sm, y: stripY, w: (box3X1 - sm) - (box3X0 + sm), h: stripH, bg: plateColor(lv1.color), text: d.ps("ee"), px: stripPx, padX: 0.0216 * H)

        let iconTop = 0.113 * H
        rc.drawLogo(x: lg1Cx - iconSize / 2, y: iconTop, size: iconSize)
        rc.drawLogo(x: lg2Cx - iconSize / 2, y: iconTop, size: iconSize)
        let lvY = 0.0791 * H + lvPx * 0.6
        rc.fitDraw(l1.0, x: lg1Cx - iconSize / 2 - lg, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .right, maxW: w11 + 2, maxScale: 1.15)
        rc.fitDraw(l1.1, x: lg1Cx + iconSize / 2 + lg, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .left, maxW: w12 + 2, maxScale: 1.15)
        rc.fitDraw(l2.0, x: lg2Cx - iconSize / 2 - lg, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .right, maxW: w21 + 2, maxScale: 1.15)
        rc.fitDraw(l2.1, x: lg2Cx + iconSize / 2 + lg, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .left, maxW: w22 + 2, maxScale: 1.15)

        let numPx = 0.0863 * H
        func numbers(_ cx: CGFloat, _ n1: String, _ n2: String, _ maxW: CGFloat) {
            if !n1.isEmpty && !n2.isEmpty {
                rc.fitDraw(n1, x: cx, y: 0.812 * H, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: maxW, maxScale: 1.05)
                rc.fitDraw(n2, x: cx, y: 0.895 * H, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: maxW, maxScale: 1.05)
            } else if !n1.isEmpty {
                rc.fitDraw(n1, x: cx, y: 0.855 * H, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: maxW, maxScale: 1.05)
            } else if !n2.isEmpty {
                rc.fitDraw(n2, x: cx, y: 0.855 * H, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: maxW, maxScale: 1.05)
            }
        }
        numbers(lg1Cx, d.ps("n11"), d.ps("n12"), logo1W)
        numbers(lg2Cx, d.ps("n21"), d.ps("n22"), logo2W)

        if d.pflag("exMode") {
            let exPx = 0.128 * H
            let esBlank = d.ps("es").isEmpty
            let eeBlank = d.ps("eEx").isEmpty
            let es = esBlank ? "附加始发站" : d.ps("es")
            let ee = eeBlank ? "附加终到站" : d.ps("eEx")
            let ne = d.ps("ne")
            let yEx = H + 0.14 * H * 0.52
            let wS = rc.measureW(es, exPx, .zhj)
            let wE = rc.measureW(ee, exPx, .zhj)
            let wN = ne.isEmpty ? 0 : rc.measureW(ne, exPx, .zhj)
            let lineW = 0.107 * H
            let gap = 0.022 * H
            let total = wS + gap + lineW + gap + wE + (ne.isEmpty ? 0 : gap * 2 + wN)
            let sx = (W - total) / 2
            rc.fitDraw(es, x: sx, y: yEx, px: exPx, kind: .zhj, color: esBlank ? rc.phColor : rc.black, align: .left, maxW: wS + 2)
            let lineX = sx + wS + gap
            rc.fillRect(x: lineX, y: yEx - 0.0077 * H, w: lineW, h: 0.0154 * H, color: rc.black)
            rc.fitDraw(ee, x: lineX + lineW + gap, y: yEx, px: exPx, kind: .zhj, color: eeBlank ? rc.phColor : rc.black, align: .left, maxW: wE + 2)
            if !ne.isEmpty {
                rc.fitDraw(ne, x: lineX + lineW + gap + wE + gap * 2, y: yEx, px: exPx, kind: .zhj, color: rc.black, align: .left, maxW: wN + 2)
            }
        }
    }

    // MARK: - 套跑4

    private static func paintT4(_ rc: PlateRenderContext, _ H: CGFloat, _ d: [String: String]) {
        let W = rc.W
        let T = W / 5.2
        let ex = d.pflag("exMode")
        let exH = ex ? 0.23 * T : 0
        let y0 = exH
        let lv1 = d.levelInfo()
        let lv2 = d.rightNameInfo()
        let iconSize = 0.6789 * T
        let iconTop = y0 + (ex ? 0.1085 : 0.1395) * T
        rc.drawLogo(x: 500 - iconSize / 2, y: iconTop, size: iconSize)

        let stPx = (ex ? 0.4496 : 0.4806) * T
        let stMax: CGFloat = ex ? 0.9 : 0.8
        let stripH = (ex ? 0.2171 : 0.2628) * T
        let stripY = y0 + T - 0.0698 * T - stripH
        let rowBottom = stripY - (ex ? 0.062 : 0.093) * T
        let rowH = stPx * 1.08
        let rowCy = rowBottom - rowH / 2
        let gap = 0.2065 * T
        let edge = 0.031 * T
        let lx0 = edge
        let lx1 = 500 - iconSize / 2 - gap
        let rx0 = 500 + iconSize / 2 + gap
        let rx1 = W - edge
        let numPx = 0.093 * T

        func side(_ x0: CGFloat, _ x1: CGFloat, _ sCn: String, _ eCn: String, _ n1: String, _ n2: String, _ phS: String, _ phE: String) {
            let w1 = n1.isEmpty ? 0 : rc.measureW(n1, numPx, .arial)
            let w2 = n2.isEmpty ? 0 : rc.measureW(n2, numPx, .arial)
            let inner = max(max(w1, w2), 0.075 * T)
            let numW = inner + 0.107 * T
            let colW = x1 - x0
            let sb = (colW - numW) / 2
            let sBoxX1 = x0 + sb
            let eBoxX0 = x0 + sb + numW
            rc.drawStation(sCn, phS, x: sBoxX1 - 0.012 * T, y: rowCy, px: stPx, align: .right, maxW: sb - 0.03 * T, maxScale: stMax)
            rc.drawStation(eCn, phE, x: eBoxX0 + 0.012 * T, y: rowCy, px: stPx, align: .left, maxW: sb - 0.03 * T, maxScale: stMax)
            let nx = x0 + sb + numW / 2
            let lh = numPx * 1.12
            if !n1.isEmpty && !n2.isEmpty {
                let dvH = 0.0155 * T
                let total = lh * 2 + dvH * 3
                let top = rowCy - total / 2
                let c1 = top + lh / 2
                let dvTop = top + lh + dvH
                let c2 = rowCy + total / 2 - lh / 2
                rc.fitDraw(n1, x: nx, y: c1, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: inner)
                rc.fillRect(x: nx - inner / 2, y: dvTop, w: inner, h: dvH, color: rc.black)
                rc.fitDraw(n2, x: nx, y: c2, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: inner)
            } else if !n1.isEmpty {
                rc.fitDraw(n1, x: nx, y: rowCy, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: inner)
            } else if !n2.isEmpty {
                rc.fitDraw(n2, x: nx, y: rowCy, px: numPx, kind: .arial, color: rc.black, align: .center, maxW: inner)
            }
        }
        side(lx0, lx1, d.ps("s1"), d.ps("e1"), d.ps("n11"), d.ps("n12"), "始发站1", "终到站1")
        side(rx0, rx1, d.ps("s2"), d.ps("e2"), d.ps("n21"), d.ps("n22"), "始发站2", "终到站2")

        let pg = 0.1783 * T
        let leftEn = (d.ps("se1") + " " + d.ps("ee1")).trimmingCharacters(in: .whitespacesAndNewlines)
        let rightEn = (d.ps("se2") + " " + d.ps("ee2")).trimmingCharacters(in: .whitespacesAndNewlines)
        let lStripEnd = 500 - iconSize / 2 - pg
        let rStripStart = 500 + iconSize / 2 + pg
        rc.drawStrip(x: 0, y: stripY, w: lStripEnd, h: stripH, bg: plateColor(lv1.color), text: leftEn, px: 0.186 * T, padX: 0.031 * T)
        rc.drawStrip(x: rStripStart, y: stripY, w: W - rStripStart, h: stripH, bg: plateColor(lv1.color), text: rightEn, px: 0.186 * T, padX: 0.031 * T)

        let lvPx = 0.155 * T
        if ex {
            let ey = exH * 0.5
            rc.fitDraw(PlateText.spaced(lv1.level), x: W / 4, y: ey, px: lvPx, kind: .zhj, color: rc.black, align: .center, maxW: W * 0.42, maxScale: 1.1)
            rc.fitDraw(PlateText.spaced(lv2.level), x: W * 3 / 4, y: ey, px: lvPx, kind: .zhj, color: rc.black, align: .center, maxW: W * 0.42, maxScale: 1.1)
        } else {
            let lvY = y0 + 0.0465 * T + lvPx * 0.62
            let halves = PlateText.halves(lv1.level)
            rc.fitDraw(halves.0, x: 500 - iconSize / 2 + 0.035 * T, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .right, maxW: 500 - iconSize / 2, maxScale: 1.15)
            rc.fitDraw(halves.1, x: 500 + iconSize / 2 - 0.035 * T, y: lvY, px: lvPx, kind: .zhj, color: rc.black, align: .left, maxW: 500 - iconSize / 2, maxScale: 1.15)
        }
    }
}
