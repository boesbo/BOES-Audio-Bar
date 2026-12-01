import AppKit
import Combine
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
private final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = AudioBarModel()
    private let audioMenu = NSMenu()
    private var menuContent: NSHostingView<AudioPopover>?
    private var menuIsOpen = false
    private var aboutWindow: NSWindow?
    private var languageChanges: AnyCancellable?
    private var statusItem: NSStatusItem?
    private var appearance: NSKeyValueObservation?
    private var dockArtwork: DockArtwork?
    private let usesFallbackIcon = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconName") == nil

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.setDockVisible(model.dockVisible)
        languageChanges = model.$language.removeDuplicates().sink { [weak self] language in
            self?.updateMenuTitles(language)
        }

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem = statusItem
        if let button = statusItem.button {
            button.image = menuIcon()
            button.toolTip = "BOES Audio Bar"
            button.setAccessibilityLabel("BOES Audio Bar")
        }
        let content = NSHostingView(rootView: AudioPopover(
            model: model, lg: model.lgVolume,
            showSettings: { [weak self] in self?.showSettings() },
            showAbout: { [weak self] in self?.showAbout() },
            updateSize: { [weak self] size in self?.menuContent?.setFrameSize(size) }
        ))
        menuContent = content
        content.setFrameSize(content.fittingSize)
        let controls = NSMenuItem()
        controls.view = content
        audioMenu.autoenablesItems = false
        audioMenu.showsStateColumn = false
        audioMenu.addItem(controls)
        audioMenu.delegate = self
        statusItem.menu = audioMenu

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
        let hide = menu.addItem(withTitle: model.language.text("Hide from Dock"), action: #selector(hideFromDock), keyEquivalent: "")
        hide.target = self
        return menu
    }

    @objc private func hideFromDock() {
        model.setDockVisible(false)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !menuIsOpen { statusItem?.button?.performClick(nil) }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuIsOpen = true
        model.refreshMenu()
        updateFallbackIcon()
    }

    func menuDidClose(_ menu: NSMenu) {
        menuIsOpen = false
        model.showingSettings = false
    }

    @objc private func showSettings() {
        model.showingSettings = true
        if !menuIsOpen { statusItem?.button?.performClick(nil) }
    }

    private func updateMenuTitles(_ language: AppLanguage) {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: language.text("About BOES Audio Bar"),
                        action: #selector(showAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: language.text("Settings") + "…",
                        action: #selector(showSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: language.text("Quit BOES Audio Bar"),
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let menu = NSMenu()
        let item = NSMenuItem()
        item.submenu = appMenu
        menu.addItem(item)
        NSApp.mainMenu = menu
        aboutWindow?.title = language.text("About BOES Audio Bar")
    }

    @objc private func showAbout() {
        if menuIsOpen { audioMenu.cancelTracking() }
        activateApplication()
        updateFallbackIcon()
        if aboutWindow == nil {
            let icon = usesFallbackIcon ? NSApp.applicationIconImage : NSRunningApplication.current.icon
            let window = NSWindow(contentViewController: NSHostingController(rootView: AboutView(model: model, icon: icon)))
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            aboutWindow = window
        }
        aboutWindow?.title = model.language.text("About BOES Audio Bar")
        aboutWindow?.makeKeyAndOrderFront(nil)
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
