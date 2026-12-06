import Foundation
import AppKit
import CoreGraphics

enum FrameEncoder {
    static let width = RevCConstants.width
    static let height = RevCConstants.height

    /// Full-frame Rev C payloads use BGRA8888 (not BGR).
    static func bgra8888(from image: NSImage, width: Int = width, height: Int = height) -> Data? {
        guard let cg = cgImage(from: image, width: width, height: height) else { return nil }
        return bgra8888(from: cg)
    }

    /// Legacy alias used by call sites that push full frames.
    static func bgr888(from image: NSImage, width: Int = width, height: Int = height) -> Data? {
        bgra8888(from: image, width: width, height: height)
    }

    static func bgra8888(from cgImage: CGImage) -> Data {
        let w = cgImage.width
        let h = cgImage.height
        let bytesPerPixel = 4
        let bytesPerRow = w * bytesPerPixel
        var rgba = Data(count: bytesPerRow * h)
        rgba.withUnsafeMutableBytes { ptr in
            guard let base = ptr.baseAddress else { return }
            guard let ctx = CGContext(
                data: base,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return }
            ctx.interpolationQuality = .high
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        }

        var bgra = Data(count: w * h * 4)
        bgra.withUnsafeMutableBytes { dstPtr in
            rgba.withUnsafeBytes { srcPtr in
                guard let dst = dstPtr.bindMemory(to: UInt8.self).baseAddress,
                      let src = srcPtr.bindMemory(to: UInt8.self).baseAddress else { return }
                var i = 0
                let pixels = w * h
                for _ in 0..<pixels {
                    let r = src[i]
                    let g = src[i + 1]
                    let b = src[i + 2]
                    let a = src[i + 3]
                    dst[i] = b
                    dst[i + 1] = g
                    dst[i + 2] = r
                    dst[i + 3] = a
                    i += 4
                }
            }
        }
        return bgra
    }

    static func solidBGRA(r: UInt8, g: UInt8, b: UInt8, a: UInt8 = 255, width: Int = width, height: Int = height) -> Data {
        var data = Data(capacity: width * height * 4)
        let pixel = Data([b, g, r, a])
        for _ in 0..<(width * height) {
            data.append(pixel)
        }
        return data
    }

    static func solidBGR(r: UInt8, g: UInt8, b: UInt8, width: Int = width, height: Int = height) -> Data {
        solidBGRA(r: r, g: g, b: b, width: width, height: height)
    }

    static func cgImage(from image: NSImage, width: Int, height: Int) -> CGImage? {
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: width * 4,
            bitsPerPixel: 32
        ) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            NSColor.black.setFill()
            rect.fill()
            let srcSize = image.size
            let scale = min(CGFloat(width) / max(srcSize.width, 1), CGFloat(height) / max(srcSize.height, 1))
            let drawW = srcSize.width * scale
            let drawH = srcSize.height * scale
            let drawRect = NSRect(
                x: (CGFloat(width) - drawW) / 2,
                y: (CGFloat(height) - drawH) / 2,
                width: drawW,
                height: drawH
            )
            image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage
    }

    /// Circular-crop convenience for the round Q60 panel preview/export.
    static func circularMasked(_ image: NSImage, size: Int = width) -> NSImage {
        let out = NSImage(size: NSSize(width: size, height: size))
        out.lockFocus()
        let rect = NSRect(x: 0, y: 0, width: size, height: size)
        NSBezierPath(ovalIn: rect).addClip()
        image.draw(in: rect, from: .zero, operation: .copy, fraction: 1.0)
        out.unlockFocus()
        return out
    }
}
