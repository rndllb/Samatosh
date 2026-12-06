import Foundation

enum MediaAdjustStore {
    private static let adjustKey = "mediaAdjust.v1"
    private static let hudKey = "hudPrefs.v1"

    static func loadAdjust() -> MediaAdjust {
        guard let data = UserDefaults.standard.data(forKey: adjustKey),
              let decoded = try? JSONDecoder().decode(PersistedAdjust.self, from: data) else {
            return .default
        }
        return decoded.asMediaAdjust()
    }

    static func saveAdjust(_ adjust: MediaAdjust) {
        guard let data = try? JSONEncoder().encode(PersistedAdjust(adjust)) else { return }
        UserDefaults.standard.set(data, forKey: adjustKey)
    }

    static func loadHUD() -> HUDPrefs {
        guard let data = UserDefaults.standard.data(forKey: hudKey),
              let decoded = try? JSONDecoder().decode(PersistedHUD.self, from: data) else {
            return HUDPrefs()
        }
        return decoded.asHUD()
    }

    static func saveHUD(_ prefs: HUDPrefs) {
        guard let data = try? JSONEncoder().encode(PersistedHUD(prefs)) else { return }
        UserDefaults.standard.set(data, forKey: hudKey)
    }
}

struct HUDPrefs: Equatable {
    var showHUD = true
    var showCPU = true
    var showRAM = true
    var showTemp = true
    var accent = CodableColor(SamatoshTheme.accentNS)

    func asHUDStyle(title: String) -> HUDStyle {
        HUDStyle(
            showCPU: showCPU,
            showRAM: showRAM,
            showTemp: showTemp,
            accent: accent.nsColor,
            title: title
        )
    }
}

private struct PersistedAdjust: Codable {
    var rotationDegrees: Int
    var flipHorizontal: Bool
    var flipVertical: Bool
    var scaleMode: String
    var zoom: Double
    var offsetX: Double
    var offsetY: Double
    var brightness: Double
    var contrast: Double
    var saturation: Double
    var hueDegrees: Double
    var tintEnabled: Bool
    var tintR: Double
    var tintG: Double
    var tintB: Double
    var tintStrength: Double
    var bgR: Double
    var bgG: Double
    var bgB: Double
    var mediaOpacity: Double
    var gifSpeed: Double
    var videoMuted: Bool

    init(_ a: MediaAdjust) {
        rotationDegrees = a.rotationDegrees
        flipHorizontal = a.flipHorizontal
        flipVertical = a.flipVertical
        scaleMode = a.scaleMode.rawValue
        zoom = a.zoom
        offsetX = a.offsetX
        offsetY = a.offsetY
        brightness = a.brightness
        contrast = a.contrast
        saturation = a.saturation
        hueDegrees = a.hueDegrees
        tintEnabled = a.tintEnabled
        tintR = a.tintColor.r
        tintG = a.tintColor.g
        tintB = a.tintColor.b
        tintStrength = a.tintStrength
        bgR = a.backgroundColor.r
        bgG = a.backgroundColor.g
        bgB = a.backgroundColor.b
        mediaOpacity = a.mediaOpacity
        gifSpeed = a.gifSpeed
        videoMuted = a.videoMuted
    }

    func asMediaAdjust() -> MediaAdjust {
        var a = MediaAdjust()
        a.rotationDegrees = rotationDegrees
        a.flipHorizontal = flipHorizontal
        a.flipVertical = flipVertical
        a.scaleMode = ScaleMode(rawValue: scaleMode) ?? .fill
        a.zoom = zoom
        a.offsetX = offsetX
        a.offsetY = offsetY
        a.brightness = brightness
        a.contrast = contrast
        a.saturation = saturation
        a.hueDegrees = hueDegrees
        a.tintEnabled = tintEnabled
        a.tintColor = CodableColor(r: tintR, g: tintG, b: tintB, a: 1)
        a.tintStrength = tintStrength
        a.backgroundColor = CodableColor(r: bgR, g: bgG, b: bgB, a: 1)
        a.mediaOpacity = mediaOpacity
        a.gifSpeed = gifSpeed
        a.videoMuted = videoMuted
        return a
    }
}

private struct PersistedHUD: Codable {
    var showHUD: Bool
    var showCPU: Bool
    var showRAM: Bool
    var showTemp: Bool
    var accentR: Double
    var accentG: Double
    var accentB: Double

    init(_ p: HUDPrefs) {
        showHUD = p.showHUD
        showCPU = p.showCPU
        showRAM = p.showRAM
        showTemp = p.showTemp
        accentR = p.accent.r
        accentG = p.accent.g
        accentB = p.accent.b
    }

    func asHUD() -> HUDPrefs {
        var p = HUDPrefs()
        p.showHUD = showHUD
        p.showCPU = showCPU
        p.showRAM = showRAM
        p.showTemp = showTemp
        p.accent = CodableColor(r: accentR, g: accentG, b: accentB, a: 1)
        return p
    }
}
