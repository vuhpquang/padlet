// UI/PanelSnapshot.swift
// DEBUG-only developer hooks, driven by environment variables:
//   PADLET_SNAPSHOT=/dir       render every screen (light + dark) to PNGs and quit
//   PADLET_PANEL_DEMO=/dir     show the panel in a real popover, time it, capture it, quit
//   PADLET_SWITCHER_DEMO=/dir  show the live app switcher (glass) light + dark, capture it, quit
//   PADLET_WELCOME_FILM=/dir   the welcome guide's steps in the real window, off screen, a PNG every 0.1 s, quit
//   PADLET_UPDATE_DRYRUN=1     check → download → verify → stage an update, no install

#if DEBUG
import AppShellCore
import UpdaterKit
import AppKit
import SwiftUI

enum PanelSnapshot {

    private static var awake: NSObjectProtocol?

    /// Returns true when a hook ran (the app should not continue launching).
    static func runIfRequested() -> Bool {
        let env = ProcessInfo.processInfo.environment
        if env.keys.contains(where: { $0.hasPrefix("PADLET_") }) {
            // An app with no window gets App Nap, which holds its timers back for minutes.
            awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "Rendering snapshots")
            setvbuf(stdout, nil, _IOLBF, 0)
        }
        if env["PADLET_UPDATE_DRYRUN"] != nil {
            Task { @MainActor in
                print("update dry-run: \(await Updater.shared.dryRun())")
                exit(0)
            }
            return true
        }
        if let dir = env["PADLET_PANEL_DEMO"] {
            Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
                keepingPreferences { panelDemo(into: URL(fileURLWithPath: dir)) }
                exit(0)
            }
            return true
        }
        if let dir = env["PADLET_SWITCHER_DEMO"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { switcherDemo(into: URL(fileURLWithPath: dir)) }
            return true
        }
        if let dir = env["PADLET_WELCOME_FILM"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                recordWelcomeSteps(into: URL(fileURLWithPath: dir))
                exit(0)
            }
            return true
        }
        guard let dir = env["PADLET_SNAPSHOT"] else { return false }
        // A timer, not a block on the main queue: that would hold back everything async the pictures wait for.
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in
            renderAll(into: URL(fileURLWithPath: dir))
            exit(0)
        }
        return true
    }

    private static func renderAll(into dir: URL) {
        setenv("APPSHELL_PRETEND_VERSION", "2.8.0", 1)   // unbundled, the app has no version
        let sample = AppProfile(bundleID: "com.apple.Safari", name: "Safari", overrides: [
            GestureSlot.threeFingerTap.rawValue: .nextTab,
            GestureSlot.topEdgeSwipeLeft.rawValue: .previousTab,
            GestureSlot.cornerTopRight.rawValue: .builtin(.moveToNextDisplay),
            GestureSlot.cornerBottomLeft.rawValue: .pasteText(text: "Thanks for the review!"),
            GestureSlot.cornerBottomRight.rawValue: .builtin(.toggleDoNotDisturb),
            GestureSlot.threeFingerClick.rawValue: .runCommand(command: "open -a Notes"),
            GestureSlot.fourFingerTap.rawValue: .keystroke(key: "t", modifiers: [.command, .shift]),
        ])
        keepingPreferences {
            Preferences.shared.profiles = [sample]
            for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                for state in panelStates(profile: sample) {
                    usePlainSettings()
                    state.change(Preferences.shared, PanelRouter.shared)
                    render(PanelView(updates: state.updates, source: state.source, maxHeight: state.height), appearance: appearance,
                           to: dir.appendingPathComponent("panel-\(state.name)-\(mode).png"))
                    Preferences.shared.profiles = [sample]
                }
                usePlainSettings()
                render(QuickMenuView(), appearance: appearance, to: dir.appendingPathComponent("quickmenu-\(mode).png"))
                Preferences.shared.flags.masterEnabled = false
                render(QuickMenuView(), appearance: appearance, to: dir.appendingPathComponent("quickmenu-off-\(mode).png"))
                usePlainSettings()
                for page in WelcomeGuide.Page.allCases {
                    render(OnboardingView(finish: {}, guide: .init(settledOn: page, reduced: Motion.shared.isReduced)), appearance: appearance,
                           to: dir.appendingPathComponent("onboarding-\(page.rawValue + 1)-\(page)-\(mode).png"))
                }
                for pane in SettingsPane.allCases {
                    SettingsRouter.shared.pane = pane
                    SettingsRouter.shared.profile = nil
                    render(SettingsView(), appearance: appearance,
                           to: dir.appendingPathComponent("settings-\(pane.rawValue)-\(mode).png"))
                }
                SettingsRouter.shared.pane = .profiles
                SettingsRouter.shared.profile = sample.id
                render(SettingsView(), appearance: appearance,
                       to: dir.appendingPathComponent("settings-profile-\(mode).png"))
            }
        }
        renderSwitcher(into: dir)
    }

    // MARK: The panel's states

    private struct PanelState {
        let name: String
        var source = LiveSource.sample()
        var updates: Updater?
        /// The room on the screen.
        var height: CGFloat = 4000
        var change: (Preferences, PanelRouter) -> Void = { _, _ in }
    }

    private static func panelStates(profile: AppProfile) -> [PanelState] {
        [
            PanelState(name: "left"),
            PanelState(name: "right") { _, router in router.zone = .right },
            PanelState(name: "top") { _, router in router.zone = .top },
            PanelState(name: "bottom") { _, router in router.zone = .bottom },
            PanelState(name: "corners") { _, router in router.zone = .corners },
            PanelState(name: "fingers-2") { _, router in router.zone = .fingers; router.fingers = 2 },
            PanelState(name: "fingers-3") { $0.flags.threeFingerEdgeSwipe = true; $1.zone = .fingers },
            PanelState(name: "fingers-4") {
                $0.mapping[.fourFingerTap] = .keystroke(key: "4", modifiers: [.command, .shift])
                $0.mapping[.fourFingerClick] = .runCommand(command: "open -a Notes")
                $1.zone = .fingers
                $1.fingers = 4
            },
            PanelState(name: "fingers-5-off") { $0.flags.fiveFinger = false; $1.zone = .fingers; $1.fingers = 5 },
            PanelState(name: "other-functions") { prefs, _ in
                (prefs.edge.leftFunction, prefs.edge.rightFunction) = (.keyboardBacklight, .scroll)
                (prefs.edge.topAppSwitcher, prefs.edge.quickMute, prefs.edge.invertMediaSwipe, prefs.edge.mediaTap) = (false, false, true, true)
            },
            PanelState(name: "edge-off") { prefs, _ in
                (prefs.edge.leftFunction, prefs.edge.rightFunction, prefs.edge.mediaStrip) = (.off, .zoom, false)
            },
            PanelState(name: "edges-off") { prefs, _ in prefs.flags.edgeControls = false },
            PanelState(name: "edges-off-top") { $0.flags.edgeControls = false; $1.zone = .top },
            PanelState(name: "off") { prefs, _ in prefs.flags.masterEnabled = false },
            PanelState(name: "muted-low", source: .sample(volume: 0.55, brightness: 0.06, muted: true)) { _, router in router.zone = .right },
            PanelState(name: "no-brightness", source: .sample(brightness: nil)),
            PanelState(name: "no-access", source: .sample(problem: .accessibility)),
            PanelState(name: "unsupported", source: .sample(problem: .unsupported)),
            PanelState(name: "no-trackpad", source: .sample(problem: .noTrackpad)),
            PanelState(name: "update", updates: updaterWithUpdate()),
            PanelState(name: "short-screen", source: .sample(problem: .accessibility), updates: updaterWithUpdate(), height: 600) { $0.flags.threeFingerEdgeSwipe = true; $1.zone = .fingers },
            PanelState(name: "settings") { _, router in router.page = .settings },
            PanelState(name: "settings-update", updates: updaterWithUpdate()) {
                $0.general.toggleHotKey = KeyCombo(key: "p", modifiers: NSEvent.ModifierFlags([.command, .option]).rawValue)
                $1.page = .settings
            },
            PanelState(name: "settings-short-screen", height: 540) { _, router in router.page = .settings },
            PanelState(name: "profiles") { _, router in router.page = .profiles },
            PanelState(name: "profiles-empty") { $0.profiles = []; $1.page = .profiles },
            PanelState(name: "profile") { _, router in router.page = .profile(profile.id) },
        ]
    }

    /// The defaults, a few gestures set, the left edge picked.
    private static func usePlainSettings() {
        let prefs = Preferences.shared, router = PanelRouter.shared
        (prefs.flags, prefs.edge, prefs.general, prefs.mapping) = (FeatureFlags(), EdgeSettings(), GeneralSettings(), .defaults)
        prefs.mapping[.threeFingerFromLeft] = .builtin(.missionControl)
        (router.page, router.zone, router.fingers) = (.main, .left, 3)
    }

    private static func keepingPreferences(_ body: () -> Void) {
        let prefs = Preferences.shared, router = PanelRouter.shared
        let saved = (prefs.flags, prefs.edge, prefs.general, prefs.mapping, prefs.profiles, router.zone, router.fingers)
        body()
        (prefs.flags, prefs.edge, prefs.general, prefs.mapping, prefs.profiles, router.zone, router.fingers) = saved
        router.page = .main
        SettingsRouter.shared.pane = .general
        SettingsRouter.shared.profile = nil
    }

    /// An updater that has found version 2.9.0, without the network.
    private static func updaterWithUpdate() -> Updater {
        struct Found: UpdateTransport {
            let release = Release(tagName: "v2.9.0", body: nil, publishedAt: nil,
                                  assets: [.init(name: "Padlet.dmg", url: URL(string: "https://example.com/Padlet.dmg")!)])
            func latestRelease(repo: String, userAgent: String) async throws -> Release { release }
            func release(repo: String, tag: String, userAgent: String) async throws -> Release { release }
            func download(_ url: URL) async throws -> URL { throw URLError(.cancelled) }
        }
        return MainActor.assumeIsolated {
            let updater = Updater(app: .padlet, matcher: .dmg, settings: PadletUpdateSettings(prefs: .shared), transport: Found())
            updater.check(userInitiated: false)   // answers before `render` takes the picture
            return updater
        }
    }

    /// Each step of the welcome guide in its real window (title bar included, left off screen), a picture every 0.1 s.
    private static func recordWelcomeSteps(into dir: URL) {
        for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for page in WelcomeGuide.Page.allCases {
                guard let step = page.scene else { continue }
                let play = WelcomeFilm.Movement(playing: step, from: step.opening)
                for time in stride(from: 0, through: play.duration + 0.05, by: 0.1) {
                    let controller = OnboardingWindowController(onFinish: {})
                    let window = controller.makeWindow(guide: .init(holding: play.frame(at: time), on: page))
                    window.appearance = NSAppearance(named: appearance)
                    window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
                    window.orderBack(nil)
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                    guard let view = window.contentView?.superview, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?
                        .write(to: dir.appendingPathComponent(String(format: "step-\(page.rawValue + 1)-\(mode)-%.1f.png", time)))
                    window.orderOut(nil)
                }
            }
        }
    }

    /// The panel as it really is: in a popover at the size it asks for, with its arrow.
    /// Shows in the bottom left corner for a few seconds. The app in front keeps the focus, so the controls are grey
    /// (the snapshots show their colours).
    private static func panelDemo(into dir: URL) {
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let anchor = NSWindow(contentRect: NSRect(x: screen.minX + 40, y: screen.minY + 1, width: 8, height: 8), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        anchor.orderFrontRegardless()
        func wait(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

        for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            usePlainSettings()
            let popover = NSPopover()
            let hosting = NSHostingController(rootView: PanelView(updates: mode == "light" ? updaterWithUpdate() : nil, source: .sample()))
            hosting.sizingOptions = [.preferredContentSize]
            popover.contentViewController = hosting
            let motion = Motion.shared.drive(popover)
            let start = CACurrentMediaTime()
            popover.show(relativeTo: anchor.contentView!.bounds, of: anchor.contentView!, preferredEdge: .maxY)
            hosting.view.layoutSubtreeIfNeeded()
            print(String(format: "\(mode): open in %.0f ms", (CACurrentMediaTime() - start) * 1000))
            wait(0.8)
            guard let window = hosting.view.window else { continue }

            for (name, page, zone) in [("left", PanelPage.main, TrackpadZone.left), ("fingers", .main, .fingers), ("settings", .settings, .left)] {
                PanelRouter.shared.page = page
                PanelRouter.shared.zone = zone
                wait(0.6)
                capture(window, to: dir.appendingPathComponent("popover-\(name)-\(mode).png"))
                print("\(mode): \(name) \(Int(hosting.view.bounds.width))×\(Int(hosting.view.bounds.height))")
            }
            popover.close()
            motion.cancel()
        }
    }

    /// Asks the window server, so it shows the material too. Run the bare binary from a terminal that may record the
    /// screen: an app bundle of its own would make macOS ask the user.
    private static func capture(_ window: NSWindow, to url: URL) {
        guard Bundle.main.bundleIdentifier == nil else { return }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-o", "-l\(window.windowNumber)", url.path]
        try? task.run()
        task.waitUntilExit()
    }

    /// Shows the real switcher panel and captures its window with `screencapture -l`.
    private static func switcherDemo(into dir: URL) {
        for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            AppSwitcher.shared.begin()
            AppSwitcher.shared.select(offset: 1)
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            if let id = AppSwitcher.shared.windowNumber {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                task.arguments = ["-x", "-o", "-l\(id)", dir.appendingPathComponent("switcher-live-\(mode).png").path]
                try? task.run()
                task.waitUntilExit()
            }
            AppSwitcher.shared.end(commit: false)
        }
        exit(0)
    }

    /// The app switcher over a light and a dark backdrop, like a wallpaper behind glass.
    private static func renderSwitcher(into dir: URL) {
        let model = AppSwitcherModel()
        let names = ["Finder", "Mail", "Notes", "Safari", "Music", "Utilities/Terminal"]
        model.items = names.enumerated().map { i, name in
            let path = name == "Finder" ? "/System/Library/CoreServices/Finder.app"
                : name == "Safari" ? "/Applications/Safari.app" : "/System/Applications/\(name).app"
            return SwitcherItem(id: pid_t(i), name: (name as NSString).lastPathComponent,
                                icon: NSWorkspace.shared.icon(forFile: URL(fileURLWithPath: path).resolvingSymlinksInPath().path))
        }
        model.selected = names.count - 1
        for (mode, appearance, backdrop) in [("light", NSAppearance.Name.aqua, Color(white: 0.92)),
                                             ("dark", .darkAqua, Color(white: 0.12))] {
            render(AppSwitcherView(model: model, background: .blur).padding(40).background(backdrop), appearance: appearance,
                   to: dir.appendingPathComponent("switcher-\(mode).png"))
        }
    }

    /// `PADLET_SNAPSHOT_ONLY=panel` renders only the pictures whose name contains that.
    private static func render<V: View>(_ view: V, appearance: NSAppearance.Name, to url: URL) {
        if let only = ProcessInfo.processInfo.environment["PADLET_SNAPSHOT_ONLY"], !url.lastPathComponent.contains(only) { return }
        let hosting = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)).environment(\.controlActiveState, .key))
        hosting.appearance = NSAppearance(named: appearance)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))   // an updater's answer changes the size
        let size = hosting.fittingSize
        let window = KeyLookingWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                                      backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = hosting
        hosting.frame = NSRect(origin: .zero, size: size)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        hosting.layoutSubtreeIfNeeded()
        guard let rep = bitmap(for: hosting) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        print("snapshot: \(url.lastPathComponent) \(Int(size.width))×\(Int(size.height))")
    }

    /// `PADLET_SNAPSHOT_SCALE=2` draws as on a Retina screen, whatever the screen is; without it, as the screen would.
    private static let scale = ProcessInfo.processInfo.environment["PADLET_SNAPSHOT_SCALE"].flatMap(Double.init).flatMap { $0 > 0 ? CGFloat($0) : nil }

    private static func bitmap(for view: NSView) -> NSBitmapImageRep? {
        guard let scale else { return view.bitmapImageRepForCachingDisplay(in: view.bounds) }
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * scale), pixelsHigh: Int(view.bounds.height * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB)
        rep?.size = view.bounds.size
        return rep
    }

    /// Controls draw their colours only in the key window; this one always says it is.
    private final class KeyLookingWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
        override var backingScaleFactor: CGFloat { PanelSnapshot.scale ?? super.backingScaleFactor }
        @objc(_hasActiveAppearance) var hasActiveAppearance: Bool { true }
        @objc(_hasKeyAppearance) var hasKeyAppearance: Bool { true }
        @objc(_hasActiveControls) var hasActiveControls: Bool { true }
    }
}

private extension LiveSource {
    static func sample(volume: Float? = 0.69, brightness: Float? = 0.44, muted: Bool = false, problem: PanelProblem? = nil) -> LiveSource {
        LiveSource(level: { $0 == .volume ? volume : $0 == .brightness ? brightness : nil }, muted: { muted },
                   problem: { problem }, launchAtLogin: { true })
    }
}
#endif
