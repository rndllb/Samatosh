import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import AVFoundation

struct AnimationFrame: Hashable {
    let image: NSImage
    /// Frame duration in seconds (GIF delay). Minimum 0.02s.
    let duration: TimeInterval
}

enum AnimatedImageLoader {
    static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "bmp", "tif", "tiff", "heic", "heif"
    ]
    static let videoExtensions = MediaKindExtended.videoExtensions
    static var supportedExtensions: Set<String> { imageExtensions.union(videoExtensions) }

    static func load(from url: URL) -> (preview: NSImage, frames: [AnimationFrame], animated: Bool, isVideo: Bool)? {
        let ext = url.pathExtension.lowercased()
        guard supportedExtensions.contains(ext) else { return nil }

        if videoExtensions.contains(ext) {
            guard let preview = videoPoster(url: url) else { return nil }
            return (preview, [AnimationFrame(image: preview, duration: 1)], false, true)
        }

        if ext == "gif" || isAnimatedImageIO(url) {
            if let frames = loadGIFFrames(from: url), let first = frames.first {
                return (first.image, frames, frames.count > 1, false)
            }
        }

        guard let image = NSImage(contentsOf: url) else { return nil }
        return (image, [AnimationFrame(image: image, duration: 1.0)], false, false)
    }

    private static func videoPoster(url: URL) -> NSImage? {
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        let time = CMTime(seconds: 0.1, preferredTimescale: 600)
        do {
            let cg = try gen.copyCGImage(at: time, actualTime: nil)
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        } catch {
            return nil
        }
    }

    private static func isAnimatedImageIO(_ url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
        return CGImageSourceGetCount(source) > 1
    }

    private static func loadGIFFrames(from url: URL) -> [AnimationFrame]? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }

        var frames: [AnimationFrame] = []
        frames.reserveCapacity(count)
        for index in 0..<count {
            guard let cg = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            let delay = frameDelay(source: source, index: index)
            let ns = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            frames.append(AnimationFrame(image: ns, duration: delay))
        }
        return frames.isEmpty ? nil : frames
    }

    private static func frameDelay(source: CGImageSource, index: Int) -> TimeInterval {
        let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let unclamped = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double
        let clamped = gif?[kCGImagePropertyGIFDelayTime] as? Double
        let delay = unclamped ?? clamped ?? 0.1
        return max(0.02, delay)
    }
}

enum MediaLibrary {
    static var rootURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("Samatosh/Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // One-time migrate from pre-rename SamaCooler library.
        let legacy = base.appendingPathComponent("SamaCooler/Media", isDirectory: true)
        if let kids = try? FileManager.default.contentsOfDirectory(at: legacy, includingPropertiesForKeys: nil),
           !kids.isEmpty {
            for url in kids {
                let dest = dir.appendingPathComponent(url.lastPathComponent)
                if !FileManager.default.fileExists(atPath: dest.path) {
                    try? FileManager.default.copyItem(at: url, to: dest)
                }
            }
        }
        return dir
    }

    static func importFiles(from urls: [URL]) throws -> [URL] {
        var saved: [URL] = []
        for url in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                let kids = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                saved.append(contentsOf: try importFiles(from: kids))
                continue
            }
            let ext = url.pathExtension.lowercased()
            guard AnimatedImageLoader.supportedExtensions.contains(ext) else { continue }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            let stamp = Int(Date().timeIntervalSince1970 * 1000)
            let safe = url.deletingPathExtension().lastPathComponent
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let dest = rootURL.appendingPathComponent("\(safe)-\(stamp).\(ext)")
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: url, to: dest)
            saved.append(dest)
        }
        return saved
    }

    static func listedFiles() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: [.contentModificationDateKey]))?
            .filter { AnimatedImageLoader.supportedExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            } ?? []
    }

    static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
