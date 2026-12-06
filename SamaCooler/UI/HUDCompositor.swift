import AppKit
import Foundation

struct HUDStyle: Equatable {
    var showCPU = true
    var showRAM = true
    var showTemp = true
    var accent = SamatoshTheme.accentNS
    var title = "SAMA Q60 i"
}

enum HUDCompositor {
    /// `background` should already be canvas-sized (typically from `MediaRenderer`).
    static func render(
        sensors: SensorSnapshot,
        background: NSImage?,
        style: HUDStyle = HUDStyle(),
        size: Int = RevCConstants.width
    ) -> NSImage {
        let canvas = NSImage(size: NSSize(width: size, height: size))
        canvas.lockFocus()
        let rect = NSRect(x: 0, y: 0, width: size, height: size)

        if let background {
            background.draw(
                in: rect,
                from: .zero,
                operation: .copy,
                fraction: 1
            )
            NSColor.black.withAlphaComponent(0.35).setFill()
            NSBezierPath(ovalIn: rect).fill()
        } else {
            let bg = NSGradient(colors: [
                NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.12, alpha: 1),
                NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.05, alpha: 1)
            ])
            bg?.draw(in: rect, angle: 90)
        }

        let inset = rect.insetBy(dx: 18, dy: 18)
        let ring = NSBezierPath(ovalIn: inset)
        ring.lineWidth = 10
        NSColor.white.withAlphaComponent(0.12).setStroke()
        ring.stroke()

        let progress = max(0, min(1, sensors.cpuLoadPercent / 100.0))
        let arc = NSBezierPath()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = inset.width / 2
        let start = CGFloat.pi / 2
        let end = start - CGFloat.pi * 2 * progress
        arc.appendArc(
            withCenter: center,
            radius: radius,
            startAngle: start * 180 / .pi,
            endAngle: end * 180 / .pi,
            clockwise: true
        )
        arc.lineWidth = 10
        arc.lineCapStyle = .round
        style.accent.setStroke()
        arc.stroke()

        var lines: [(String, CGFloat)] = []
        lines.append((style.title, 15))
        if style.showCPU {
            lines.append((String(format: "CPU  %.0f%%", sensors.cpuLoadPercent), 28))
        }
        if style.showTemp, let t = sensors.cpuTempC {
            lines.append((String(format: "TEMP  %.0f°C", t), 22))
        } else if style.showTemp {
            lines.append(("TEMP  —", 22))
        }
        if style.showRAM {
            lines.append((String(format: "RAM  %.0f%%", sensors.memoryUsedPercent), 22))
            lines.append((String(format: "%.1f / %.0f GB", sensors.memoryUsedGB, sensors.memoryTotalGB), 14))
        }

        var y = rect.midY + CGFloat(lines.count - 1) * 16
        for (text, fontSize) in lines {
            let para = NSMutableParagraphStyle()
            para.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: fontSize >= 24 ? .bold : .medium),
                .foregroundColor: NSColor.white,
                .paragraphStyle: para
            ]
            let str = NSAttributedString(string: text, attributes: attrs)
            let size = str.size()
            str.draw(at: NSPoint(x: rect.midX - size.width / 2, y: y - size.height / 2))
            y -= size.height + 6
        }

        canvas.unlockFocus()
        return FrameEncoder.circularMasked(canvas, size: size)
    }
}
