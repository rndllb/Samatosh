import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var isConnected = false
    @Published var statusText = "Disconnected"
    @Published var displayID = ""
    @Published var connectedPath = ""
    @Published var sensors = SensorSnapshot()
    @Published var previewImage: NSImage?
    @Published var themes: [ThemeItem] = []
    @Published var selectedThemeID: String?
    @Published var brightness: Double = 70
    @Published var fps: Double = 2
    @Published var autoConnect = true
    @Published var pushEnabled = true
    @Published var lastError: String?
    @Published var animationFrameIndex = 0
    @Published var mediaAdjust = MediaAdjust.default
    @Published var hudPrefs = HUDPrefs()
    /// Q60 and Q70 share the same Rev C panel; this picks branding + profile.
    @Published var preferredProduct: SamaProduct = .q60

    var panelProfile: PanelProfile { PanelProfile.profile(for: preferredProduct) }

    var showHUD: Bool {
        get { hudPrefs.showHUD }
        set {
            hudPrefs.showHUD = newValue
            MediaAdjustStore.saveHUD(hudPrefs)
            refreshPreview()
            pushFrame(force: true)
        }
    }

    private let client = TuringRevCClient()
    private let sampler = SensorSampler()
    private let videoPlayer = LoopingVideoPlayer()
    private var sensorTimer: Timer?
    private var pushTimer: Timer?
    private var animationTimer: Timer?
    private var pushing = false
    private var animationClock: TimeInterval = 0
    private var lastVideoFrame: NSImage?

    var bundledThemes: [ThemeItem] { themes.filter { $0.kind == .bundled } }
    var customThemes: [ThemeItem] { themes.filter { $0.isCustom } }
    var selectedTheme: ThemeItem? { themes.first(where: { $0.id == selectedThemeID }) }

    private init() {
        mediaAdjust = MediaAdjustStore.loadAdjust()
        hudPrefs = MediaAdjustStore.loadHUD()
        preferredProduct = PanelProfileStore.loadPreferredProduct()
        client.applyProduct(preferredProduct)
        reloadThemes()
        selectedThemeID = UserDefaults.standard.string(forKey: "selectedThemeID")
            ?? themes.first(where: { $0.id.contains("20") })?.id
            ?? themes.first?.id
        brightness = UserDefaults.standard.object(forKey: "brightness") as? Double ?? 70
        fps = UserDefaults.standard.object(forKey: "fps") as? Double ?? 2
        autoConnect = UserDefaults.standard.object(forKey: "autoConnect") as? Bool ?? true
    }

    func start() {
        refreshPreview()
        sensorTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tickSensors() }
        }
        schedulePush()
        restartAnimationClock()
        syncVideoPlayer()
        // Delay auto-connect so a previous instance can finish releasing the CDC port.
        if autoConnect {
            statusText = "Connecting…"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self, self.autoConnect, !self.isConnected else { return }
                self.connect()
            }
        }
    }

    func stop() {
        pushEnabled = false
        sensorTimer?.invalidate()
        pushTimer?.invalidate()
        animationTimer?.invalidate()
        videoPlayer.stop()
        // Soft-stop on the panel before closing so the next launch gets a clean HELLO.
        client.disconnect()
        isConnected = false
        statusText = "Disconnected"
    }

    func reloadThemes(selectID: String? = nil) {
        themes = ThemeStore.loadAll()
        if let selectID, themes.contains(where: { $0.id == selectID }) {
            selectedThemeID = selectID
        } else if let selectedThemeID, themes.contains(where: { $0.id == selectedThemeID }) {
            // keep
        } else {
            selectedThemeID = themes.first?.id
        }
        restartAnimationClock()
        syncVideoPlayer()
        refreshPreview()
    }

    func connect() {
        lastError = nil
        statusText = "Connecting…"
        DispatchQueue.global(qos: .userInitiated).async { [client] in
            do {
                // One automatic retry — common after force-quit left the panel mid-frame.
                do {
                    try client.connect()
                } catch {
                    Thread.sleep(forTimeInterval: 1.0)
                    try client.connect()
                }
                let id = client.displayID
                let path = client.connectedPath ?? ""
                try client.setBrightness(Int(self.brightness))
                DispatchQueue.main.async {
                    self.isConnected = true
                    self.displayID = id
                    self.connectedPath = path
                    self.statusText = "Connected · \(id)"
                    self.pushEnabled = true
                    self.pushFrame(force: true)
                }
            } catch {
                DispatchQueue.main.async {
                    self.isConnected = false
                    self.statusText = "Disconnected"
                    self.lastError = error.localizedDescription
                }
            }
        }
    }

    func disconnect() {
        client.disconnect()
        isConnected = false
        displayID = ""
        connectedPath = ""
        statusText = "Disconnected"
    }

    func applyBrightness() {
        UserDefaults.standard.set(brightness, forKey: "brightness")
        guard isConnected else { return }
        let value = Int(brightness)
        DispatchQueue.global(qos: .userInitiated).async { [client] in
            try? client.setBrightness(value)
        }
    }

    func screenOff() {
        DispatchQueue.global(qos: .userInitiated).async { [client] in
            try? client.screenOff()
        }
    }

    func screenOn() {
        DispatchQueue.global(qos: .userInitiated).async { [client] in
            try? client.screenOn()
        }
        pushFrame(force: true)
    }

    func selectTheme(_ id: String) {
        selectedThemeID = id
        UserDefaults.standard.set(id, forKey: "selectedThemeID")
        restartAnimationClock()
        syncVideoPlayer()
        refreshPreview()
        pushFrame(force: true)
    }

    func setShowHUD(_ value: Bool) {
        showHUD = value
    }

    func updateAdjust(_ mutate: (inout MediaAdjust) -> Void) {
        mutate(&mediaAdjust)
        MediaAdjustStore.saveAdjust(mediaAdjust)
        videoPlayer.setMuted(mediaAdjust.videoMuted)
        videoPlayer.setRate(Float(mediaAdjust.gifSpeed))
        refreshPreview()
        pushFrame(force: true)
    }

    func resetAdjust() {
        updateAdjust { $0.reset() }
    }

    func updateHUD(_ mutate: (inout HUDPrefs) -> Void) {
        mutate(&hudPrefs)
        MediaAdjustStore.saveHUD(hudPrefs)
        refreshPreview()
        pushFrame(force: true)
    }

    func setPreferredProduct(_ product: SamaProduct) {
        preferredProduct = product
        PanelProfileStore.savePreferredProduct(product)
        client.applyProduct(product)
        refreshPreview()
        pushFrame(force: true)
    }

    func importMedia() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        var types: [UTType] = [.png, .jpeg, .gif, .webP, .bmp, .tiff, .heic, .mpeg4Movie, .quickTimeMovie, .avi]
        types.append(contentsOf: ["jpg", "mkv", "webm", "m4v"].compactMap { UTType(filenameExtension: $0) })
        panel.allowedContentTypes = types
        panel.message = "Choose images, GIFs, or videos for the \(preferredProduct.shortLabel) display"
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        importURLs(panel.urls)
    }

    func importURLs(_ urls: [URL]) {
        do {
            let saved = try MediaLibrary.importFiles(from: urls)
            guard let last = saved.last else {
                lastError = "No supported media found (png, jpg, gif, webp, heic, mp4, mov, …)"
                return
            }
            reloadThemes(selectID: "custom:\(last.lastPathComponent)")
            lastError = nil
            pushFrame(force: true)
        } catch {
            lastError = error.localizedDescription
        }
    }

    func deleteSelectedCustom() {
        guard let theme = selectedTheme, theme.isCustom, let url = theme.fileURL else { return }
        if theme.isVideo { videoPlayer.stop() }
        MediaLibrary.delete(url)
        reloadThemes()
        pushFrame(force: true)
    }

    func deleteCustom(_ id: String) {
        guard let theme = themes.first(where: { $0.id == id }), theme.isCustom, let url = theme.fileURL else { return }
        if theme.isVideo { videoPlayer.stop() }
        MediaLibrary.delete(url)
        if selectedThemeID == id {
            selectedThemeID = themes.first(where: { $0.id != id })?.id
        }
        reloadThemes()
        pushFrame(force: true)
    }

    func solidTest(color: NSColor) {
        guard isConnected else { return }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.usingColorSpace(.deviceRGB)?.getRed(&r, green: &g, blue: &b, alpha: &a)
        let bgr = FrameEncoder.solidBGR(
            r: UInt8(r * 255),
            g: UInt8(g * 255),
            b: UInt8(b * 255)
        )
        DispatchQueue.global(qos: .userInitiated).async { [client] in
            try? client.displayFullFrame(bgr: bgr)
        }
    }

    func setFPS(_ value: Double) {
        fps = max(0.5, min(15, value))
        UserDefaults.standard.set(fps, forKey: "fps")
        schedulePush()
    }

    private func tickSensors() {
        sensors = sampler.sample()
        let animated = selectedTheme?.isAnimated == true || selectedTheme?.isVideo == true
        if !animated {
            refreshPreview()
        }
    }

    private func syncVideoPlayer() {
        guard let theme = selectedTheme, theme.isVideo, let url = theme.fileURL else {
            videoPlayer.stop()
            lastVideoFrame = nil
            return
        }
        if videoPlayer.url != url {
            videoPlayer.load(url: url, muted: mediaAdjust.videoMuted)
            videoPlayer.setRate(Float(mediaAdjust.gifSpeed))
        } else {
            videoPlayer.setMuted(mediaAdjust.videoMuted)
            videoPlayer.setRate(Float(mediaAdjust.gifSpeed))
        }
    }

    private func restartAnimationClock() {
        animationTimer?.invalidate()
        animationFrameIndex = 0
        animationClock = 0
        let needsClock = selectedTheme?.isAnimated == true || selectedTheme?.isVideo == true || hudPrefs.showHUD
        guard needsClock else { return }

        animationTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.advanceAnimation()
            }
        }
    }

    private func advanceAnimation() {
        guard let theme = selectedTheme else { return }

        if theme.isVideo {
            if let frame = videoPlayer.currentFrameImage() {
                lastVideoFrame = frame
            }
            refreshPreview()
            return
        }

        guard theme.isAnimated, !theme.frames.isEmpty else {
            if hudPrefs.showHUD { refreshPreview() }
            return
        }

        let speed = max(0.25, min(4, mediaAdjust.gifSpeed))
        animationClock += (1.0 / 30.0) * speed
        var t = animationClock
        var idx = 0
        let total = theme.frames.reduce(0.0) { $0 + $1.duration }
        if total > 0 {
            t = t.truncatingRemainder(dividingBy: total)
        }
        var acc: TimeInterval = 0
        for (i, frame) in theme.frames.enumerated() {
            acc += frame.duration
            if t <= acc {
                idx = i
                break
            }
            idx = i
        }
        if idx != animationFrameIndex {
            animationFrameIndex = idx
            refreshPreview()
        } else if hudPrefs.showHUD {
            refreshPreview()
        }
    }

    private func currentSourceImage() -> NSImage? {
        guard let theme = selectedTheme else { return nil }
        if theme.isVideo {
            return lastVideoFrame ?? theme.image
        }
        if theme.isAnimated, !theme.frames.isEmpty {
            let idx = min(animationFrameIndex, theme.frames.count - 1)
            return theme.frames[idx].image
        }
        return theme.image
    }

    private func composeFrame() -> NSImage? {
        guard let source = currentSourceImage() else { return nil }
        let rendered = MediaRenderer.render(source: source, adjust: mediaAdjust)
        if hudPrefs.showHUD {
            return HUDCompositor.render(
                sensors: sensors,
                background: rendered,
                style: hudPrefs.asHUDStyle(title: preferredProduct.displayName)
            )
        }
        return rendered
    }

    private func refreshPreview() {
        previewImage = composeFrame()
    }

    private func schedulePush() {
        pushTimer?.invalidate()
        let interval = 1.0 / max(fps, 0.5)
        pushTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pushFrame(force: false) }
        }
    }

    private func pushFrame(force: Bool) {
        guard pushEnabled || force else { return }
        guard isConnected, !pushing else { return }
        refreshPreview()
        // Same compose as preview, then half-turn the whole frame (media+HUD) for the panel.
        guard let composed = composeFrame() else { return }
        let forDevice = MediaRenderer.panelOrient(composed, rotationDegrees: mediaAdjust.rotationDegrees)
        guard let bgr = FrameEncoder.bgr888(from: forDevice) else { return }
        pushing = true
        DispatchQueue.global(qos: .userInitiated).async { [client, bgr] in
            do {
                try client.displayFullFrame(bgr: bgr)
                DispatchQueue.main.async {
                    self.pushing = false
                    self.lastError = nil
                }
            } catch {
                DispatchQueue.main.async {
                    self.pushing = false
                    self.lastError = error.localizedDescription
                    self.isConnected = client.isConnected
                }
            }
        }
    }
}
