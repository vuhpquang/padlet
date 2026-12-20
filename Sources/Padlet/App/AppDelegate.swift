// App/AppDelegate.swift
// Launch sequence:
//   1. Event taps (click suppressor, cursor freezer) and the menu bar item.
//   2. First launch: turn on Open at Login and show the welcome window, which asks for
//      Accessibility itself. Later launches: prompt for Accessibility only if missing.
//   3. Start the gesture engine as soon as Accessibility is granted.
// Also restarts the engine around sleep/wake (device handles and event taps go stale).

import AppShellCore
import TelemetryKit
import UpdaterKit
import AboutKit
import AppKit
import ApplicationServices
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var menuBarController: MenuBarController!
    private let permissionsManager = PermissionsManager()
    private var onboarding: OnboardingWindowController?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // First, so `app_launched` is recorded and the snapshot's Updates pane shows the Privacy switch
        // (DEBUG builds send nothing).
        MainActor.assumeIsolated { Telemetry.configurePadlet() }

        #if DEBUG
        if PanelSnapshot.runIfRequested() { return }
        #endif

        _ = ClickSuppressor.shared
        _ = CursorFreezer.shared

        followAppearanceSetting()
        followToggleHotKey()
        AppMenu.install(target: self)
        menuBarController = MenuBarController()
        menuBarController.onShowWelcome = { [weak self] in self?.showOnboarding() }
        MainActor.assumeIsolated {
            Updater.shared.startAutomaticChecks()
            WhatsNewTracker.shared.evaluateLaunch()
        }
        applyOpenAtLoginDefault()

        if !Preferences.shared.general.onboardingCompleted {
            showOnboarding()
        } else if !PermissionsManager.isAccessibilityGranted() {
            permissionsManager.requestAccessibilityPermission()
        }

        if PermissionsManager.isAccessibilityGranted() {
            GestureCoordinator.shared.start()
        } else {
            menuBarController.showPermissionWarning()
            permissionsManager.pollUntilGranted { [weak self] in
                self?.menuBarController.hidePermissionWarning()
                ClickSuppressor.shared.reinstall()   // taps created before the grant are inert
                CursorFreezer.shared.reinstall()
                GestureCoordinator.shared.start()
            }
        }

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(machineWillSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(machineDidWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        GestureCoordinator.shared.stop()
        CursorFreezer.shared.release()
    }

    // MARK: - App menu actions

    @objc func showAbout(_ sender: Any?) { AppWindows.shared.showAbout() }

    @objc func showSettings(_ sender: Any?) { AppWindows.shared.showSettings() }

    @objc func showWelcome(_ sender: Any?) { showOnboarding() }

    @objc func checkForUpdates(_ sender: Any?) { AppWindows.shared.checkForUpdates() }

    @objc func showWhatsNew(_ sender: Any?) { AppWindows.shared.showWhatsNew() }

    // MARK: - Onboarding

    func showOnboarding() {
        Usage.featureOpened("onboarding")
        if onboarding == nil {
            onboarding = OnboardingWindowController { [weak self] in
                Preferences.shared.general.onboardingCompleted = true
                self?.onboarding = nil
            }
        }
        onboarding?.show()
    }

    // MARK: - Settings side effects

    private func followAppearanceSetting() {
        Preferences.shared.$general
            .map(\.appearance)
            .removeDuplicates()
            .sink { mode in
                switch mode {
                case .system: NSApp.appearance = nil
                case .light:  NSApp.appearance = NSAppearance(named: .aqua)
                case .dark:   NSApp.appearance = NSAppearance(named: .darkAqua)
                }
            }
            .store(in: &cancellables)
    }

    /// Keeps the "turn Padlet on/off" hotkey registered to whatever the setting says.
    private func followToggleHotKey() {
        Preferences.shared.$general
            .map(\.toggleHotKey)
            .removeDuplicates()
            .sink { combo in
                GlobalHotKey.shared.register(combo) {
                    let prefs = Preferences.shared
                    prefs.flags.masterEnabled.toggle()
                    Usage.featureOpened("toggle_hotkey")
                    TrackpadHaptics.shared.tick(deviceID: nil)
                    Log.info("Hotkey: Padlet \(prefs.flags.masterEnabled ? "on" : "off")")
                }
            }
            .store(in: &cancellables)
    }

    /// Open at Login defaults to on: registered once on first launch, then left to the user.
    private func applyOpenAtLoginDefault() {
        let prefs = Preferences.shared
        guard !prefs.general.openAtLoginDefaultApplied else { return }
        if Bundle.main.bundleURL.pathExtension == "app" {
            if let error = LaunchAtLogin.set(true) { Log.error("Open at Login: \(error)") }
        }
        prefs.general.openAtLoginDefaultApplied = true
    }

    // MARK: - Sleep / wake

    @objc private func machineWillSleep(_ note: Notification) {
        GestureCoordinator.shared.stop()
    }

    @objc private func machineDidWake(_ note: Notification) {
        // Give HID services a moment before re-enumerating devices.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard PermissionsManager.isAccessibilityGranted() else { return }
            ClickSuppressor.shared.reinstall()
            CursorFreezer.shared.reinstall()
            GestureCoordinator.shared.start()
        }
    }
}
