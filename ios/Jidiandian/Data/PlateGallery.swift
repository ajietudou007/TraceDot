import Foundation
import UIKit
import Photos

struct PlateGalleryItem: Identifiable, Equatable, Codable {
    let id: String
    let file: String
    let ts: Int64
    let tpl: String
    let fmt: String
    let title: String
}

struct PlateSaveResult {
    let item: PlateGalleryItem
    let exported: Bool
}

/// 「我的水牌图库」本机存储 + PNG/JPG/BMP 编码 + 导出到系统相册。最多保留 40 张。
enum PlateGallery {
    private static let key = "jdd_plate_gallery_v1.items"
    private static let maxItems = 40

    static func dir() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("plate_gallery", isDirectory: true)
        if !FileManager.default.fileExists(atPath: d.path) {
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        return d
    }

    static func list() -> [PlateGalleryItem] {
        guard let raw = UserDefaults.standard.string(forKey: key),
              let data = raw.data(using: .utf8),
              let arr = try? JSONDecoder().decode([PlateGalleryItem].self, from: data)
        else { return [] }
        let d = dir()
        let alive = arr.filter { FileManager.default.fileExists(atPath: d.appendingPathComponent($0.file).path) }
        return alive.sorted { $0.ts > $1.ts }
    }

    private static func writeMeta(_ items: [PlateGalleryItem]) {
        if let data = try? JSONEncoder().encode(items), let s = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: key)
        }
    }

    private static func stampString(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyyMMddHHmmss"
        return f.string(from: date)
    }

    // MARK: - 图片编码

    static func encode(_ image: UIImage, fmt: String) -> Data? {
        switch fmt {
        case "jpg":
            return image.jpegData(compressionQuality: 0.95)
        case "bmp":
            return bmpData(image)
        default:
            return image.pngData()
        }
    }

    /// 24 位 BMP（自下而上、每行 4 字节对齐）
    static func bmpData(_ image: UIImage) -> Data? {
        guard let cg = image.cgImage else { return nil }
        let w = cg.width
        let h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        let rowSize = ((24 * w + 31) / 32) * 4
        let dataSize = rowSize * h
        let fileSize = 54 + dataSize
        var buf = [UInt8](repeating: 0, count: fileSize)
        func putInt(_ off: Int, _ v: Int32) {
            buf[off] = UInt8(v & 0xFF)
            buf[off + 1] = UInt8((v >> 8) & 0xFF)
            buf[off + 2] = UInt8((v >> 16) & 0xFF)
            buf[off + 3] = UInt8((v >> 24) & 0xFF)
        }
        buf[0] = 0x42
        buf[1] = 0x4D
        putInt(2, Int32(fileSize))
        putInt(10, 54)
        putInt(14, 40)
        putInt(18, Int32(w))
        putInt(22, Int32(h))
        buf[26] = 1
        buf[28] = 24
        putInt(30, 0)
        putInt(34, Int32(dataSize))
        for y in 0..<h {
            let srcY = h - 1 - y
            var off = 54 + y * rowSize
            for x in 0..<w {
                let p = (srcY * w + x) * 4
                buf[off] = pixels[p + 2]     // B
                buf[off + 1] = pixels[p + 1] // G
                buf[off + 2] = pixels[p]     // R
                off += 3
            }
        }
        return Data(buf)
    }

    // MARK: - 图库操作

    @discardableResult
    static func addFromBitmap(_ image: UIImage, tplName: String, title: String, fmt: String) -> PlateGalleryItem? {
        guard let bytes = encode(image, fmt: fmt) else { return nil }
        let now = Date()
        let ts = Int64(now.timeIntervalSince1970 * 1000)
        let id = "p\(ts)\(Int.random(in: 100...999))"
        let fileName = "\(id).\(fmt)"
        do {
            try bytes.write(to: dir().appendingPathComponent(fileName))
        } catch {
            return nil
        }
        let item = PlateGalleryItem(id: id, file: fileName, ts: ts, tpl: tplName, fmt: fmt, title: title.isEmpty ? "水牌" : title)
        var items = [item] + list()
        var seen = Set<String>()
        items = items.filter { seen.insert($0.id).inserted }
        if items.count > maxItems {
            for old in items.dropFirst(maxItems) {
                try? FileManager.default.removeItem(at: dir().appendingPathComponent(old.file))
            }
            items = Array(items.prefix(maxItems))
        }
        writeMeta(items)
        return item
    }

    static func delete(_ id: String) {
        let cur = list()
        if let hit = cur.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: dir().appendingPathComponent(hit.file))
        }
        writeMeta(cur.filter { $0.id != id })
    }

    static func clear() {
        let d = dir()
        if let files = try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
        UserDefaults.standard.removeObject(forKey: key)
    }

    static func loadThumb(_ item: PlateGalleryItem, maxWidth: CGFloat = 720) -> UIImage? {
        let url = dir().appendingPathComponent(item.file)
        guard let data = try? Data(contentsOf: url), let img = UIImage(data: data) else { return nil }
        let w = img.size.width
        if w <= maxWidth { return img }
        let h = max(img.size.height * (maxWidth / w), 1)
        let size = CGSize(width: maxWidth, height: h)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    // MARK: - 相册导出（Photos）

    private static func addOnlyAuthorized() async -> Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .authorized || status == .limited { return true }
        if status == .denied || status == .restricted { return false }
        return await withCheckedContinuation { cont in
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
                cont.resume(returning: st == .authorized || st == .limited)
            }
        }
    }

    private static func performChanges(_ block: @escaping () -> Void) async -> Bool {
        await withCheckedContinuation { cont in
            PHPhotoLibrary.shared().performChanges(block) { ok, _ in
                cont.resume(returning: ok)
            }
        }
    }

    static func exportImageDataToPhotos(_ data: Data, fmt: String) async -> Bool {
        guard await addOnlyAuthorized() else { return false }
        let options = PHAssetResourceCreationOptions()
        if fmt == "gif" { options.uniformTypeIdentifier = "com.compuserve.gif" }
        return await performChanges {
            let req = PHAssetCreationRequest.forAsset()
            req.addResource(with: .photo, data: data, options: options)
        }
    }

    static func exportVideoToPhotos(_ url: URL) async -> Bool {
        guard await addOnlyAuthorized() else { return false }
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return await performChanges {
            let options = PHAssetResourceCreationOptions()
            options.uniformTypeIdentifier = "public.mpeg-4"
            let req = PHAssetCreationRequest.forAsset()
            req.addResource(with: .video, fileURL: url, options: options)
        }
    }

    static func exportItem(_ item: PlateGalleryItem) async -> Bool {
        let url = dir().appendingPathComponent(item.file)
        guard let data = try? Data(contentsOf: url) else { return false }
        return await exportImageDataToPhotos(data, fmt: item.fmt)
    }
}
