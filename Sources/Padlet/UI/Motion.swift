// UI/Motion.swift
// The one switch for animation. Every animation in Padlet goes through here, so macOS's
// Reduce Motion (System Settings → Accessibility → Motion) reaches all of them at once, live.
// Reduced means nothing travels, grows or loops: a change is instant or a short fade.
//
//   Motion.perform(.layout) { expanded.toggle() }    instead of withAnimation
//   .motion(.state, value: isOn)                     instead of .animation(_:value:)
//   .motionPageTransition()                          instead of .transition
//   Motion.play(tracks, from:for:) { time in … }     instead of TimelineView or CAAnimation, for layers
//
// MotionTests fails when a file other than this one animates by itself.

import AppKit
import Combine
import QuartzCore
import SwiftUI

final class Motion: ObservableObject {

    static let shared = Motion()

    /// What an animation is for; its duration and its reduced form live here, not in views.
    enum Kind: CaseIterable {
        case page        // onboarding pages slide
        case layout      // another zone or page in the panel: rows and its height change
        case state       // a zone of the panel's trackpad changes colour
        case feedback    // a message or icon is replaced in place
        case level       // a meter grows or shrinks
        case selection   // the app switcher's highlight
        case demo        // the fingertip gliding on the last page's trackpad, forever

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

// MARK: - Layers

/// One property of one layer, and what it is in a given picture.
struct MotionTrack<Picture> {
    let layer: CALayer
    let key: String
    /// Swapped from one value to the next (a layer's contents) instead of gliding between them.
    var isSwapped = false
    let value: (Picture) -> Any
}

extension Motion {

    /// Plays `picture` over time on layers. The whole movement goes to the window server at once, which then draws
    /// it at every refresh of the display by itself: nothing runs in the app, so a busy main thread can't hold it up.
    /// (SwiftUI's TimelineView draws in the app and at most 120 times a second, which on a 144 Hz display shows
    /// every fifth picture twice.) `start` is on `CACurrentMediaTime`'s clock; the layers stay on the last picture.
    ///
    /// Reduce Motion is the caller's: hand over pictures that only fade.
    static func play<Picture>(_ tracks: [MotionTrack<Picture>], from start: TimeInterval, for duration: TimeInterval,
                              picture: (TimeInterval) -> Picture) {
        // Straight lines between points this close are a curve to the eye (off by less than a tenth of a point).
        let isOver = duration <= 0 || CACurrentMediaTime() >= start + duration
        let count = isOver ? 1 : Int((duration * 120).rounded(.up)) + 1
        let pictures = isOver ? [picture(max(duration, 0))] : (0..<count).map { picture(duration * Double($0) / Double(count - 1)) }

        CATransaction.begin()
        CATransaction.setDisableActions(true)   // layers animate every change by themselves otherwise
        for track in tracks {
            let values = pictures.map(track.value)
            track.layer.removeAnimation(forKey: track.key)
            track.layer.setValue(values[count - 1], forKeyPath: track.key)
            guard values.contains(where: { !($0 as AnyObject).isEqual(values[0]) }) else { continue }

            let animation = CAKeyframeAnimation(keyPath: track.key)
            if track.isSwapped {
                let changes = values.indices.filter { $0 == 0 || !(values[$0] as AnyObject).isEqual(values[$0 - 1]) }
                animation.calculationMode = .discrete
                animation.values = changes.map { values[$0] }
                animation.keyTimes = (changes.map { Double($0) / Double(count - 1) } + [1]) as [NSNumber]
            } else {
                animation.values = values
            }
            animation.beginTime = track.layer.convertTime(start, from: nil)
            animation.duration = duration
            animation.fillMode = .backwards
            track.layer.add(animation, forKey: track.key)
        }
        CATransaction.commit()
    }
}
