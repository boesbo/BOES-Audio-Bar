import Foundation
import os
import Testing
@testable import BOESAudioBar

@MainActor
struct LGVolumeRoutingTests {
    private let target = LGTarget(audioDevice: 10, display: 20)

    @Test func startupReappliesTheSavedLevelWhenReadbackIsUnavailable() async throws {
        let writes = OSAllocatedUnfairLock(initialState: [UInt8]())
        let hardware = LGVolumeHardware(currentOutput: { 10 }, probe: { _, _ in (true, nil) }, write: { _, level in
            writes.withLock { $0.append(level) }
            return true
        })
        try await withVolume(hardware, savedLevel: LGVolumeLevel(70)) { volume, _ in
            var feedback: [LGVolumeLevel] = []
            volume.onKeyApplied = { level, _ in feedback.append(level) }
            volume.use(target)
            try await waitUntil { writes.withLock { $0 } == [70] }
            #expect(volume.controlLevel == LGVolumeLevel(70))
            #expect(feedback.isEmpty)
        }
    }

    @Test func startupPreservesSavedMute() async throws {
        let writes = OSAllocatedUnfairLock(initialState: [UInt8]())
        let hardware = LGVolumeHardware(currentOutput: { 10 }, probe: { _, _ in (true, nil) }, write: { _, level in
            writes.withLock { $0.append(level) }
            return true
        })
        try await withVolume(hardware, savedLevel: LGVolumeLevel(70, muted: true)) { volume, _ in
            volume.use(target)
            try await waitUntil { writes.withLock { $0 } == [0] }
            #expect(volume.controlLevel == LGVolumeLevel(70, muted: true))
        }
    }

    @Test func savedVolumeIsNotReappliedToAnInactiveOutput() async throws {
        let writes = OSAllocatedUnfairLock(initialState: [UInt8]())
        let hardware = LGVolumeHardware(currentOutput: { 11 }, probe: { _, _ in (true, nil) }, write: { _, level in
            writes.withLock { $0.append(level) }
            return true
        })
        try await withVolume(hardware, savedLevel: LGVolumeLevel(70)) { volume, _ in
            volume.use(target)
            try await waitUntil { volume.status == .ready }
            #expect(writes.withLock { $0 }.isEmpty)
            #expect(!volume.handle(.up, down: true, repeated: false))
        }
    }

    @Test func keysAndSliderReapplyVolumeAtTheUpperLimit() async throws {
        let writes = OSAllocatedUnfairLock(initialState: [UInt8]())
        let hardware = LGVolumeHardware(currentOutput: { 10 }, probe: { _, _ in (true, 100) }, write: { _, level in
            writes.withLock { $0.append(level) }
            return true
        })
        try await withVolume(hardware) { volume, _ in
            var feedback: [Int] = []
            volume.onKeyApplied = { level, _ in feedback.append(level.level) }
            volume.use(target)
            try await waitUntil { volume.status == .ready }
            #expect(writes.withLock { $0 }.isEmpty)
            #expect(volume.handle(.up, down: true, repeated: false))
            try await waitUntil { feedback == [100] }
            volume.setLevel(100)
            try await waitUntil { writes.withLock { $0 } == [100, 100] }
        }
    }

    @Test func screenNotificationKeepsTheLastOfSeveralKeys() async throws {
        let writes = DelayedWrites()
        defer { writes.release.signal() }
        let hardware = LGVolumeHardware(currentOutput: { 10 }, probe: { _, _ in (true, 50) }, write: writes.send)
        try await withVolume(hardware) { volume, _ in
            var feedback: [Int] = []
            volume.onKeyApplied = { level, _ in feedback.append(level.level) }
            volume.use(target)
            try await waitUntil { volume.status == .ready }
            #expect(writes.levels.isEmpty)
            #expect(volume.handle(.up, down: true, repeated: false))
            try await waitUntil { !writes.levels.isEmpty }
            #expect(volume.handle(.up, down: true, repeated: true))
            #expect(volume.handle(.up, down: true, repeated: true))
            volume.use(target, recheck: true)
            writes.release.signal()
            try await waitUntil { feedback.last == 65 }
            #expect(writes.levels == [55, 65])
            #expect(volume.controlLevel == LGVolumeLevel(65))
        }
    }

    @Test func headphonesAndReconnectDiscardQueuedCommandsAndOldFeedback() async throws {
        let output = OSAllocatedUnfairLock(initialState: UInt32(10))
        let writes = DelayedWrites()
        defer { writes.release.signal() }
        let hardware = LGVolumeHardware(currentOutput: { output.withLock { $0 } },
                                       probe: { _, _ in (true, nil) }, write: writes.send)
        try await withVolume(hardware) { volume, _ in
            var feedback: [Int] = []
            volume.onKeyApplied = { level, _ in feedback.append(level.level) }
            volume.use(target)
            try await waitUntil { volume.status == .ready }
            #expect(volume.handle(.up, down: true, repeated: false))
            try await waitUntil { !writes.levels.isEmpty }
            volume.setLevel(80)
            output.withLock { $0 = 11 }
            #expect(!volume.handle(.mute, down: true, repeated: false))
            volume.use(nil)
            output.withLock { $0 = 10 }
            volume.use(target)
            writes.release.signal()
            try await waitUntil { volume.status == .ready }
            #expect(feedback.isEmpty)
            #expect(volume.controlLevel == LGVolumeLevel(35))
            #expect(volume.handle(.up, down: true, repeated: false))
            try await waitUntil { feedback == [40] }
            #expect(writes.levels == [35, 35, 40])
        }
    }

    @Test func failedWritePreservesTheLevelAndMuteWorksAfterRetry() async throws {
        let writes = OSAllocatedUnfairLock(initialState: [UInt8]())
        let hardware = LGVolumeHardware(currentOutput: { 10 }, probe: { _, _ in (true, nil) }, write: { _, level in
            writes.withLock { values in
                values.append(level)
                return values.count > 1
            }
        })
        try await withVolume(hardware) { volume, defaults in
            var feedback: LGVolumeLevel?
            volume.onKeyApplied = { level, _ in feedback = level }
            volume.use(target)
            try await waitUntil { volume.status == .ready }
            #expect(volume.handle(.up, down: true, repeated: false))
            try await waitUntil { if case .failed = volume.status { true } else { false } }
            #expect(feedback == nil)
            #expect(volume.controlLevel == LGVolumeLevel(30))
            #expect(defaults.data(forKey: "LGVolumeState") == nil)
            volume.use(target, recheck: true)
            try await waitUntil { volume.status == .ready }
            #expect(volume.handle(.mute, down: true, repeated: false))
            #expect(volume.handle(.mute, down: true, repeated: true))
            try await waitUntil { feedback?.isMuted == true }
            #expect(writes.withLock { $0 } == [35, 0])
            #expect(LGVolume(defaults: defaults).controlLevel == LGVolumeLevel(30, muted: true))
        }
    }

    private func withVolume(_ hardware: LGVolumeHardware, savedLevel: LGVolumeLevel? = nil,
                            run: @MainActor (LGVolume, UserDefaults) async throws -> Void) async throws {
        let suite = "BOESAudioBarTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        if let savedLevel {
            defaults.set(try JSONEncoder().encode(savedLevel), forKey: "LGVolumeState")
        }
        let volume = LGVolume(defaults: defaults, hardware: hardware)
        defer {
            volume.use(nil)
            defaults.removePersistentDomain(forName: suite)
        }
        try await run(volume, defaults)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition() {
            if ContinuousClock.now >= deadline { throw WaitError.timedOut }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private enum WaitError: Error { case timedOut }
}

private struct DelayedWrites: Sendable {
    let release = DispatchSemaphore(value: 0)
    private let history = OSAllocatedUnfairLock(initialState: [UInt8]())
    var levels: [UInt8] { history.withLock { $0 } }

    func send(_ display: UInt32, _ level: UInt8) -> Bool {
        let first = history.withLock { values in
            values.append(level)
            return values.count == 1
        }
        return !first || release.wait(timeout: .now() + 5) == .success
    }
}
