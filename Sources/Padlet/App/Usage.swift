// App/Usage.swift
// `feature_opened` events for Pulse (app-shell TelemetryKit, configured in AppShell+Padlet.swift).
// Ids are short, stable snake_case names of what was used: never user content (no app names, keys,
// URLs, text or commands). Gestures and edge slides can fire many times a minute, so each id is sent
// at most once per `FeatureThrottle.interval`.

import Foundation
import TelemetryKit

/// At most one event per feature id per `interval` (in memory; a relaunch starts fresh).
struct FeatureThrottle {
    let interval: TimeInterval
    private var lastSent: [String: Date] = [:]

    init(interval: TimeInterval = 600) { self.interval = interval }

    /// True (and remembers `now`) when `id` wasn't let through within the last `interval`.
    mutating func allow(_ id: String, now: Date) -> Bool {
        if let last = lastSent[id], now.timeIntervalSince(last) < interval { return false }
        lastSent[id] = now
        return true
    }
}

enum Usage {

    /// Main thread only (`throttle` is not locked).
    private static var throttle = FeatureThrottle()

    /// Records `feature_opened {feature: id, …props}`, throttled per id. Safe from any thread.
    static func featureOpened(_ id: String, _ props: [String: TelemetryValue] = [:]) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { featureOpened(id, props) }
            return
        }
        MainActor.assumeIsolated {
            guard let telemetry = Telemetry.shared, telemetry.isEnabled,
                  throttle.allow(id, now: Date()) else { return }
            var all = props
            all["feature"] = .string(id)
            telemetry.track("feature_opened", all)
        }
    }

    // MARK: - Ids

    /// `gesture_three_finger_tap`, `gesture_corner_top_left`, `gesture_top_edge_swipe_left`, …
    static func gestureID(_ slot: GestureSlot) -> String { "gesture_" + snakeCase(slot.rawValue) }

    /// `edge_volume`, `edge_brightness`, `edge_keyboard_backlight`, `edge_scroll`, `edge_zoom`.
    static func edgeID(_ function: EdgeFunction) -> String { "edge_" + snakeCase(function.rawValue) }

    /// What kind of action a gesture ran: the built-in's id (`mission_control`), or only the kind for
    /// user-defined ones (`keystroke`, `open_app`, …) — never the key, app, URL, text or command.
    static func actionKind(_ action: GestureAction) -> String {
        switch action {
        case .none: return "none"
        case .builtin(let builtin): return snakeCase(builtin.rawValue)
        case .keystroke: return "keystroke"
        case .openApp: return "open_app"
        case .runShortcut: return "run_shortcut"
        case .openURL: return "open_url"
        case .pasteText: return "paste_text"
        case .runCommand: return "run_command"
        }
    }

    /// `threeFingerTap` → `three_finger_tap`.
    static func snakeCase(_ camel: String) -> String {
        var out = ""
        for ch in camel {
            if ch.isUppercase {
                if !out.isEmpty { out.append("_") }
                out.append(contentsOf: ch.lowercased())
            } else {
                out.append(ch)
            }
        }
        return out
    }
}
