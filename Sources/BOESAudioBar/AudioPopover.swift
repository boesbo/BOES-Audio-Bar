import SwiftUI

@MainActor
struct AudioPopover: View {
    @ObservedObject var model: AudioBarModel
    @ObservedObject var lg: LGVolume
    let showSettings: () -> Void
    let showAbout: () -> Void
    let updateSize: (CGSize) -> Void
    private var language: AppLanguage { model.language }

    var body: some View {
        Group {
            if model.showingSettings {
                AudioSettingsView(model: model, keys: model.keys)
            } else {
                audioControls
            }
        }
        .padding(14)
        .frame(width: 336)
        .fixedSize()
        .environment(\.locale, language.locale)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { updateSize($0) }
    }

    private var audioControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(verbatim: "BOES Audio Bar").font(.headline)
                Spacer()
                Button(action: showAbout) { Image(systemName: "info.circle") }
                    .buttonStyle(.borderless)
                    .help(language.text("About BOES Audio Bar"))
                    .accessibilityLabel(language.text("About BOES Audio Bar"))
                Button(action: showSettings) { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(",", modifiers: .command)
                    .help(language.text("Settings"))
                    .accessibilityLabel(language.text("Settings"))
            }
            Divider()

            devices(language.text("Output"), icon: "speaker.wave.2", devices: model.outputs, selected: model.outputID, direction: .output)
            outputVolume
            Divider()
            devices(language.text("Input"), icon: "mic", devices: model.inputs, selected: model.inputID, direction: .input)
            inputVolume

            if let message = model.message {
                Text(language.text(message)).font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Spacer()
                Button(language.text("Quit")) { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(language.text("Quit BOES Audio Bar"))
            }
        }
    }

    private func devices(_ title: String, icon: String, devices: [AudioEndpoint], selected: UInt32,
                         direction: AudioDirection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
            if devices.isEmpty {
                Text(language.text("No devices available")).font(.caption).foregroundStyle(.secondary)
            } else if devices.count <= 4 {
                deviceRows(devices, selected: selected, direction: direction)
            } else {
                ScrollView { deviceRows(devices, selected: selected, direction: direction) }
                    .frame(height: 116)
            }
        }
    }

    private func deviceRows(_ devices: [AudioEndpoint], selected: UInt32, direction: AudioDirection) -> some View {
        VStack(spacing: 2) {
            ForEach(devices) { device in
                let active = device.id == selected
                Button {
                    model.select(device.id, direction: direction)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.caption.bold())
                            .foregroundStyle(Color.accentColor)
                            .opacity(active ? 1 : 0)
                            .accessibilityHidden(true)
                            .frame(width: 13)
                        Text(verbatim: device.name).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 24)
                    .padding(.horizontal, 6)
                    .background(active ? Color.accentColor.opacity(0.10) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var outputVolume: some View {
        if model.lgSelected {
            lgControls
        } else if model.nativeLevel != nil {
            outputSlider(
                value: Binding(get: { (model.nativeLevel ?? 0) * 100 }, set: { model.setNativeLevel($0 / 100) }),
                muted: model.nativeMuted, toggleMute: { model.toggleNativeMute() }
            )
        } else if model.outputID != 0 {
            Text(language.text("Adjust the volume on the device.")).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var inputVolume: some View {
        if model.inputLevel != nil {
            HStack(spacing: 8) {
                Image(systemName: "mic").accessibilityHidden(true)
                levelSlider(
                    language.text("Microphone level"),
                    value: Binding(get: { (model.inputLevel ?? 0) * 100 }, set: { model.setInputLevel($0 / 100) })
                )
                .id(model.inputID)
                Image(systemName: "mic.fill").accessibilityHidden(true)
            }
            .font(.subheadline)
        } else if model.inputID != 0 {
            Text(language.text("This microphone’s level can’t be adjusted in macOS."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var lgControls: some View {
        switch lg.status {
        case .idle:
            EmptyView()
        case .checking:
            Text(language.text("Connecting to the LG monitor…")).font(.caption).foregroundStyle(.secondary)
        case .ready:
            outputSlider(
                value: Binding(
                    get: { Double(lg.controlLevel.hardwareLevel) },
                    set: { lg.setLevel(Int($0.rounded())) }
                ),
                muted: lg.controlLevel.isMuted, toggleMute: { lg.toggleMute() }
            )
        case .failed(let reason):
            Text(language.text(reason))
                .font(.caption).foregroundStyle(.secondary)
            Button(language.text("Try Again")) { model.refreshDevices(recheckLG: true) }
                .controlSize(.small)
        }
    }

    private func outputSlider(value: Binding<Double>, muted: Bool?, toggleMute: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            if let muted {
                Button(action: toggleMute) {
                    Image(systemName: muted ? "speaker.slash.fill" : "speaker.fill")
                }
                .buttonStyle(.borderless)
                .help(language.text(muted ? "Unmute" : "Mute"))
                .accessibilityLabel(language.text(muted ? "Unmute" : "Mute"))
            } else {
                Image(systemName: "speaker.fill").accessibilityHidden(true)
            }
            levelSlider(language.text("Output volume"), value: value)
                .id(model.outputID)
            Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
        }
        .font(.subheadline)
    }

    private func levelSlider(_ title: String, value: Binding<Double>) -> some View {
        AudioLevelSlider(title: title, value: value, language: language)
    }
}

private struct AudioLevelSlider: View {
    let title: String
    @Binding var value: Double
    let language: AppLanguage
    @State private var isEditing = false
    @State private var editingValue = 0.0

    private var displayedValue: Double { isEditing ? editingValue : value }

    var body: some View {
        Slider(value: Binding(
            get: { displayedValue },
            set: { level in
                editingValue = level
                value = level
            }
        ), in: 0...100, onEditingChanged: { editing in
            // Device notifications can report an earlier or quantized value during a drag.
            if editing { editingValue = value }
            isEditing = editing
        }) { Text(title) }
            .labelsHidden()
            .tint(.primary)
            .accessibilityValue(language.percent(Int(displayedValue.rounded())))
    }
}
