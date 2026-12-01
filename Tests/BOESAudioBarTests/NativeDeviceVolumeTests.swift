import CoreAudio
import Testing
@testable import BOESAudioBar

struct NativeDeviceVolumeTests {
    @Test func aFailedMicrophoneChannelRestoresTheEarlierChannels() {
        let channels = (1...3).map { channel in
            AudioHardware.address(kAudioDevicePropertyVolumeScalar, scope: AudioDirection.input.scope, element: UInt32(channel))
        }
        let original: [UInt32: Float32] = [1: 0.3, 2: 0.6, 3: 0.8]
        var levels = original
        let result = NativeDeviceVolume.setChannels(channels, to: 0.5, read: { levels[$0.mElement] }) { channel, value in
            guard channel.mElement != 3 else { return false }
            levels[channel.mElement] = value
            return true
        }
        #expect(!result)
        #expect(levels == original)
    }
}
