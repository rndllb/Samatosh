import AppKit
import AVFoundation
import Foundation

/// Loops a video and exposes the current frame as NSImage for the panel compositor.
final class LoopingVideoPlayer: NSObject {
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var output: AVPlayerItemVideoOutput?
    private var item: AVPlayerItem?

    var isPlaying: Bool { player?.rate != 0 }
    private(set) var url: URL?

    func load(url: URL, muted: Bool = true) {
        stop()
        self.url = url
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        self.item = item

        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: attrs)
        item.add(output)
        self.output = output

        let player = AVQueuePlayer(playerItem: item)
        player.isMuted = muted
        self.looper = AVPlayerLooper(player: player, templateItem: item)
        self.player = player
        player.play()
    }

    func setMuted(_ muted: Bool) {
        player?.isMuted = muted
    }

    func setRate(_ rate: Float) {
        player?.rate = max(0.25, min(2.0, rate))
    }

    func stop() {
        player?.pause()
        player?.removeAllItems()
        looper = nil
        output = nil
        item = nil
        player = nil
        url = nil
    }

    func currentFrameImage() -> NSImage? {
        guard let output else { return nil }
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        guard output.hasNewPixelBuffer(forItemTime: time),
              let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) else {
            return nil
        }
        let ci = CIImage(cvPixelBuffer: buffer)
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(ci, from: ci.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

enum MediaKindExtended {
    static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "avi", "mkv", "webm"]
}
