import AppKit
import SwiftUI

@MainActor
final class LGVolumeFeedback {
    private var hideTask: Task<Void, Never>?
    private lazy var content = NSHostingView(rootView: LGVolumeReadout(level: LGVolumeLevel(0)))
    private lazy var panel: NSPanel = {
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 204, height: 66),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let background = NSVisualEffectView(frame: window.contentView?.bounds ?? .zero)
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 13
        background.layer?.masksToBounds = true
        content.frame = background.bounds
        content.autoresizingMask = [.width, .height]
        background.addSubview(content)
        window.contentView = background
        return window
    }()

    func show(_ level: LGVolumeLevel, on display: UInt32) {
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display
        }) else { return }
        content.rootView = LGVolumeReadout(level: level)
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.maxX - panel.frame.width - 16,
                                     y: frame.maxY - panel.frame.height - 12))
        panel.orderFrontRegardless()
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1300))
            if !Task.isCancelled { self?.hide() }
        }
    }

    func hide() {
        guard let hideTask else { return }
        hideTask.cancel()
        self.hideTask = nil
        panel.orderOut(nil)
    }
}

private struct LGVolumeReadout: View {
    let level: LGVolumeLevel
    private let accent = Color(red: 0.62, green: 0.79, blue: 0.66)

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: level.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(level.isMuted ? Color.secondary : accent)
                .frame(width: 30, height: 30)
                .background(.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(spacing: 7) {
                HStack {
                    Text("Volume LG")
                    Spacer(minLength: 4)
                    Text(level.isMuted ? "Muto" : "\(level.hardwareLevel)%")
                        .monospacedDigit()
                }
                .font(.system(size: 12, weight: .semibold))
                GeometryReader { track in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.secondary.opacity(0.22))
                        Capsule().fill(accent)
                            .frame(width: track.size.width * Double(level.hardwareLevel) / 100)
                    }
                }
                .frame(height: 4)
                .accessibilityHidden(true)
            }
        }
        .padding(12)
        .accessibilityElement(children: .combine)
    }
}
