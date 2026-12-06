import AppKit
import Foundation
import CoreImage

enum ScaleMode: String, CaseIterable, Identifiable {
    case fill = "Fill"
    case fit = "Fit"
    case stretch = "Stretch"

    var id: String { rawValue }
}

/// Parity knobs for Windows SAMA Multi / TURZX `VideoAdjustForm`.
struct MediaAdjust: Equatable {
    var rotationDegrees: Int = 0          // 0, 90, 180, 270
    var flipHorizontal = false
    var flipVertical = false
    var scaleMode: ScaleMode = .fill
    var zoom: Double = 1.0                // 0.5 ... 3.0
    var offsetX: Double = 0               // -1 ... 1 relative
    var offsetY: Double = 0
    var brightness: Double = 0            // -1 ... 1
    var contrast: Double = 1              // 0.5 ... 2
    var saturation: Double = 1            // 0 ... 2
    var hueDegrees: Double = 0            // -180 ... 180
    var tintEnabled = false
    var tintColor = CodableColor(SamatoshTheme.accentNS)
    var tintStrength: Double = 0.35       // 0 ... 1
    var backgroundColor = CodableColor(.black)
    var mediaOpacity: Double = 1          // 0 ... 1
    var gifSpeed: Double = 1              // 0.25 ... 4
    var videoMuted = true

    static let `default` = MediaAdjust()

    mutating func reset() { self = .default }
}

struct CodableColor: Equatable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(_ color: NSColor) {
        let c = color.usingColorSpace(.deviceRGB) ?? color
        r = Double(c.redComponent)
        g = Double(c.greenComponent)
        b = Double(c.blueComponent)
        a = Double(c.alphaComponent)
    }

    var nsColor: NSColor {
        NSColor(calibratedRed: r, green: g, blue: b, alpha: a)
    }
}

enum MediaRenderer {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static func render(
        source: NSImage,
        adjust: MediaAdjust,
        canvasSize: Int = RevCConstants.width
    ) -> NSImage {
        let size = CGFloat(canvasSize)
        let out = NSImage(size: NSSize(width: size, height: size))
        out.lockFocus()

        adjust.backgroundColor.nsColor.setFill()
        NSRect(x: 0, y: 0, width: size, height: size).fill()

        guard var cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            out.unlockFocus()
            return FrameEncoder.circularMasked(out, size: canvasSize)
        }

        if let filtered = applyColorAdjustments(cg, adjust: adjust) {
            cg = filtered
        }

        var working = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        working = applyGeometry(working, adjust: adjust)

        let drawRect = destinationRect(
            imageSize: working.size,
            canvas: size,
            mode: adjust.scaleMode,
            zoom: adjust.zoom,
            offsetX: adjust.offsetX,
            offsetY: adjust.offsetY
        )

        let ctx = NSGraphicsContext.current
        ctx?.imageInterpolation = .high
        working.draw(
            in: drawRect,
            from: .zero,
            operation: .sourceOver,
            fraction: CGFloat(max(0, min(1, adjust.mediaOpacity)))
        )

        out.unlockFocus()
        return FrameEncoder.circularMasked(out, size: canvasSize)
    }

    private static func applyGeometry(_ image: NSImage, adjust: MediaAdjust) -> NSImage {
        var img = image
        let rot = ((adjust.rotationDegrees % 360) + 360) % 360
        if rot == 90 {
            img = rotated(img, degrees: 90)
        } else if rot == 180 {
            img = rotated(img, degrees: 180)
        } else if rot == 270 {
            img = rotated(img, degrees: 270)
        }
        if adjust.flipHorizontal { img = flipped(img, horizontal: true, vertical: false) }
        if adjust.flipVertical { img = flipped(img, horizontal: false, vertical: true) }
        return img
    }

    /// Panel framebuffer corrections vs AppKit/SwiftUI preview (full composed frame):
    /// - always mirror horizontally (preview Flip H was only compensating for this)
    /// - half-turn at 0°/180° only (90/270 already match)
    static func panelOrient(_ image: NSImage, rotationDegrees: Int) -> NSImage {
        var out = flipped(image, horizontal: true, vertical: false)
        let rot = ((rotationDegrees % 360) + 360) % 360
        if rot == 0 || rot == 180 {
            out = rotated(out, degrees: 180)
        }
        return out
    }

    private static func applyColorAdjustments(_ cg: CGImage, adjust: MediaAdjust) -> CGImage? {
        var image = CIImage(cgImage: cg)

        if abs(adjust.brightness) > 0.001 || abs(adjust.contrast - 1) > 0.001 || abs(adjust.saturation - 1) > 0.001 {
            let filter = CIFilter(name: "CIColorControls")
            filter?.setValue(image, forKey: kCIInputImageKey)
            filter?.setValue(adjust.brightness, forKey: kCIInputBrightnessKey)
            filter?.setValue(adjust.contrast, forKey: kCIInputContrastKey)
            filter?.setValue(adjust.saturation, forKey: kCIInputSaturationKey)
            if let out = filter?.outputImage { image = out }
        }

        if abs(adjust.hueDegrees) > 0.1 {
            let filter = CIFilter(name: "CIHueAdjust")
            filter?.setValue(image, forKey: kCIInputImageKey)
            filter?.setValue(adjust.hueDegrees * .pi / 180.0, forKey: kCIInputAngleKey)
            if let out = filter?.outputImage { image = out }
        }

        if adjust.tintEnabled, adjust.tintStrength > 0.01 {
            let tint = adjust.tintColor
            let multiply = CIFilter(name: "CIMultiplyCompositing")
            let solid = CIImage(color: CIColor(red: tint.r, green: tint.g, blue: tint.b, alpha: 1)).cropped(to: image.extent)
            multiply?.setValue(solid, forKey: kCIInputImageKey)
            multiply?.setValue(image, forKey: kCIInputBackgroundImageKey)
            if let mul = multiply?.outputImage {
                let mix = CIFilter(name: "CIDissolveTransition")
                mix?.setValue(image, forKey: kCIInputImageKey)
                mix?.setValue(mul, forKey: kCIInputTargetImageKey)
                mix?.setValue(adjust.tintStrength, forKey: kCIInputTimeKey)
                if let out = mix?.outputImage { image = out }
            }
        }

        let rect = image.extent.integral
        return ciContext.createCGImage(image, from: rect)
    }

    static func destinationRect(
        imageSize: NSSize,
        canvas: CGFloat,
        mode: ScaleMode,
        zoom: Double,
        offsetX: Double,
        offsetY: Double
    ) -> NSRect {
        let z = CGFloat(max(0.25, min(4, zoom)))
        var drawW: CGFloat
        var drawH: CGFloat
        switch mode {
        case .stretch:
            drawW = canvas * z
            drawH = canvas * z
        case .fit:
            let scale = min(canvas / max(imageSize.width, 1), canvas / max(imageSize.height, 1)) * z
            drawW = imageSize.width * scale
            drawH = imageSize.height * scale
        case .fill:
            let scale = max(canvas / max(imageSize.width, 1), canvas / max(imageSize.height, 1)) * z
            drawW = imageSize.width * scale
            drawH = imageSize.height * scale
        }
        let maxPanX = max((drawW - canvas) / 2, canvas * 0.5)
        let maxPanY = max((drawH - canvas) / 2, canvas * 0.5)
        let x = (canvas - drawW) / 2 + CGFloat(offsetX) * maxPanX
        let y = (canvas - drawH) / 2 + CGFloat(offsetY) * maxPanY
        return NSRect(x: x, y: y, width: drawW, height: drawH)
    }

    /// Rotate in AppKit space. lockFocus contexts are flipped, so negate the
    /// angle so on-screen CW matches the button labels.
    static func rotated(_ image: NSImage, degrees: Int) -> NSImage {
        let deg = ((degrees % 360) + 360) % 360
        guard deg != 0 else { return image }
        let rad = -CGFloat(deg) * .pi / 180  // negate for flipped lockFocus CTM
        let rotatedSize: NSSize
        if deg % 180 == 0 {
            rotatedSize = image.size
        } else {
            rotatedSize = NSSize(width: image.size.height, height: image.size.width)
        }
        let out = NSImage(size: rotatedSize)
        out.lockFocus()
        var transform = AffineTransform()
        transform.translate(x: rotatedSize.width / 2, y: rotatedSize.height / 2)
        transform.rotate(byRadians: rad)
        transform.translate(x: -image.size.width / 2, y: -image.size.height / 2)
        (transform as NSAffineTransform).concat()
        image.draw(in: NSRect(origin: .zero, size: image.size))
        out.unlockFocus()
        return out
    }

    static func flipped(_ image: NSImage, horizontal: Bool, vertical: Bool) -> NSImage {
        let out = NSImage(size: image.size)
        out.lockFocus()
        var transform = AffineTransform()
        transform.translate(x: horizontal ? image.size.width : 0, y: vertical ? image.size.height : 0)
        transform.scale(x: horizontal ? -1 : 1, y: vertical ? -1 : 1)
        (transform as NSAffineTransform).concat()
        image.draw(in: NSRect(origin: .zero, size: image.size))
        out.unlockFocus()
        return out
    }
}
