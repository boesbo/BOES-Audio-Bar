import Combine
import Foundation
import LGDDC

enum VolumeKey: UInt32 {
    case up = 0
    case down = 1
    case mute = 7
}

struct LGVolumeLevel: Codable, Equatable, Sendable {
    static let keyStep = 5

    let level: Int
    let isMuted: Bool

    init(_ level: Int, muted: Bool = false) {
        self.level = min(100, max(0, level))
        isMuted = muted
    }

    var hardwareLevel: UInt8 { isMuted ? 0 : UInt8(level) }

    func updatedFromMonitor(_ value: Int) -> Self {
        if value == 0 && isMuted { return self }
        return Self(value)
    }

    func pressing(_ key: VolumeKey) -> Self {
        switch key {
        case .up: Self(level + Self.keyStep)
        case .down: Self(level - Self.keyStep)
        case .mute: Self(level, muted: !isMuted)
        }
    }
}

struct LGTarget: Equatable, Sendable {
    let audioDevice: UInt32
    let display: UInt32
}

struct LGVolumeHardware: Sendable {
    var currentOutput: @Sendable () -> UInt32 = { AudioHardware.defaultDevice(.output) }
    var probe: @Sendable (UInt32, Bool) -> (available: Bool, level: Int?) = { display, readLevel in
        var level: CInt = -1
        let available = readLevel ? BOESLGProbeVolume(display, &level) : BOESLGProbeVolume(display, nil)
        return (available, level >= 0 ? Int(level) : nil)
    }
    var write: @Sendable (UInt32, UInt8) -> Bool = { BOESLGWriteVolume($0, $1) }
}

@MainActor
final class LGVolume: ObservableObject {
    enum Status: Equatable {
        case idle, checking, ready, failed(String)
    }

    @Published private(set) var status = Status.idle
    @Published private var visibleLevel: LGVolumeLevel?
    var onKeyApplied: ((LGVolumeLevel, UInt32) -> Void)?

    var controlLevel: LGVolumeLevel { visibleLevel ?? LGVolumeLevel(30) }

    private struct Request: Sendable {
        let target: LGTarget
        let revision: Int
        let level: LGVolumeLevel
        let showsFeedback: Bool
    }

    private enum WriteResult: Sendable { case sent, inactive, failed }

    private static let preferenceKey = "LGVolumeState"
    private let defaults: UserDefaults
    private let hardware: LGVolumeHardware
    private let worker = OperationQueue()
    private var target: LGTarget?
    private var revision = 0
    private var storedLevel: LGVolumeLevel?
    private var inFlight: Request?
    private var pending: Request?
    private var displayWithoutReadback: UInt32?

    init(defaults: UserDefaults = .standard, hardware: LGVolumeHardware = LGVolumeHardware()) {
        self.defaults = defaults
        self.hardware = hardware
        worker.name = "com.boes.audiobar.ddc"
        worker.qualityOfService = .userInitiated
        worker.maxConcurrentOperationCount = 1
        let current = defaults.data(forKey: Self.preferenceKey)
        if let data = current ?? defaults.data(forKey: "LGLastVolume"),
           let saved = try? JSONDecoder().decode(LGVolumeLevel.self, from: data),
           (0...100).contains(saved.level),
           // The old manual field defaulted to zero before a volume command had been sent.
           current != nil || saved.level > 0 || saved.isMuted {
            storedLevel = saved
            visibleLevel = saved
        }
    }

    func use(_ next: LGTarget?, recheck: Bool = false) {
        if recheck { displayWithoutReadback = nil }
        if next == target {
            // Screen notifications can arrive in bursts, even while the user is adjusting volume.
            guard recheck, next != nil, status != .checking, inFlight == nil else { return }
        }
        worker.cancelAllOperations()
        target = next
        revision += 1
        let checkRevision = revision
        inFlight = nil
        pending = nil
        status = next == nil ? .idle : .checking
        updateVisibleLevel()
        guard let next else { return }
        let shouldRead = next.display != displayWithoutReadback

        worker.addOperation { [weak self, hardware] in
            let result = hardware.probe(next.display, shouldRead)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.revision == checkRevision else { return }
                if let actual = result.level {
                    self.remember(self.controlLevel.updatedFromMonitor(actual))
                    self.updateVisibleLevel()
                } else if result.available && shouldRead {
                    self.displayWithoutReadback = next.display
                }
                self.status = result.available ? .ready : .failed("Collegamento al controllo volume LG non disponibile.")
            }
        }
    }

    func setLevel(_ level: Int) {
        request(LGVolumeLevel(level))
    }

    func toggleMute() {
        request(controlLevel.pressing(.mute))
    }

    func handle(_ key: VolumeKey, down: Bool, repeated: Bool) -> Bool {
        if !down || (key == .mute && repeated) {
            return activeTarget != nil
        }
        return request(controlLevel.pressing(key), showsFeedback: true)
    }

    private var activeTarget: LGTarget? {
        guard status == .ready, let target, hardware.currentOutput() == target.audioDevice else { return nil }
        return target
    }

    @discardableResult
    private func request(_ level: LGVolumeLevel, showsFeedback: Bool = false) -> Bool {
        guard let target = activeTarget else { return false }
        if level == visibleLevel {
            if showsFeedback && level == storedLevel { onKeyApplied?(level, target.display) }
            return true
        }
        pending = Request(target: target, revision: revision, level: level, showsFeedback: showsFeedback)
        sendPending()
        updateVisibleLevel()
        return true
    }

    private func sendPending() {
        guard inFlight == nil, let request = pending else { return }
        pending = nil
        inFlight = request

        worker.addOperation { [weak self, hardware] in
            let result: WriteResult
            if hardware.currentOutput() != request.target.audioDevice {
                result = .inactive
            } else {
                let sent = hardware.write(request.target.display, request.level.hardwareLevel)
                result = sent ? .sent : .failed
            }
            DispatchQueue.main.async { [weak self] in
                self?.complete(request, with: result)
            }
        }
    }

    private func complete(_ request: Request, with result: WriteResult) {
        // A write already on the wire can finish after a switch. Remember the physical level
        // for docks without readback, but only the current route owns the controls and HUD.
        if result == .sent { remember(request.level) }
        guard request.revision == revision else {
            updateVisibleLevel()
            return
        }
        inFlight = nil
        switch result {
        case .sent:
            if request.showsFeedback && activeTarget != nil {
                onKeyApplied?(request.level, request.target.display)
            }
        case .failed:
            status = .failed("Il monitor non ha ricevuto il comando del volume.")
            pending = nil
        case .inactive:
            pending = nil
        }
        sendPending()
        updateVisibleLevel()
    }

    private func remember(_ level: LGVolumeLevel) {
        storedLevel = level
        if let data = try? JSONEncoder().encode(level) {
            defaults.set(data, forKey: Self.preferenceKey)
        }
    }

    private func updateVisibleLevel() {
        visibleLevel = pending?.level ?? inFlight?.level ?? storedLevel
    }
}
