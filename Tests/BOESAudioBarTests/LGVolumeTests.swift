import Foundation
import Testing
@testable import BOESAudioBar

struct LGVolumeTests {
    @Test func muteRestoresTheLastLevel() throws {
        let original = LGVolumeLevel(65)
        let muted = original.pressing(.mute)
        #expect(muted.level == 65)
        #expect(muted.hardwareLevel == 0)
        let restored = try JSONDecoder().decode(LGVolumeLevel.self, from: JSONEncoder().encode(muted))
        #expect(restored.pressing(.mute) == original)
        #expect(restored.pressing(.mute).hardwareLevel == 65)
    }

    @Test func keysBoundTheLevelAndUnmuteWhenAdjusting() {
        #expect(LGVolumeLevel(98).pressing(.up).hardwareLevel == 100)
        #expect(LGVolumeLevel(3).pressing(.down).hardwareLevel == 0)
        #expect(LGVolumeLevel(65, muted: true).pressing(.down).hardwareLevel == 60)
    }

    @Test func monitorReadPreservesTheLevelBehindMute() {
        let muted = LGVolumeLevel(65, muted: true)
        #expect(muted.updatedFromMonitor(0) == muted)
        #expect(muted.updatedFromMonitor(40) == LGVolumeLevel(40))
        #expect(LGVolumeLevel(65).updatedFromMonitor(0) == LGVolumeLevel(0))
    }

    @Test @MainActor func restoresExistingPreferencesAndDistinguishesARealZero() throws {
        let suite = "BOESAudioBarTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let zero = try JSONEncoder().encode(LGVolumeLevel(0))
        defaults.set(zero, forKey: "LGLastVolume")
        #expect(LGVolume(defaults: defaults).controlLevel == LGVolumeLevel(30))
        let muted = LGVolumeLevel(65, muted: true)
        defaults.set(try JSONEncoder().encode(muted), forKey: "LGLastVolume")
        #expect(LGVolume(defaults: defaults).controlLevel == muted)
        defaults.set(zero, forKey: "LGVolumeState")
        #expect(LGVolume(defaults: defaults).controlLevel == LGVolumeLevel(0))
    }
}
