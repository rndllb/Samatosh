import SwiftUI
import AppKit

struct MediaAdjustPanel: View {
    @EnvironmentObject private var model: AppModel
    @State private var showAdvanced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeader(
                title: "Adjust",
                subtitle: "Matches what you see in the preview"
            )

            orientationCard
            frameCard

            DisclosureGroup("Color & playback", isExpanded: $showAdvanced) {
                VStack(alignment: .leading, spacing: 14) {
                    colorBlock
                    playbackBlock
                }
                .padding(.top, 10)
            }
            .font(.subheadline.weight(.medium))

            HStack {
                Button("Reset") { model.resetAdjust() }
                    .buttonStyle(.bordered)
                Spacer()
                Text("Updates live on the cooler")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var orientationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Orientation")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                ForEach([0, 90, 180, 270], id: \.self) { deg in
                    Button("\(deg)°") {
                        model.updateAdjust { $0.rotationDegrees = deg }
                    }
                    .buttonStyle(.bordered)
                    .tint(model.mediaAdjust.rotationDegrees == deg ? SamatoshTheme.accent : nil)
                }
                Spacer(minLength: 8)
                Button {
                    model.updateAdjust { $0.flipHorizontal.toggle() }
                } label: {
                    Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                }
                .buttonStyle(.bordered)
                .tint(model.mediaAdjust.flipHorizontal ? SamatoshTheme.accent : nil)
                .help("Flip horizontal")

                Button {
                    model.updateAdjust { $0.flipVertical.toggle() }
                } label: {
                    Image(systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down")
                }
                .buttonStyle(.bordered)
                .tint(model.mediaAdjust.flipVertical ? SamatoshTheme.accent : nil)
                .help("Flip vertical")
            }

            Picker("Fit", selection: Binding(
                get: { model.mediaAdjust.scaleMode },
                set: { mode in model.updateAdjust { $0.scaleMode = mode } }
            )) {
                ForEach(ScaleMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SamatoshTheme.cardBackground, in: RoundedRectangle(cornerRadius: SamatoshTheme.corner))
    }

    private var frameCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Frame")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            adjustSlider("Zoom", value: model.mediaAdjust.zoom, range: 0.5...3.0, format: "%.2f×") { v in
                model.updateAdjust { $0.zoom = v }
            }
            adjustSlider("Pan X", value: model.mediaAdjust.offsetX, range: -1...1, format: "%.2f") { v in
                model.updateAdjust { $0.offsetX = v }
            }
            adjustSlider("Pan Y", value: model.mediaAdjust.offsetY, range: -1...1, format: "%.2f") { v in
                model.updateAdjust { $0.offsetY = v }
            }
            adjustSlider("Opacity", value: model.mediaAdjust.mediaOpacity, range: 0...1, format: "%.0f%%", scale: 100) { v in
                model.updateAdjust { $0.mediaOpacity = v }
            }
            HStack {
                Text("Backdrop").font(.subheadline)
                Spacer()
                ColorPicker("", selection: Binding(
                    get: { Color(nsColor: model.mediaAdjust.backgroundColor.nsColor) },
                    set: { c in model.updateAdjust { $0.backgroundColor = CodableColor(NSColor(c)) } }
                ), supportsOpacity: false)
                .labelsHidden()
                .frame(width: 36)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SamatoshTheme.cardBackground, in: RoundedRectangle(cornerRadius: SamatoshTheme.corner))
    }

    private var colorBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            adjustSlider("Brightness", value: model.mediaAdjust.brightness, range: -0.5...0.5, format: "%+.2f") { v in
                model.updateAdjust { $0.brightness = v }
            }
            adjustSlider("Contrast", value: model.mediaAdjust.contrast, range: 0.5...2.0, format: "%.2f") { v in
                model.updateAdjust { $0.contrast = v }
            }
            adjustSlider("Saturation", value: model.mediaAdjust.saturation, range: 0...2, format: "%.2f") { v in
                model.updateAdjust { $0.saturation = v }
            }
            adjustSlider("Hue", value: model.mediaAdjust.hueDegrees, range: -180...180, format: "%.0f°") { v in
                model.updateAdjust { $0.hueDegrees = v }
            }
            Toggle("Tint", isOn: Binding(
                get: { model.mediaAdjust.tintEnabled },
                set: { on in model.updateAdjust { $0.tintEnabled = on } }
            ))
            if model.mediaAdjust.tintEnabled {
                HStack {
                    ColorPicker("Color", selection: Binding(
                        get: { Color(nsColor: model.mediaAdjust.tintColor.nsColor) },
                        set: { c in model.updateAdjust { $0.tintColor = CodableColor(NSColor(c)) } }
                    ), supportsOpacity: false)
                    adjustSlider("Strength", value: model.mediaAdjust.tintStrength, range: 0...1, format: "%.0f%%", scale: 100) { v in
                        model.updateAdjust { $0.tintStrength = v }
                    }
                }
            }
        }
    }

    private var playbackBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            adjustSlider(
                model.selectedTheme?.isVideo == true ? "Video speed" : "GIF speed",
                value: model.mediaAdjust.gifSpeed,
                range: 0.25...4,
                format: "%.2f×"
            ) { v in
                model.updateAdjust { $0.gifSpeed = v }
            }
            if model.selectedTheme?.isVideo == true {
                Toggle("Mute video", isOn: Binding(
                    get: { model.mediaAdjust.videoMuted },
                    set: { on in model.updateAdjust { $0.videoMuted = on } }
                ))
            }
        }
    }

    private func adjustSlider(
        _ title: String,
        value: Double,
        range: ClosedRange<Double>,
        format: String,
        scale: Double = 1,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(String(format: format, value * scale))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(get: { value }, set: { onChange($0) }),
                in: range
            )
            .tint(SamatoshTheme.accent)
        }
    }
}

struct HUDOptionsPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(
                title: "Overlay",
                subtitle: "Sensor HUD drawn on top of your media"
            )

            VStack(alignment: .leading, spacing: 12) {
                Toggle("Show sensor HUD", isOn: Binding(
                    get: { model.hudPrefs.showHUD },
                    set: { on in model.updateHUD { $0.showHUD = on } }
                ))
                .toggleStyle(.switch)
                .tint(SamatoshTheme.accent)

                Group {
                    Toggle("CPU usage", isOn: Binding(
                        get: { model.hudPrefs.showCPU },
                        set: { on in model.updateHUD { $0.showCPU = on } }
                    ))
                    Toggle("Memory", isOn: Binding(
                        get: { model.hudPrefs.showRAM },
                        set: { on in model.updateHUD { $0.showRAM = on } }
                    ))
                    Toggle("CPU temperature", isOn: Binding(
                        get: { model.hudPrefs.showTemp },
                        set: { on in model.updateHUD { $0.showTemp = on } }
                    ))
                    HStack {
                        Text("Accent color")
                        Spacer()
                        ColorPicker("", selection: Binding(
                            get: { Color(nsColor: model.hudPrefs.accent.nsColor) },
                            set: { c in model.updateHUD { $0.accent = CodableColor(NSColor(c)) } }
                        ), supportsOpacity: false)
                        .labelsHidden()
                        .frame(width: 36)
                    }
                }
                .disabled(!model.hudPrefs.showHUD)

                Divider().padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Live sensors")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    sensorRow("CPU", String(format: "%.0f%%", model.sensors.cpuLoadPercent))
                    sensorRow(
                        "RAM",
                        String(
                            format: "%.0f%% · %.1f / %.0f GB",
                            model.sensors.memoryUsedPercent,
                            model.sensors.memoryUsedGB,
                            model.sensors.memoryTotalGB
                        )
                    )
                    if let t = model.sensors.cpuTempC {
                        sensorRow("Temp", String(format: "%.0f°C", t))
                    } else {
                        sensorRow("Temp", "Unavailable")
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SamatoshTheme.cardBackground, in: RoundedRectangle(cornerRadius: SamatoshTheme.corner))
        }
    }

    private func sensorRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.body.monospacedDigit())
        }
        .font(.subheadline)
    }
}
