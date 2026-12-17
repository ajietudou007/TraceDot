import Foundation
import AVFoundation
import CoreVideo
import UIKit

/// 电子水牌 MP4 导出：1200px 原尺寸、30 fps、H.264；时长＝中文＋英文秒数。
enum ElecMp4Encoder {
    private static let fps = 30
    private static let bitrate = 6_000_000

    static func encode(
        tplId: String, fields: [String: String], outURL: URL,
        onProgress: ((Int) -> Void)? = nil
    ) async throws {
        let t = ElecCatalog.templates.first { $0.id == tplId } ?? ElecCatalog.templates[0]
        let cnDur = ElecRenderer.num(fields, "cnDur", 10)
        let enDur = ElecRenderer.num(fields, "enDur", 10)
        let frames = max(30, Int(((cnDur + enDur) * CGFloat(fps)).rounded()))
        let w = t.w
        let h = t.h
        let encW = ((w + 15) / 16) * 16
        let encH = ((h + 15) / 16) * 16
        let bg = ElecRenderer.bgUIColor(t.id)

        try? FileManager.default.removeItem(at: outURL)
        let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: encW,
            AVVideoHeightKey: encH,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps
            ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: encW,
                kCVPixelBufferHeightKey as String: encH
            ]
        )
        guard writer.canAdd(input) else { throw NSError(domain: "ElecMp4", code: 1) }
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let cs = CGColorSpaceCreateDeviceRGB()
        for i in 0..<frames {
            autoreleasepool {
                while !input.isReadyForMoreMediaData {
                    usleep(2000)
                }
                let ms = Int64(i * 1000 / fps)
                let img = ElecRenderer.render(tplId: t.id, fields: fields, timeMs: ms, staticMode: false, scale: 1)
                guard let cg = img.cgImage else { return }
                var pb: CVPixelBuffer?
                if let pool = adaptor.pixelBufferPool {
                    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
                }
                if pb == nil {
                    let attrs: [String: Any] = [
                        kCVPixelBufferCGImageCompatibilityKey as String: true,
                        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
                    ]
                    CVPixelBufferCreate(nil, encW, encH, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb)
                }
                guard let buf = pb else { return }
                CVPixelBufferLockBaseAddress(buf, [])
                if let base = CVPixelBufferGetBaseAddress(buf) {
                    let rowBytes = CVPixelBufferGetBytesPerRow(buf)
                    if let ctx = CGContext(
                        data: base, width: encW, height: encH, bitsPerComponent: 8, bytesPerRow: rowBytes,
                        space: cs,
                        bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
                    ) {
                        ctx.setFillColor(bg.cgColor)
                        ctx.fill(CGRect(x: 0, y: 0, width: encW, height: encH))
                        ctx.draw(cg, in: CGRect(x: 0, y: encH - h, width: w, height: h))
                    }
                }
                CVPixelBufferUnlockBaseAddress(buf, [])
                adaptor.append(buf, withPresentationTime: CMTime(value: Int64(i), timescale: Int32(fps)))
                if i % 5 == 0 || i == frames - 1 {
                    onProgress?((i + 1) * 100 / frames)
                }
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            writer.finishWriting { cont.resume() }
        }
        if writer.status != .completed {
            throw writer.error ?? NSError(domain: "ElecMp4", code: 2)
        }
    }
}
