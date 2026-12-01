import AppKit
import SwiftUI

private let readoutCornerRadius: CGFloat = 16

@MainActor
final class LGVolumeFeedback {
    private var hideTask: Task<Void, Never>?
    private lazy var content = NSHostingView(rootView: VolumeReadout(level: LGVolumeLevel(0)))
    private lazy var panel: NSPanel = {
        let bounds = NSRect(x: 0, y: 0, width: 274, height: 64)
        let window = NSPanel(contentRect: bounds,
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.animationBehavior = .utilityWindow

        let container = NSView(frame: bounds)
        let background = makeBackground(in: bounds)
        background.autoresizingMask = [.width, .height]
        container.addSubview(background)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        container.addSubview(content)
        window.contentView = container
        return window
    }()

    private func makeBackground(in bounds: NSRect) -> NSView {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: bounds)
            glass.style = .clear
            glass.cornerRadius = readoutCornerRadius
            glass.alphaValue = 0.65
            return glass
        }
        #endif
        let background = NSVisualEffectView(frame: bounds)
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = readoutCornerRadius
        background.layer?.masksToBounds = true
        return background
    }

    func show(_ level: LGVolumeLevel, on display: UInt32) {
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display
        }) else { return }
        content.rootView = VolumeReadout(level: level)
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.maxX - panel.frame.width - 32,
                                     y: frame.maxY - panel.frame.height - 6))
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

struct VolumeReadout: View {
    let level: LGVolumeLevel
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var speakerSymbol: String {
        if level.isMuted { return "speaker.slash.fill" }
        switch level.hardwareLevel {
        case 0: return "speaker.fill"
        case 1...33: return "speaker.wave.1.fill"
        case 34...66: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    var fillFraction: CGFloat { CGFloat(level.hardwareLevel) / 100 }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: speakerSymbol)
                .font(.system(size: 24))
                .frame(width: 32, alignment: .leading)
            Canvas { context, size in
                let segmentCount = 16
                let gap: CGFloat = 1
                let pitch = (size.width + gap) / CGFloat(segmentCount)
                var segments = Path()
                for index in 0..<segmentCount {
                    segments.addRect(CGRect(x: CGFloat(index) * pitch, y: 0,
                                            width: pitch - gap, height: size.height))
                }
                let bounds = CGRect(origin: .zero, size: size)
                context.clip(to: Path(roundedRect: bounds, cornerRadius: size.height / 2))
                context.fill(segments, with: .color(.primary.opacity(0.22)))
                let filled = CGRect(x: 0, y: 0, width: size.width * fillFraction, height: size.height)
                context.clip(to: Path(filled))
                context.fill(segments, with: .color(.primary))
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: readoutCornerRadius, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor)
                    .opacity(reduceTransparency || contrast == .increased ? 1 : 0.35))
        }
        .overlay {
            RoundedRectangle(cornerRadius: readoutCornerRadius, style: .continuous)
                .strokeBorder(.primary.opacity(contrast == .increased ? 0.45 : 0.16), lineWidth: 0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume")
        .accessibilityValue(level.isMuted ? "Muto" : "\(level.level)%")
    }
}
