import CoreGraphics
import Foundation

/// 中国底图几何。数据来自 5.5 的 `map-land.svg` / `map-nanhai.svg`，只换墨色，不动坐标。
///
/// 用户坐标系直接取陆地几何的真实包围盒：原 viewBox `0 0 1400 903` 里陆地只占
/// x 200…1271、y 58…844，左侧还有 200 单位空海面。收紧到包围盒后，
/// 底图铺满一屏宽度时轮廓正好顶到左右边缘。
enum ChinaMap {

    static let mapX: CGFloat = 200
    static let mapW: CGFloat = 1071
    static let mapY: CGFloat = 58
    static let mapH: CGFloat = 786

    /// 南海附图原始尺寸。
    static let nanhaiW: CGFloat = 200
    static let nanhaiH: CGFloat = 283

    final class Paths {
        /// 已平移到 `0…1071 × 0…786`，绘制时只需按容器缩放。
        let land: CGPath
        let nanhaiIsl: CGPath
        let nanhaiJd: CGPath

        init(land: CGPath, nanhaiIsl: CGPath, nanhaiJd: CGPath) {
            self.land = land
            self.nanhaiIsl = nanhaiIsl
            self.nanhaiJd = nanhaiJd
        }
    }

    private static let lock = NSLock()
    private static var cached: Paths?

    /// 首次访问会解析 50 万字符的底座路径；App 启动时在后台先热一次。
    static var paths: Paths {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let loaded = load()
        cached = loaded
        return loaded
    }

    static func preload() {
        _ = paths
    }

    private static func load() -> Paths {
        let landText = BundleResource.text("map-land", "svg") ?? ""
        let raw = SVGPathParser.mergedPath(from: landText)
        // 平移到包围盒原点
        var shift = CGAffineTransform(translationX: -mapX, y: -mapY)
        let land = raw.copy(using: &shift) ?? raw

        let nanhaiText = BundleResource.text("map-nanhai", "svg") ?? ""
        let isl = SVGPathParser.mergedPath(from: nanhaiText, className: "isl")
        let jd = SVGPathParser.mergedPath(from: nanhaiText, className: "jd")
        return Paths(land: land, nanhaiIsl: isl, nanhaiJd: jd)
    }
}
