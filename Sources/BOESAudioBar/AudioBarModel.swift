import AppKit
import Combine
import CoreAudio
import LGDDC
import ServiceManagement

@MainActor
final class AudioBarModel: ObservableObject {
    @Published private(set) var inputs: [AudioEndpoint] = []
    @Published private(set) var outputs: [AudioEndpoint] = []
    @Published private(set) var inputID: AudioDeviceID = 0
    @Published private(set) var outputID: AudioDeviceID = 0
    @Published private(set) var lgSelected = false
    @Published private(set) var nativeLevel: Double?
    @Published private(set) var nativeMuted: Bool?
    @Published private(set) var inputLevel: Double?
    @Published private(set) var loginEnabled = false
    @Published private(set) var loginNeedsApproval = false
    @Published private(set) var settingsError: String.LocalizationValue?
    @Published var showingSettings = false
    @Published private(set) var dockVisible = UserDefaults.standard.object(forKey: "ShowsInDock") as? Bool ?? true
    @Published private(set) var message: String.LocalizationValue?
    @Published var language = AppLanguage.preferred() {
        didSet { language.save() }
    }

    let lgVolume = LGVolume()
    private let volumeFeedback = LGVolumeFeedback()
    private var devices: AudioObservation?
    private var nativeChanges: AudioObservation?
    private var nativeOutput: NativeDeviceVolume?
    private var nativeInput: NativeDeviceVolume?
    private var inputChanges: AudioObservation?
    private(set) lazy var keys = VolumeKeys { [weak self] key, down, repeated in
        self?.lgVolume.handle(key, down: down, repeated: repeated) ?? false
    }

    func start() {
        lgVolume.onKeyApplied = { [weak self] level, display in
            guard let self else { return }
            volumeFeedback.show(level, on: display, language: language)
        }
        let selectors = [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice,
                         kAudioHardwarePropertyDefaultOutputDevice]
        devices = AudioObservation(AudioHardware.system, properties: selectors.map { AudioHardware.address($0) }) { [weak self] _ in
            self?.refreshDevices()
        }
        refreshMenu()
    }

    func stop() {
        keys.stop()
        lgVolume.use(nil)
        volumeFeedback.hide()
        devices = nil
        nativeChanges = nil
        inputChanges = nil
    }

    func refreshMenu() {
        refreshDevices()
        refreshLogin()
    }

    func refreshDevices(recheckLG: Bool = false) {
        let snapshot = AudioHardware.endpoints()
        let currentOutput = AudioHardware.defaultDevice(.output)
        let currentInput = AudioHardware.defaultDevice(.input)
        inputs = snapshot.inputs
        outputs = snapshot.outputs
        inputID = currentInput
        outputID = currentOutput

        let lgOutputs = outputs.filter(\.isLG)
        let display = lgOutputs.count == 1 && lgOutputs.first?.id == currentOutput ? BOESLGDisplayID() : 0
        let target = display == 0 ? nil : LGTarget(audioDevice: currentOutput, display: display)
        lgSelected = target != nil
        lgVolume.use(target, recheck: recheckLG)
        if target != nil {
            keys.startAutomatically()
        } else {
            keys.stop()
            volumeFeedback.hide()
        }

        // A Bluetooth profile change can keep the device ID and replace its volume controls.
        let reconfigure: @MainActor @Sendable () -> Void = { [weak self] in self?.refreshDevices() }
        let output = currentOutput == 0 || lgSelected ? nil : NativeDeviceVolume(device: currentOutput, direction: .output)
        if nativeOutput != output {
            nativeOutput = output
            nativeChanges = output?.observe(reconfigure: reconfigure) { [weak self] in
                self?.refreshNativeVolume()
            }
        }
        refreshNativeVolume()

        let input = currentInput == 0 ? nil : NativeDeviceVolume(device: currentInput, direction: .input)
        if nativeInput != input {
            nativeInput = input
            inputChanges = input?.observe(reconfigure: reconfigure) { [weak self] in
                self?.refreshInputVolume()
            }
        }
        refreshInputVolume()
    }

    func select(_ device: AudioDeviceID, direction: AudioDirection) {
        let available = direction == .output ? outputs : inputs
        let selected = available.contains { $0.id == device } && AudioHardware.select(device, direction: direction)
        message = selected ? nil : "macOS couldn’t switch devices."
        refreshDevices()
    }

    func setNativeLevel(_ level: Double) {
        guard let nativeOutput, AudioHardware.defaultDevice(.output) == nativeOutput.device else { return }
        message = nativeOutput.setLevel(level) ? nil : "Couldn’t change the output volume."
        refreshNativeVolume()
    }

    func toggleNativeMute() {
        guard let nativeOutput, AudioHardware.defaultDevice(.output) == nativeOutput.device else { return }
        message = nativeOutput.toggleMute() ? nil : "Couldn’t change the mute setting."
        refreshNativeVolume()
    }

    func setInputLevel(_ level: Double) {
        guard let nativeInput, AudioHardware.defaultDevice(.input) == nativeInput.device else { return }
        message = nativeInput.setLevel(level) ? nil : "Couldn’t change the microphone level."
        refreshInputVolume()
    }

    func setDockVisible(_ visible: Bool) {
        let policy: NSApplication.ActivationPolicy = visible ? .regular : .accessory
        guard NSApp.activationPolicy() == policy || NSApp.setActivationPolicy(policy) else {
            settingsError = "macOS couldn’t change Dock visibility."
            return
        }
        dockVisible = visible
        settingsError = nil
        UserDefaults.standard.set(visible, forKey: "ShowsInDock")
    }

    func setLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            settingsError = nil
        } catch {
            settingsError = "Couldn’t update Open at Login. \(error.localizedDescription)"
        }
        refreshLogin()
    }

    private func refreshLogin() {
        let status = SMAppService.mainApp.status
        loginNeedsApproval = status == .requiresApproval
        loginEnabled = status == .enabled || loginNeedsApproval
    }

    private func refreshNativeVolume() {
        nativeLevel = nativeOutput?.level
        nativeMuted = nativeOutput?.isMuted
    }

    private func refreshInputVolume() {
        inputLevel = nativeInput?.level
    }
}
