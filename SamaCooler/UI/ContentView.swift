import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab: MainTab = .library
    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            previewRail
                .frame(width: SamatoshTheme.railWidth)
                .padding(20)

            Divider()

            VStack(spacing: 0) {
                tabBar
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                Divider()

                ScrollView {
                    tabContent
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(SamatoshTheme.windowBackground)
        .tint(SamatoshTheme.accent)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDrop)
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(SamatoshTheme.accent, lineWidth: 3)
                    .padding(10)
                    .overlay(
                        Text("Drop media to add")
                            .font(.title3.weight(.semibold))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .background(.ultraThinMaterial, in: Capsule())
                    )
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Preview rail

    private var previewRail: some View {
        VStack(spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Samatosh")
                        .font(.title2.weight(.bold))
                    Text(model.preferredProduct.shortLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.9))
                    .frame(width: SamatoshTheme.previewSize, height: SamatoshTheme.previewSize)
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 8)

                if let preview = model.previewImage {
                    Image(nsImage: preview)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: SamatoshTheme.previewSize, height: SamatoshTheme.previewSize)
                        .clipShape(Circle())
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 28))
                            .foregroundStyle(.tertiary)
                        Text("Add media")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            StatusChip(connected: model.isConnected, text: model.statusText)

            if let theme = model.selectedTheme {
                Text(themeLabel(theme))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if let err = model.lastError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(spacing: 8) {
                Button {
                    if model.isConnected { model.disconnect() } else { model.connect() }
                } label: {
                    Text(model.isConnected ? "Disconnect" : "Connect")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(SamatoshTheme.accent)
                .keyboardShortcut("k", modifiers: [.command])
                .controlSize(.large)

                HStack(spacing: 8) {
                    Button("Screen On") { model.screenOn() }
                        .frame(maxWidth: .infinity)
                    Button("Screen Off") { model.screenOff() }
                        .frame(maxWidth: .infinity)
                }
                .disabled(!model.isConnected)
                .controlSize(.regular)
            }

            Toggle(isOn: $model.pushEnabled) {
                Text("Live push")
                    .font(.subheadline)
            }
            .toggleStyle(.switch)
            .tint(SamatoshTheme.accent)

            Spacer(minLength: 0)
        }
    }

    // MARK: - Tabs

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(MainTab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    Label(item.rawValue, systemImage: item.systemImage)
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(tab == item ? .semibold : .regular))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            tab == item ? SamatoshTheme.accent.opacity(0.18) : Color.clear,
                            in: Capsule()
                        )
                        .foregroundStyle(tab == item ? SamatoshTheme.accent : .secondary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .library:
            libraryTab
        case .adjust:
            MediaAdjustPanel()
        case .overlay:
            HUDOptionsPanel()
        case .device:
            deviceTab
        }
    }

    // MARK: - Library

    private var libraryTab: some View {
        VStack(alignment: .leading, spacing: 22) {
            SectionHeader(
                title: "Library",
                subtitle: "Drop files anywhere, or add from disk"
            )

            HStack(spacing: 10) {
                Button {
                    model.importMedia()
                } label: {
                    Label("Add media", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(SamatoshTheme.accent)
                .keyboardShortcut("o", modifiers: [.command])
                .controlSize(.large)

                if model.selectedTheme?.isCustom == true {
                    Button("Delete selected", role: .destructive) {
                        model.deleteSelectedCustom()
                    }
                    .buttonStyle(.bordered)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("My media")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                if model.customThemes.isEmpty {
                    emptyLibrary
                } else {
                    mediaGrid(items: model.customThemes, showBadge: true)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Built-in themes")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                mediaGrid(items: model.bundledThemes, showBadge: false)
            }
        }
    }

    private var emptyLibrary: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.and.arrow.down")
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text("No custom media yet")
                .font(.subheadline.weight(.medium))
            Text("PNG, JPG, GIF, WEBP, HEIC, MP4, MOV")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(SamatoshTheme.cardBackground, in: RoundedRectangle(cornerRadius: SamatoshTheme.corner))
    }

    // MARK: - Device

    private var deviceTab: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeader(
                title: "Device",
                subtitle: "Connection, brightness, and cooler model"
            )

            VStack(alignment: .leading, spacing: 14) {
                Text("Cooler")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Model", selection: Binding(
                    get: { model.preferredProduct },
                    set: { model.setPreferredProduct($0) }
                )) {
                    ForEach(SamaProduct.allCases) { product in
                        Text(product.rawValue).tag(product)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text("Q60 and Q70 share the same 480×480 Turing panel.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SamatoshTheme.cardBackground, in: RoundedRectangle(cornerRadius: SamatoshTheme.corner))

            VStack(alignment: .leading, spacing: 14) {
                Text("Display")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                LabeledValueSlider(
                    title: "Brightness",
                    value: $model.brightness,
                    range: 0...100,
                    format: "%.0f%%",
                    onEditingEnded: { model.applyBrightness() }
                )

                LabeledValueSlider(
                    title: "Push rate",
                    value: Binding(
                        get: { model.fps },
                        set: { model.setFPS($0) }
                    ),
                    range: 0.5...12,
                    format: "%.1f FPS"
                )

                if !model.connectedPath.isEmpty {
                    labeledDetail("Port", model.connectedPath)
                }
                if !model.displayID.isEmpty {
                    labeledDetail("HELLO", model.displayID)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SamatoshTheme.cardBackground, in: RoundedRectangle(cornerRadius: SamatoshTheme.corner))

            VStack(alignment: .leading, spacing: 10) {
                Text("Test pattern")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach([
                        ("Red", NSColor.red),
                        ("Green", NSColor.green),
                        ("Blue", NSColor.blue),
                        ("Black", NSColor.black)
                    ], id: \.0) { name, color in
                        Button(name) { model.solidTest(color: color) }
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(!model.isConnected)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SamatoshTheme.cardBackground, in: RoundedRectangle(cornerRadius: SamatoshTheme.corner))
        }
    }

    private func labeledDetail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospaced())
                .textSelection(.enabled)
        }
    }

    // MARK: - Media grid

    private func mediaGrid(items: [ThemeItem], showBadge: Bool) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: SamatoshTheme.thumb), spacing: 10)], spacing: 10) {
            ForEach(items) { theme in
                Button {
                    model.selectTheme(theme.id)
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        Image(nsImage: theme.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: SamatoshTheme.thumb, height: SamatoshTheme.thumb)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(
                                        model.selectedThemeID == theme.id ? SamatoshTheme.accent : Color.clear,
                                        lineWidth: 2.5
                                    )
                            )
                        if showBadge {
                            if theme.isVideo {
                                badge("VID")
                            } else if theme.isAnimated {
                                badge("GIF")
                            }
                        }
                    }
                    .contextMenu {
                        if theme.isCustom {
                            Button("Delete", role: .destructive) {
                                model.deleteCustom(theme.id)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .help(theme.name)
            }
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption2.bold())
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.black.opacity(0.7), in: Capsule())
            .foregroundStyle(.white)
            .padding(5)
    }

    private func themeLabel(_ theme: ThemeItem) -> String {
        switch theme.kind {
        case .customVideo: return "\(theme.name) · Video"
        case .customGIF: return "\(theme.name) · GIF · \(theme.frames.count) frames"
        default: return theme.name
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let data = item as? Data {
                        url = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let u = item as? URL {
                        url = u
                    } else {
                        url = nil
                    }
                    guard let url else { return }
                    DispatchQueue.main.async {
                        model.importURLs([url])
                        tab = .library
                    }
                }
            }
        }
        return handled
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Auto-connect on launch", isOn: $model.autoConnect)
                    .onChange(of: model.autoConnect) { _, value in
                        UserDefaults.standard.set(value, forKey: "autoConnect")
                    }
                Toggle("Live push to cooler", isOn: $model.pushEnabled)
            }
            Section("Cooler") {
                Picker("Model", selection: Binding(
                    get: { model.preferredProduct },
                    set: { model.setPreferredProduct($0) }
                )) {
                    ForEach(SamaProduct.allCases) { product in
                        Text(product.displayName).tag(product)
                    }
                }
                LabeledContent("Panel", value: "\(model.panelProfile.width)×\(model.panelProfile.height)")
            }
            Section("Library") {
                LabeledContent("Custom", value: "\(model.customThemes.count)")
                LabeledContent("Built-in", value: "\(model.bundledThemes.count)")
                Button("Open media folder") {
                    NSWorkspace.shared.open(MediaLibrary.rootURL)
                }
                Button("Reset media adjustments") { model.resetAdjust() }
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

struct MenuBarView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.statusText)
            Text(String(format: "CPU %.0f%% · RAM %.0f%%", model.sensors.cpuLoadPercent, model.sensors.memoryUsedPercent))
                .foregroundStyle(.secondary)
            Divider()
            Button("Add media…") { model.importMedia() }
            Button(model.isConnected ? "Disconnect" : "Connect") {
                if model.isConnected { model.disconnect() } else { model.connect() }
            }
            Button("Screen Off") { model.screenOff() }
                .disabled(!model.isConnected)
            Button("Screen On") { model.screenOn() }
                .disabled(!model.isConnected)
            Divider()
            Button("Quit Samatosh") { NSApp.terminate(nil) }
        }
        .padding(4)
    }
}
