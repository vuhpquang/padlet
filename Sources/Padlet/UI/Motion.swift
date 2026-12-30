// UI/Motion.swift
// The one switch for animation. Every animation in Padlet goes through here, so macOS's
// Reduce Motion (System Settings → Accessibility → Motion) reaches all of them at once, live.
// Reduced means nothing travels, grows or loops: a change is instant or a short fade.
//
//   Motion.perform(.layout) { expanded.toggle() }    instead of withAnimation
//   .motion(.state, value: isOn)                     instead of .animation(_:value:)
//   .motionPageTransition()                          instead of .transition
//   MotionFilm(full:reduced:clock:) { picture in … } instead of TimelineView, for something that plays once
//
// MotionTests fails when a file other than this one animates by itself.

import AppKit
import Combine
import SwiftUI

final class Motion: ObservableObject {

    static let shared = Motion()

    /// What an animation is for; its duration and its reduced form live here, not in views.
    enum Kind: CaseIterable {
        case page        // onboarding steps slide
        case layout      // disclosures, panel pages: rows and the panel's height move
        case state       // a badge changes colour
        case feedback    // a message or icon is replaced in place
        case level       // a meter grows or shrinks
        case selection   // the app switcher's highlight
        case demo        // the fingertip gliding on step 3's trackpad, forever

        var full: Animation {
            switch self {
            case .page: return .easeInOut(duration: 0.25)
            case .layout: return .easeInOut(duration: 0.15)
            case .state: return .easeOut(duration: 0.15)
            case .feedback: return .easeOut
            case .level: return .easeOut(duration: 0.2)
            case .selection: return .easeOut(duration: 0.12)
            case .demo: return .easeInOut(duration: 1.4).repeatForever(autoreverses: true)
            }
        }

        /// With Reduce Motion: a fade where only colour or opacity changes, else nil (an instant change).
        var reduced: Animation? {
            switch self {
            case .page, .state, .feedback: return .easeOut(duration: 0.15)
            case .layout, .level, .selection, .demo: return nil
            }
        }
    }

    @Published private(set) var isReduced: Bool

    private let source: () -> Bool
    private var subscription: AnyCancellable?

    init(source: @escaping () -> Bool = Motion.systemSetting,
         center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.source = source
        isReduced = source()
        subscription = center.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
    }

    private func refresh() {
        let now = source()
        if now != isReduced { isReduced = now }   // the notification also fires for contrast, transparency, …
    }

    private static func systemSetting() -> Bool {
        #if DEBUG
        // PADLET_REDUCE_MOTION=1|0 forces it, for snapshots and tests.
        if let forced = ProcessInfo.processInfo.environment["PADLET_REDUCE_MOTION"] { return forced == "1" }
        #endif
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func animation(_ kind: Kind) -> Animation? {
        isReduced ? kind.reduced : kind.full
    }

    static func perform<Result>(_ kind: Kind, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(shared.animation(kind), body)
    }

    /// The popover's own pop and its resizing between pages.
    func drive(_ popover: NSPopover) -> AnyCancellable {
        $isReduced.sink { [weak popover] in popover?.animates = !$0 }
    }
}

// MARK: - View modifiers

extension View {
    /// Animates changes of `value` the way `kind` allows.
    func motion<V: Equatable>(_ kind: Motion.Kind, value: V) -> some View {
        modifier(MotionValue(kind: kind, value: value))
    }

    /// Pages push sideways; reduced, they cross-fade in place.
    func motionPageTransition() -> some View {
        modifier(MotionPageTransition())
    }

    /// Reduced, this view's layout jumps to its new place even while the change around it fades.
    func motionStillWhenReduced() -> some View {
        modifier(MotionStill())
    }
}

private struct MotionValue<V: Equatable>: ViewModifier {
    @ObservedObject private var motion = Motion.shared
    let kind: Motion.Kind
    let value: V

    func body(content: Content) -> some View {
        content.animation(motion.animation(kind), value: value)
    }
}

private struct MotionPageTransition: ViewModifier {
    @ObservedObject private var motion = Motion.shared

    func body(content: Content) -> some View {
        content.transition(motion.isReduced
            ? .opacity
            : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                          removal: .move(edge: .leading).combined(with: .opacity)))
    }
}

private struct MotionStill: ViewModifier {
    @ObservedObject private var motion = Motion.shared

    func body(content: Content) -> some View {
        content.transaction { if motion.isReduced { $0.animation = nil } }
    }
}

// MARK: - Films

/// Something that plays once, written as values: what there is to draw at each moment.
protocol MotionScript: Equatable {
    associatedtype Picture
    var duration: TimeInterval { get }
    func picture(at time: TimeInterval) -> Picture
    /// The moment in this script that belongs to `time` in `other`, when one takes over from the other.
    func time(matching time: TimeInterval, in other: Self) -> TimeInterval
}

/// Where a film is. The view that shows the film owns it.
enum MotionClock: Equatable {
    case playing(since: Date)
    case held(at: TimeInterval)
    case ended

    func time(at now: Date, of duration: TimeInterval) -> TimeInterval {
        switch self {
        case .playing(let start): return min(max(now.timeIntervalSince(start), 0), duration)
        case .held(let time): return time
        case .ended: return duration
        }
    }
}

/// Plays `full` once, or `reduced` (where nothing travels) with Reduce Motion, and rests on the last picture:
/// at rest nothing ticks and nothing is drawn again. Switching the setting carries on from the same place.
struct MotionFilm<Script: MotionScript, Content: View>: View {
    let full: Script
    let reduced: Script
    @Binding var clock: MotionClock
    @ViewBuilder let content: (Script.Picture) -> Content

    @ObservedObject private var motion = Motion.shared

    private var isPlaying: Bool {
        if case .playing = clock { return true }
        return false
    }

    private func script(reduced isReduced: Bool) -> Script { isReduced ? reduced : full }

    var body: some View {
        let script = script(reduced: motion.isReduced)
        TimelineView(.animation(minimumInterval: nil, paused: !isPlaying)) { context in
            content(script.picture(at: clock.time(at: context.date, of: script.duration)))
        }
        .onChange(of: motion.isReduced) { isReduced in
            guard isPlaying else { return }
            let now = Date(), before = self.script(reduced: !isReduced)
            let place = self.script(reduced: isReduced).time(matching: clock.time(at: now, of: before.duration), in: before)
            clock = .playing(since: now.addingTimeInterval(-place))
        }
        .task(id: clock) {
            guard case .playing(let start) = clock else { return }
            let left = script.duration - Date().timeIntervalSince(start)
            if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
            if !Task.isCancelled { clock = .ended }
        }
    }
}
