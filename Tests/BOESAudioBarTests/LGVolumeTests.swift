import AppKit
import SwiftUI
import Testing
@testable import BOESAudioBar

struct LGVolumeTests {
    @Test @MainActor func readoutTracksTheSentLevelAndDistinguishesMuteFromZero() {
        let examples: [(Int, String, Int)] = [
            (0, "speaker.fill", 0), (1, "speaker.wave.1.fill", 1),
            (52, "speaker.wave.2.fill", 10), (53, "speaker.wave.2.fill", 11),
            (70, "speaker.wave.3.fill", 14), (99, "speaker.wave.3.fill", 19),
            (100, "speaker.wave.3.fill", 20)
        ]
        for (value, symbol, segments) in examples {
            let readout = VolumeReadout(level: LGVolumeLevel(value))
            #expect(readout.speakerSymbol == symbol)
            #expect(readout.filledSegmentCount == segments)
        }
        let muted = LGVolumeLevel(70).pressing(.mute)
        #expect(VolumeReadout(level: muted).speakerSymbol == "speaker.slash.fill")
        #expect(VolumeReadout(level: muted).filledSegmentCount == 0)
        #expect(VolumeReadout(level: muted.pressing(.mute)).filledSegmentCount == 14)
    }

    @Test @MainActor func volumeKeysAdvanceAndRetreatOneSegmentPerStep() {
        var level = LGVolumeLevel(0)
        for expected in 1...20 {
            level = level.pressing(.up)
            #expect(VolumeReadout(level: level).filledSegmentCount == expected)
        }
        for expected in (0..<20).reversed() {
            level = level.pressing(.down)
            #expect(VolumeReadout(level: level).filledSegmentCount == expected)
        }
    }

    @Test @MainActor func renderedBarChangesOnlyWhenTheNextSegmentLights() throws {
        func centerRow(_ percent: Int, scale: CGFloat) throws -> [NSColor] {
            let view = VolumeReadout(level: LGVolumeLevel(percent))
                .frame(width: 274, height: 64)
                .background(Color.black)
                .environment(\.colorScheme, .dark)
                .environment(\.displayScale, scale)
            let renderer = ImageRenderer(content: view)
            renderer.scale = scale
            let image = try #require(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            return (0..<image.width).compactMap { bitmap.colorAt(x: $0, y: image.height / 2) }
        }

        for scale: CGFloat in [1, 2] {
            let at70 = try centerRow(70, scale: scale)
            #expect(try centerRow(68, scale: scale) == at70)
            #expect(try centerRow(72, scale: scale) == at70)
            #expect(try centerRow(73, scale: scale) != at70)
        }
    }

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
