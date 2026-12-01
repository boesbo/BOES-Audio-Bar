import AppKit
@preconcurrency import ApplicationServices
import Combine

private let volumeTapCallback: CGEventTapCallBack = { _, type, event, context in
    guard let context else { return Unmanaged.passUnretained(event) }
    let keys = Unmanaged<VolumeKeys>.fromOpaque(context).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated { keys.resume() }
        return Unmanaged.passUnretained(event)
    }
    guard type.rawValue == NSEvent.EventType.systemDefined.rawValue,
          let input = NSEvent(cgEvent: event), input.subtype.rawValue == 8,
          input.modifierFlags.intersection([.command, .option, .control]).isEmpty else {
        return Unmanaged.passUnretained(event)
    }
    let data = UInt32(truncatingIfNeeded: input.data1)
    let transition = (data >> 8) & 0xff
    guard let key = VolumeKey(rawValue: data >> 16), transition == 0x0a || transition == 0x0b else {
        return Unmanaged.passUnretained(event)
    }
    // The tap runs on the main run loop. Read only the three volume keys here.
    let consumed = MainActor.assumeIsolated { keys.pressed(key, transition == 0x0a, data & 1 != 0) }
    return consumed ? nil : Unmanaged.passUnretained(event)
}

struct VolumeKeyPermissions: Equatable {
    var accessibilityGranted = false
    var inputMonitoringGranted: Bool?
}

@MainActor
final class VolumeKeys: ObservableObject {
    @Published private(set) var permissions = VolumeKeyPermissions()
    fileprivate let pressed: (VolumeKey, Bool, Bool) -> Bool
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var permissionRetry: Timer?
    private var askedForAccessibility = false
    private var askedForInputMonitoring = false

    init(pressed: @escaping (VolumeKey, Bool, Bool) -> Bool) {
        self.pressed = pressed
    }

    func startAutomatically() {
        if start() {
            stopPermissionRetry()
            refreshPermissions()
            return
        }
        requestAccessIfNeeded()
        guard permissionRetry == nil else { return }
        let deadline = Date().addingTimeInterval(120)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.start() || Date() >= deadline {
                    self.stopPermissionRetry()
                    self.refreshPermissions()
                } else {
                    self.requestAccessIfNeeded()
                }
            }
        }
        permissionRetry = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func start() -> Bool {
        if let tap, CFMachPortIsValid(tap) {
            if CGEvent.tapIsEnabled(tap: tap) { return true }
            CGEvent.tapEnable(tap: tap, enable: true)
            return CGEvent.tapIsEnabled(tap: tap)
        }
        clearTap()
        let systemDefined = CGEventMask(1) << NSEvent.EventType.systemDefined.rawValue
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: systemDefined, callback: volumeTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else { return false }

        self.tap = tap
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return CGEvent.tapIsEnabled(tap: tap)
    }

    func stop() {
        stopPermissionRetry()
        clearTap()
        refreshPermissions()
    }

    private func stopPermissionRetry() {
        permissionRetry?.invalidate()
        permissionRetry = nil
    }

    private func clearTap() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }

    private func requestAccessIfNeeded() {
        if !AXIsProcessTrusted() {
            if !askedForAccessibility {
                askedForAccessibility = true
                requestAccessibility()
            }
        } else if !askedForInputMonitoring && !CGPreflightListenEventAccess() {
            askedForInputMonitoring = true
            CGRequestListenEventAccess()
        }
        refreshPermissions()
    }

    private func refreshPermissions() {
        let current = VolumeKeyPermissions(
            accessibilityGranted: AXIsProcessTrusted(),
            inputMonitoringGranted: askedForInputMonitoring ? CGPreflightListenEventAccess() : nil
        )
        if current != permissions { permissions = current }
    }

    private func requestAccessibility() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    func openAccessibilitySettings() {
        if !AXIsProcessTrusted() { requestAccessibility() }
        openPrivacySettings("Privacy_Accessibility")
    }

    func openInputMonitoringSettings() {
        if !CGPreflightListenEventAccess() { CGRequestListenEventAccess() }
        openPrivacySettings("Privacy_ListenEvent")
    }

    private func openPrivacySettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)"),
           NSWorkspace.shared.open(url) { return }
        if let settings = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            NSWorkspace.shared.open(settings)
        }
    }

    fileprivate func resume() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }
}
