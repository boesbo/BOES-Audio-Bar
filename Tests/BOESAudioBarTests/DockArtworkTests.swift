import Testing
@testable import BOESAudioBar

struct DockArtworkTests {
    @Test func explicitIconAppearanceTakesPrecedence() {
        #expect(DockArtwork(iconStyle: "RegularDark", systemDark: false) == .dark)
        #expect(DockArtwork(iconStyle: "ClearLight", systemDark: true) == .light)
    }

    @Test func automaticIconAppearanceFollowsSystemAppearance() {
        #expect(DockArtwork(iconStyle: "RegularAutomatic", systemDark: true) == .dark)
        #expect(DockArtwork(iconStyle: "RegularAutomatic", systemDark: false) == .light)
        #expect(DockArtwork(iconStyle: nil, systemDark: true) == .dark)
    }
}
