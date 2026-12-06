import Foundation

/// SAMA Q-series coolers that share the Turing Rev C 480×480 round LCD.
enum SamaProduct: String, CaseIterable, Identifiable, Codable {
    case q60 = "Q60"
    case q70 = "Q70"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .q60: return "SAMA Q60 i"
        case .q70: return "SAMA Q70"
        }
    }

    var shortLabel: String { "SAMA \(rawValue)" }

    /// Marketing size; both ship a 480×480 IPS round module.
    var screenInches: String {
        switch self {
        case .q60: return "2.1–2.8\""
        case .q70: return "2.8\""
        }
    }
}

/// Transport / geometry for a connected panel.
struct PanelProfile: Equatable {
    var product: SamaProduct
    var width: Int
    var height: Int
    /// Rev C 2" class size tag used in the bitmap header.
    var sizeTag: UInt16
    var sleepSerialHints: [String]
    var awakeSerialHints: [String]

    static let q60 = PanelProfile(
        product: .q60,
        width: 480,
        height: 480,
        sizeTag: 0x0E10,
        sleepSerialHints: ["CT21INCH"],
        awakeSerialHints: ["20080411"]
    )

    static let q70 = PanelProfile(
        product: .q70,
        width: 480,
        height: 480,
        sizeTag: 0x0E10,
        // Same Turing bridge re-enumeration as Q60 (shared SAMA Monitor for Q60/Q70).
        sleepSerialHints: ["CT21INCH"],
        awakeSerialHints: ["20080411"]
    )

    static func profile(for product: SamaProduct) -> PanelProfile {
        switch product {
        case .q60: return .q60
        case .q70: return .q70
        }
    }

    static var allQSeries: [PanelProfile] { [.q60, .q70] }

    /// Union of sleep/awake USB serial tokens we accept for Q-series panels.
    static var knownSleepHints: [String] {
        Array(Set(allQSeries.flatMap(\.sleepSerialHints))).sorted()
    }

    static var knownAwakeHints: [String] {
        Array(Set(allQSeries.flatMap(\.awakeSerialHints))).sorted()
    }

    var pixelCount: Int { width * height }
    var bgraFrameBytes: Int { pixelCount * 4 }
}

enum PanelProfileStore {
    private static let productKey = "preferredSamaProduct"

    static func loadPreferredProduct() -> SamaProduct {
        guard let raw = UserDefaults.standard.string(forKey: productKey),
              let product = SamaProduct(rawValue: raw) else {
            return .q60
        }
        return product
    }

    static func savePreferredProduct(_ product: SamaProduct) {
        UserDefaults.standard.set(product.rawValue, forKey: productKey)
    }
}
