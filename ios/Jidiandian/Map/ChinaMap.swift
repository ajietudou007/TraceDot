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
        /// 南海附图岛礁与九段线（小文件，运行时解析）。
        let nanhaiIsl: CGPath
        let nanhaiJd: CGPath

        init(nanhaiIsl: CGPath, nanhaiJd: CGPath) {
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
        // 启动时后台解码预烘焙底图，首屏地图无需再解析 SVG / 现场栅格化
        ChinaLandImage.warmUp()
    }

    private static func load() -> Paths {
        // 陆地底图已离线烘焙为 map-land-light/dark.png；这里只解析很小的南海附图
        let nanhaiText = BundleResource.text("map-nanhai", "svg") ?? ""
        let isl = SVGPathParser.mergedPath(from: nanhaiText, className: "isl")
        let jd = SVGPathParser.mergedPath(from: nanhaiText, className: "jd")
        return Paths(nanhaiIsl: isl, nanhaiJd: jd)
    }
}
