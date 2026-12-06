import AppKit
import Foundation

enum MediaKind: String, Hashable {
    case bundled
    case customStill
    case customGIF
    case customVideo
}

struct ThemeItem: Identifiable, Hashable {
    let id: String
    let name: String
    let image: NSImage
    let kind: MediaKind
    let fileURL: URL?
    let frames: [AnimationFrame]

    var isAnimated: Bool { frames.count > 1 || kind == .customVideo }
    var isCustom: Bool { kind != .bundled }
    var isVideo: Bool { kind == .customVideo }

    static func == (lhs: ThemeItem, rhs: ThemeItem) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum ThemeStore {
    static func loadAll() -> [ThemeItem] {
        loadBundledThemes() + loadCustomMedia()
    }

    static func loadBundledThemes() -> [ThemeItem] {
        var urls: [URL] = []
        if let themesURL = Bundle.main.resourceURL?.appendingPathComponent("Themes", isDirectory: true) {
            if let files = try? FileManager.default.contentsOfDirectory(at: themesURL, includingPropertiesForKeys: nil) {
                urls.append(contentsOf: files.filter { $0.pathExtension.lowercased() == "png" })
            }
        }
        urls.append(contentsOf: Bundle.main.urls(forResourcesWithExtension: "png", subdirectory: "Themes") ?? [])
        urls.append(contentsOf: Bundle.main.urls(forResourcesWithExtension: "png", subdirectory: nil)?.filter {
            $0.lastPathComponent.hasPrefix("turtheme")
        } ?? [])

        var unique = [String: URL]()
        for url in urls { unique[url.lastPathComponent] = url }

        return unique.values
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .compactMap { url in
                guard let image = NSImage(contentsOf: url) else { return nil }
                let name = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
                return ThemeItem(
                    id: "bundled:\(url.lastPathComponent)",
                    name: name,
                    image: image,
                    kind: .bundled,
                    fileURL: url,
                    frames: [AnimationFrame(image: image, duration: 1)]
                )
            }
    }

    static func loadCustomMedia() -> [ThemeItem] {
        MediaLibrary.listedFiles().compactMap { url in
            guard let loaded = AnimatedImageLoader.load(from: url) else { return nil }
            let name = url.deletingPathExtension().lastPathComponent
            let display = name.replacingOccurrences(of: #"-\d{10,}$"#, with: "", options: .regularExpression)
            let kind: MediaKind
            if loaded.isVideo {
                kind = .customVideo
            } else if loaded.animated {
                kind = .customGIF
            } else {
                kind = .customStill
            }
            return ThemeItem(
                id: "custom:\(url.lastPathComponent)",
                name: display,
                image: loaded.preview,
                kind: kind,
                fileURL: url,
                frames: loaded.frames
            )
        }
    }
}
