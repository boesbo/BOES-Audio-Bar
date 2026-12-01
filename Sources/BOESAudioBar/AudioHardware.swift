import AudioToolbox
import CoreAudio
import Foundation

enum AudioDirection {
    case input, output

    var scope: AudioObjectPropertyScope {
        self == .input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput
    }

    var defaultSelector: AudioObjectPropertySelector {
        self == .input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
    }
}

struct AudioEndpoint: Identifiable {
    let id: AudioDeviceID
    let name: String
    let manufacturer: String
    let transport: UInt32

    var isLG: Bool {
        name == "LG ULTRAWIDE" && manufacturer == "GSM" &&
            (transport == kAudioDeviceTransportTypeHDMI || transport == kAudioDeviceTransportTypeDisplayPort)
    }
}

enum AudioHardware {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func defaultDevice(_ direction: AudioDirection) -> AudioDeviceID {
        read(system, address(direction.defaultSelector), initial: AudioDeviceID(0)) ?? 0
    }

    @discardableResult
    static func select(_ device: AudioDeviceID, direction: AudioDirection) -> Bool {
        if defaultDevice(direction) == device {
            return true
        }
        return write(system, address(direction.defaultSelector), device)
    }

    static func endpoints() -> (inputs: [AudioEndpoint], outputs: [AudioEndpoint]) {
        let devices = address(kAudioHardwarePropertyDevices)
        let stride = MemoryLayout<AudioDeviceID>.stride
        guard let size = dataSize(system, devices), size > 0, Int(size).isMultiple(of: stride) else { return ([], []) }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / stride)
        var sizeRead = size
        var property = devices
        let status = ids.withUnsafeMutableBytes { bytes in
            AudioObjectGetPropertyData(system, &property, 0, nil, &sizeRead, bytes.baseAddress!)
        }
        guard status == noErr, sizeRead <= size, Int(sizeRead).isMultiple(of: stride) else { return ([], []) }

        var inputs: [AudioEndpoint] = []
        var outputs: [AudioEndpoint] = []
        for id in ids.prefix(Int(sizeRead) / stride) {
            guard read(id, address(kAudioDevicePropertyIsHidden), initial: UInt32(0)) != 1,
                  let name = string(id, kAudioObjectPropertyName) else { continue }
            let endpoint = AudioEndpoint(
                id: id, name: name,
                manufacturer: string(id, kAudioObjectPropertyManufacturer) ?? "",
                transport: read(id, address(kAudioDevicePropertyTransportType), initial: UInt32(0)) ?? 0
            )
            if (dataSize(id, address(kAudioDevicePropertyStreams, scope: AudioDirection.input.scope)) ?? 0) > 0 {
                inputs.append(endpoint)
            }
            if (dataSize(id, address(kAudioDevicePropertyStreams, scope: AudioDirection.output.scope)) ?? 0) > 0 {
                outputs.append(endpoint)
            }
        }
        return (sorted(inputs), sorted(outputs))
    }

    private static func sorted(_ endpoints: [AudioEndpoint]) -> [AudioEndpoint] {
        endpoints.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func read<T>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, initial: T) -> T? {
        var result = initial
        var property = address
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutableBytes(of: &result) { bytes in
            AudioObjectGetPropertyData(object, &property, 0, nil, &size, bytes.baseAddress!)
        }
        return status == noErr && size == MemoryLayout<T>.size ? result : nil
    }

    static func write<T>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ newValue: T) -> Bool {
        var value = newValue
        var property = address
        return withUnsafeBytes(of: &value) { bytes in
            AudioObjectSetPropertyData(object, &property, 0, nil, UInt32(bytes.count), bytes.baseAddress!) == noErr
        }
    }

    static func isSettable(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Bool {
        var property = address
        guard AudioObjectHasProperty(object, &property) else { return false }
        var settable = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(object, &property, &settable) == noErr && settable.boolValue
    }

    static func channelCount(_ device: AudioDeviceID, scope: AudioObjectPropertyScope) -> UInt32 {
        var property = address(kAudioDevicePropertyStreamConfiguration, scope: scope)
        let minimumSize = MemoryLayout<AudioBufferList>.size
        guard let capacity = dataSize(device, property), capacity >= minimumSize else { return 0 }
        var size = capacity
        let storage = UnsafeMutableRawPointer.allocate(
            byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { storage.deallocate() }
        guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, storage) == noErr,
              size >= minimumSize, size <= capacity else { return 0 }
        let buffers = UnsafeMutableAudioBufferListPointer(storage.assumingMemoryBound(to: AudioBufferList.self))
        let maxBuffers = 1 + (Int(size) - minimumSize) / MemoryLayout<AudioBuffer>.stride
        guard buffers.count <= maxBuffers else { return 0 }
        return buffers.reduce(0) { $0 + $1.mNumberChannels }
    }

    private static func dataSize(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress) -> UInt32? {
        var property = address
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(object, &property, 0, nil, &size) == noErr ? size : nil
    }

    private static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        let value = read(object, address(selector), initial: Optional<Unmanaged<CFString>>.none) ?? nil
        return value.map { $0.takeRetainedValue() as String }
    }
}

struct NativeDeviceVolume: Equatable {
    let device: AudioDeviceID
    private let volume: [AudioObjectPropertyAddress]
    private let mute: AudioObjectPropertyAddress?

    init(device: AudioDeviceID, direction: AudioDirection) {
        self.device = device
        let scope = direction.scope
        let mainVolume = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar]
            .map { AudioHardware.address($0, scope: scope) }
            .first { AudioHardware.isSettable(device, $0) }
        if let mainVolume {
            volume = [mainVolume]
        } else if direction == .input {
            let count = AudioHardware.channelCount(device, scope: scope)
            volume = (0..<count).map { channel in
                AudioHardware.address(kAudioDevicePropertyVolumeScalar, scope: scope, element: channel + 1)
            }.filter { AudioHardware.isSettable(device, $0) }
        } else {
            volume = []
        }
        let muteAddress = AudioHardware.address(kAudioDevicePropertyMute, scope: scope)
        mute = direction == .output && AudioHardware.isSettable(device, muteAddress) ? muteAddress : nil
    }

    func observe(reconfigure: @escaping @MainActor @Sendable () -> Void,
                 levelChanged: @escaping @MainActor @Sendable () -> Void) -> AudioObservation {
        let configuration = [kAudioDevicePropertyDeviceHasChanged, kAudioObjectPropertyControlList]
        let properties = volume + [mute].compactMap { $0 } + configuration.map { AudioHardware.address($0) }
        return AudioObservation(device, properties: properties) { selectors in
            if selectors.contains(where: configuration.contains) {
                reconfigure()
            } else {
                levelChanged()
            }
        }
    }

    var level: Double? {
        let levels = volume.compactMap { AudioHardware.read(device, $0, initial: Float32(0)) }
            .filter { (0...1).contains($0) }
        guard !levels.isEmpty else { return nil }
        return Double(levels.reduce(0, +)) / Double(levels.count)
    }

    var isMuted: Bool? {
        mute.flatMap { AudioHardware.read(device, $0, initial: UInt32(0)).map { $0 != 0 } }
    }

    func setLevel(_ level: Double) -> Bool {
        guard level.isFinite else { return false }
        let value = Float32(min(1, max(0, level)))
        return Self.setChannels(volume, to: value, read: { AudioHardware.read(device, $0, initial: Float32(0)) },
                                write: { AudioHardware.write(device, $0, $1) })
    }

    static func setChannels(_ channels: [AudioObjectPropertyAddress], to value: Float32,
                            read: (AudioObjectPropertyAddress) -> Float32?,
                            write: (AudioObjectPropertyAddress, Float32) -> Bool) -> Bool {
        guard let first = channels.first else { return false }
        if channels.count == 1 { return write(first, value) }
        let previous = channels.compactMap(read)
        guard previous.count == channels.count else { return false }
        for (index, channel) in channels.enumerated() {
            if !write(channel, value) {
                for i in 0..<index { _ = write(channels[i], previous[i]) }
                return false
            }
        }
        return true
    }

    func toggleMute() -> Bool {
        guard let mute, let isMuted else { return false }
        return AudioHardware.write(device, mute, UInt32(isMuted ? 0 : 1))
    }
}

final class AudioObservation {
    private let object: AudioObjectID
    private let callback: AudioObjectPropertyListenerBlock
    private var properties: [AudioObjectPropertyAddress] = []

    init(_ object: AudioObjectID, properties: [AudioObjectPropertyAddress],
         changed: @escaping @MainActor @Sendable ([AudioObjectPropertySelector]) -> Void) {
        self.object = object
        // The listeners below are registered on the main queue.
        callback = { count, addresses in
            let selectors = UnsafeBufferPointer(start: addresses, count: Int(count)).map(\.mSelector)
            MainActor.assumeIsolated { changed(selectors) }
        }
        for var property in properties {
            if AudioObjectAddPropertyListenerBlock(object, &property, .main, callback) == noErr {
                self.properties.append(property)
            }
        }
    }

    deinit {
        for var property in properties {
            AudioObjectRemovePropertyListenerBlock(object, &property, .main, callback)
        }
    }
}
