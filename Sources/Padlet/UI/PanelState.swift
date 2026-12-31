// UI/PanelState.swift
// What the menu bar panel remembers (page, zone, number of fingers) and what it reads from the Mac while it is open.
// The levels are an object of their own: only the views that show a level follow it, so a volume change
// redraws two strips and one number, not the panel.

import AppKit
import AppShellCore
import SwiftUI

// MARK: - Routing

enum PanelPage: Equatable {
    case main, settings, profiles, profile(UUID)
}

final class PanelRouter: ObservableObject {
    static let shared = PanelRouter()

    private enum Key {
        static let zone = "panelZone"
        static let fingers = "panelFingers"
    }

    @Published var page: PanelPage = .main
    /// The zone picked on the trackpad, kept across launches.
    @Published var zone: TrackpadZone { didSet { if zone != oldValue { defaults.set(zone.rawValue, forKey: Key.zone) } } }
    /// The number of fingers picked in the middle zone, kept across launches.
    @Published var fingers: Int { didSet { if fingers != oldValue { defaults.set(fingers, forKey: Key.fingers) } } }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        zone = defaults.string(forKey: Key.zone).flatMap(TrackpadZone.init) ?? .left
        let saved = defaults.integer(forKey: Key.fingers)
        fingers = TrackpadZone.fingerCounts.contains(saved) ? saved : 3
    }

    func go(_ page: PanelPage) {
        Motion.perform(.layout) { self.page = page }
    }

    func pick(_ zone: TrackpadZone) {
        Motion.perform(.layout) { self.zone = zone }
    }

    /// Esc and the back button.
    func back() {
        if case .profile = page { go(.profiles) } else { go(.main) }
    }
}

// MARK: - Live status

/// What is wrong, worst first. Nothing wrong = the panel says nothing.
enum PanelProblem: Equatable {
    case accessibility   // no permission: Padlet sees nothing and can do nothing
    case unsupported     // this macOS doesn't have the framework that reads the trackpad
    case noTrackpad

    static func current(granted: Bool, supported: Bool, trackpad: Bool) -> PanelProblem? {
        !supported ? .unsupported : !granted ? .accessibility : !trackpad ? .noTrackpad : nil
    }
}

/// Where the live values come from: the Mac, or fixed values in snapshots and tests.
struct LiveSource {
    var level: (EdgeFunction) -> Float?
    var muted: () -> Bool
    var problem: () -> PanelProblem?
    var launchAtLogin: () -> Bool

    static let mac = LiveSource(
        level: { function in
            switch function {
            case .volume: return VolumeControl.get()
            case .brightness: return BrightnessControl.get()
            default: return nil
            }
        },
        muted: { VolumeControl.isMuted() ?? false },
        problem: {
            .current(granted: PermissionsManager.isAccessibilityGranted(), supported: MultitouchFramework.shared.isAvailable,
                     trackpad: !GestureCoordinator.shared.isMissingTrackpad)
        },
        launchAtLogin: { LaunchAtLogin.isEnabled })
}

final class EdgeLevels: ObservableObject {
    @Published private(set) var values: [EdgeFunction: Float] = [:]
    @Published private(set) var muted = false

    fileprivate func read(_ source: LiveSource) {
        var now: [EdgeFunction: Float] = [:]
        for function in EdgeFunction.allCases where function.kind == .level { now[function] = source.level(function) }
        if now != values { values = now }
        let isMuted = source.muted()
        if isMuted != muted { muted = isMuted }
    }

    /// 0…1, or nil when this Mac can't say (an external display's brightness, an HDMI output's volume).
    func value(_ function: EdgeFunction) -> Float? {
        guard let value = values[function] else { return nil }
        return function == .volume && muted ? 0 : value
    }

    func symbol(_ function: EdgeFunction) -> String {
        function == .volume && muted ? "speaker.slash.fill" : function.symbol
    }

    func text(_ function: EdgeFunction) -> String? {
        guard let value = value(function) else { return nil }
        return function == .volume && muted ? "Muted" : "\(Int((value * 100).rounded()))%"
    }
}

/// Polled while the panel or the Settings window is open. Publishes only real changes.
final class LiveStatus: ObservableObject {
    @Published private(set) var problem: PanelProblem?
    @Published private(set) var launchAtLogin = false
    let levels = EdgeLevels()

    var accessibilityGranted: Bool { problem != .accessibility }

    private let source: LiveSource
    private var timer: Timer?
    private var ticks = 0

    init(source: LiveSource = .mac) {
        self.source = source
        refresh()
    }

    func start() {
        refresh()
        timer?.invalidate()
        ticks = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// The levels four times a second, the rest once.
    private func tick() {
        ticks += 1
        if ticks % 4 == 0 { refresh() } else { levels.read(source) }
    }

    func refresh() {
        levels.read(source)
        let problem = source.problem(), login = source.launchAtLogin()
        if problem != self.problem { self.problem = problem }
        if login != launchAtLogin { launchAtLogin = login }
    }
}
