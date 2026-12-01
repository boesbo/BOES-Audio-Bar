import ServiceManagement
import SwiftUI

struct AudioSettingsView: View {
    @ObservedObject var model: AudioBarModel
    @ObservedObject var keys: VolumeKeys
    private var language: AppLanguage { model.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button { model.showingSettings = false } label: {
                    Image(systemName: "chevron.backward").frame(width: 20, height: 20)
                }
                .buttonStyle(.borderless)
                .help(language.text("Back to audio controls"))
                .accessibilityLabel(language.text("Back to audio controls"))
                Text(language.text("Settings")).font(.headline)
            }
            Divider()

            VStack(alignment: .leading, spacing: 7) {
                Label(language.text("Language"), systemImage: "globe").fontWeight(.semibold)
                Picker(language.text("Language"), selection: $model.language) {
                    ForEach(AppLanguage.allCases, id: \.self) { choice in
                        Text(verbatim: choice.name).tag(choice)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }
            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Toggle(language.text("Open at Login"),
                       isOn: Binding(get: { model.loginEnabled }, set: { model.setLogin($0) }))
                Toggle(language.text("Show in Dock"),
                       isOn: Binding(get: { model.dockVisible }, set: { model.setDockVisible($0) }))
            }
            .toggleStyle(.checkbox)
            if model.loginNeedsApproval {
                Button(language.text("Open Login Items Settings")) { SMAppService.openSystemSettingsLoginItems() }
                    .controlSize(.small)
            }
            if let error = model.settingsError {
                Text(language.text(error)).font(.caption).foregroundStyle(.secondary)
            }
            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Label(language.text("Permissions"), systemImage: "hand.raised").fontWeight(.semibold)
                permissionRow(language.text("Accessibility"), granted: keys.permissions.accessibilityGranted) {
                    keys.openAccessibilitySettings()
                }
                if let monitoring = keys.permissions.inputMonitoringGranted {
                    permissionRow(language.text("Input Monitoring"), granted: monitoring) {
                        keys.openInputMonitoringSettings()
                    }
                }
            }
        }
        .font(.subheadline)
    }

    private func permissionRow(_ title: String, granted: Bool, open: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(language.text(granted ? "Granted" : "Permission required"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(language.text("Open"), action: open)
                .controlSize(.small)
                .accessibilityLabel(language.text("Open \(title)"))
        }
    }
}

struct AboutView: View {
    @ObservedObject var model: AudioBarModel
    let icon: NSImage?
    static let repository = URL(string: "https://github.com/boesbo/BOES-Audio-Bar")!

    var body: some View {
        let language = model.language
        VStack(spacing: 8) {
            if let icon {
                Image(nsImage: icon).resizable().frame(width: 64, height: 64).accessibilityHidden(true)
            }
            Text(verbatim: "BOES Audio Bar").font(.headline)
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
               let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String {
                let number = "\(version) (\(build))"
                Text(language.text("Version \(number)")).font(.caption).foregroundStyle(.secondary)
            }
            Text(language.text("Developed by Boes")).fontWeight(.semibold)
            Text(language.text("Choose speakers, headphones and a microphone from the menu bar. Adjust output volume and microphone level, including speaker volume on the LG UltraWide 34WP75CP-B."))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Link(language.text("View on GitHub"), destination: Self.repository)
        }
        .font(.callout)
        .frame(width: 280)
        .padding(20)
        .environment(\.locale, language.locale)
    }
}
