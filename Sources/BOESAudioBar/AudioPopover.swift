import ServiceManagement
import SwiftUI

@MainActor
struct AudioPopover: View {
    @ObservedObject var model: AudioBarModel
    @ObservedObject var lg: LGVolume
    @ObservedObject var keys: VolumeKeys
    let showAbout: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("BOES Audio Bar")
                .font(.headline)
            Divider()

            devices("Uscita", icon: "speaker.wave.2", devices: model.outputs, selected: model.outputID, direction: .output)
            outputVolume
            Divider()
            devices("Ingresso", icon: "mic", devices: model.inputs, selected: model.inputID, direction: .input)
            inputVolume

            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Toggle("Avvia al login", isOn: Binding(get: { model.loginEnabled }, set: { model.setLogin($0) }))
                .toggleStyle(.switch).controlSize(.small)
            if model.loginNeedsApproval {
                Button("Apri impostazioni Elementi login") { SMAppService.openSystemSettingsLoginItems() }
                    .controlSize(.small)
            }
            permissionSection
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Button("Informazioni su BOES Audio Bar", action: showAbout)
                    Button(model.dockVisible ? "Nascondi dal Dock" : "Mostra nel Dock") {
                        model.setDockVisible(!model.dockVisible)
                    }
                }
                .buttonStyle(.borderless)
                .font(.caption)
                Spacer()
                Button("Esci") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Termina BOES Audio Bar")
            }
        }
        .padding(14)
        .frame(width: 336)
    }

    private var permissionSection: some View {
        DisclosureGroup("Permessi") {
            VStack(alignment: .leading, spacing: 6) {
                permissionRow("Accessibilità", granted: keys.permissions.accessibilityGranted) {
                    keys.openAccessibilitySettings()
                }
                if let monitoring = keys.permissions.inputMonitoringGranted {
                    permissionRow("Monitoraggio input", granted: monitoring) {
                        keys.openInputMonitoringSettings()
                    }
                }
            }
            .padding(.top, 6)
        }
        .font(.subheadline)
    }

    private func permissionRow(_ title: String, granted: Bool, open: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(granted ? "Concesso" : "Da autorizzare")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Apri", action: open)
                .controlSize(.small)
                .accessibilityLabel("Apri \(title)")
        }
    }

    private func devices(_ title: String, icon: String, devices: [AudioEndpoint], selected: UInt32,
                         direction: AudioDirection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
            if devices.isEmpty {
                Text("Nessun dispositivo disponibile").font(.caption).foregroundStyle(.secondary)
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
                        Text(device.name).lineLimit(1)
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
            Text("Volume regolabile sul dispositivo").font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var inputVolume: some View {
        if model.inputLevel != nil {
            HStack(spacing: 8) {
                Image(systemName: "mic").accessibilityHidden(true)
                levelSlider(
                    "Livello del microfono",
                    value: Binding(get: { (model.inputLevel ?? 0) * 100 }, set: { model.setInputLevel($0 / 100) })
                )
                Image(systemName: "mic.fill").accessibilityHidden(true)
            }
            .font(.subheadline)
        } else if model.inputID != 0 {
            Text("Questo microfono non espone un livello regolabile a macOS.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var lgControls: some View {
        switch lg.status {
        case .idle:
            EmptyView()
        case .checking:
            Text("Collegamento all’LG…").font(.caption).foregroundStyle(.secondary)
        case .ready:
            outputSlider(
                value: Binding(
                    get: { Double(lg.controlLevel.hardwareLevel) },
                    set: { lg.setLevel(Int($0.rounded())) }
                ),
                muted: lg.controlLevel.isMuted, toggleMute: { lg.toggleMute() }
            )
        case .failed(let reason):
            Text(reason)
                .font(.caption).foregroundStyle(.secondary)
            Button("Riprova") { model.refreshDevices(recheckLG: true) }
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
                .help(muted ? "Riattiva audio" : "Silenzia audio")
                .accessibilityLabel(muted ? "Riattiva audio" : "Silenzia audio")
            } else {
                Image(systemName: "speaker.fill").accessibilityHidden(true)
            }
            levelSlider("Volume di uscita", value: value)
            Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
        }
        .font(.subheadline)
    }

    private func levelSlider(_ title: String, value: Binding<Double>) -> some View {
        Slider(value: value, in: 0...100) { Text(title) }
            .labelsHidden()
            .tint(.primary)
            .accessibilityValue(Text("\(Int(value.wrappedValue.rounded()))%"))
    }
}
