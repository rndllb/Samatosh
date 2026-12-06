import SwiftUI
import AppKit

enum SamatoshTheme {
    /// Azure from the Samatosh mark (#0D7BDC)
    static let accentNS = NSColor(srgbRed: 0.051, green: 0.482, blue: 0.863, alpha: 1)
    static let accent = Color(nsColor: accentNS)
    static let previewSize: CGFloat = 280
    static let railWidth: CGFloat = 320
    static let corner: CGFloat = 12
    static let thumb: CGFloat = 76

    static var windowBackground: Color {
        Color(nsColor: .windowBackgroundColor)
    }

    static var cardBackground: Color {
        Color(nsColor: .controlBackgroundColor)
    }
}

enum MainTab: String, CaseIterable, Identifiable {
    case library = "Library"
    case adjust = "Adjust"
    case overlay = "Overlay"
    case device = "Device"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .library: return "photo.on.rectangle.angled"
        case .adjust: return "slider.horizontal.3"
        case .overlay: return "circle.dashed"
        case .device: return "cpu"
        }
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.title3.weight(.semibold))
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StatusChip: View {
    let connected: Bool
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(connected ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.quaternary.opacity(0.5), in: Capsule())
    }
}

struct LabeledValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: String
    var scale: Double = 1
    var onEditingEnded: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.subheadline)
                Spacer()
                Text(String(format: format, value * scale))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range, onEditingChanged: { editing in
                if !editing { onEditingEnded?() }
            })
        }
    }
}
