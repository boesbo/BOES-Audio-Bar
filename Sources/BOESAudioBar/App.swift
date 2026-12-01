import AppKit
import SwiftUI

@main
struct BOESAudioBarApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AudioBarModel()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var appearance: NSKeyValueObservation?
    private var dockArtwork: DockArtwork?
    private let usesFallbackIcon = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconName") == nil

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.setDockVisible(model.dockVisible)
        let appMenu = NSMenu()
        let aboutItem = appMenu.addItem(withTitle: "Informazioni su BOES Audio Bar",
                                        action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Esci da BOES Audio Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let menu = NSMenu()
        let item = NSMenuItem()
        item.submenu = appMenu
        menu.addItem(item)
        NSApp.mainMenu = menu

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem = statusItem
        if let button = statusItem.button {
            button.image = menuIcon()
            button.toolTip = "BOES Audio Bar"
            button.setAccessibilityLabel("BOES Audio Bar")
            button.target = self
            button.action = #selector(togglePopover)
        }
        popover.behavior = .transient
        let content = NSHostingController(rootView: AudioPopover(model: model, lg: model.lgVolume, keys: model.keys) { [weak self] in
            self?.showAbout()
        })
        content.sizingOptions = [.preferredContentSize]
        popover.contentViewController = content

        if usesFallbackIcon {
            appearance = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] _, _ in
                DispatchQueue.main.async { [weak self] in self?.updateFallbackIcon() }
            }
            let notifications = DistributedNotificationCenter.default()
            for name in ["AppleInterfaceThemeChangedNotification", "AppleIconAppearanceThemeChangedNotification"] {
                notifications.addObserver(self, selector: #selector(updateFallbackIcon),
                                          name: Notification.Name(name), object: nil)
            }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(displaysChanged), name: NSWorkspace.didWakeNotification, object: nil
        )
        model.start()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshMenu()
        updateFallbackIcon()
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let hide = menu.addItem(withTitle: "Nascondi dal Dock", action: #selector(hideFromDock), keyEquivalent: "")
        hide.target = self
        return menu
    }

    @objc private func hideFromDock() {
        model.setDockVisible(false)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !popover.isShown { togglePopover() }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem?.button else { return }
        model.refreshMenu()
        updateFallbackIcon()
        activateApplication()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    @objc private func showAbout() {
        popover.performClose(nil)
        activateApplication()
        updateFallbackIcon()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let credits = NSMutableAttributedString(
            string: "Sviluppato da Boes\n\n",
            attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.smallSystemFontSize), .paragraphStyle: paragraph]
        )
        credits.append(NSAttributedString(
            string: "Scegli cuffie, altoparlanti e microfono dalla barra dei menu. Regola il volume di uscita e il livello del microfono, con supporto per il volume del monitor LG UltraWide 34WP75CP-B.",
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .paragraphStyle: paragraph]
        ))
        var options: [NSApplication.AboutPanelOptionKey: Any] = [.credits: credits]
        if let icon = usesFallbackIcon ? NSApp.applicationIconImage : NSRunningApplication.current.icon {
            options[.applicationIcon] = icon
        }
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    private func activateApplication() {
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc private func displaysChanged() {
        model.refreshDevices(recheckLG: true)
    }

    private func menuIcon() -> NSImage? {
        if let url = Bundle.main.url(forResource: "MenuMark", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 20, height: 20 * image.size.height / image.size.width)
            image.isTemplate = true
            return image
        }
        return NSImage(systemSymbolName: "waveform", accessibilityDescription: "BOES Audio Bar")
    }

    @objc private func updateFallbackIcon() {
        guard usesFallbackIcon else { return }
        let systemDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let artwork = DockArtwork(iconStyle: UserDefaults.standard.string(forKey: "AppleIconAppearanceTheme"),
                                  systemDark: systemDark)
        let tile = NSApp.dockTile
        if dockArtwork != artwork || tile.contentView == nil {
            guard let url = Bundle.main.url(forResource: artwork.rawValue, withExtension: "png"),
                  let image = NSImage(contentsOf: url) else { return }
            let view = NSImageView(frame: NSRect(origin: .zero, size: tile.size))
            view.autoresizingMask = [.width, .height]
            view.imageScaling = .scaleProportionallyUpOrDown
            view.image = DockArtwork.liveTileImage(from: image)
            NSApp.applicationIconImage = image
            tile.contentView = view
            dockArtwork = artwork
        }
        tile.display()
    }
}

enum DockArtwork: String {
    case light = "DockDefault"
    case dark = "DockDark"

    init(iconStyle: String?, systemDark: Bool) {
        if iconStyle?.hasSuffix("Dark") == true {
            self = .dark
        } else if iconStyle?.hasSuffix("Light") == true {
            self = .light
        } else {
            self = systemDark ? .dark : .light
        }
    }

    @MainActor
    static func liveTileImage(from image: NSImage) -> NSImage {
        guard let raster = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
        let canvas = CGRect(x: 0, y: 0, width: raster.width, height: raster.height)
        // The icon file already has Finder padding. The live Dock tile supplies its own margins.
        let crop = canvas.insetBy(dx: canvas.width * 0.075, dy: canvas.height * 0.075).integral
        guard let trimmed = raster.cropping(to: crop) else { return image }
        return NSImage(cgImage: trimmed, size: .zero)
    }
}
