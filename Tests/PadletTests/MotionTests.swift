// Tests/PadletTests/MotionTests.swift
// Reduce Motion: the switch follows macOS live, and nothing animates around it.

import AppKit
import SwiftUI
import XCTest
@testable import Padlet

final class MotionTests: XCTestCase {

    // MARK: The switch

    private var reduced = false

    private func makeMotion(_ center: NotificationCenter) -> Motion {
        Motion(source: { self.reduced }, center: center)
    }

    /// Changes the setting and posts what macOS posts, then lets the main queue deliver it.
    private func setReduced(_ value: Bool, _ center: NotificationCenter) {
        reduced = value
        center.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        let delivered = expectation(description: "delivered")
        DispatchQueue.main.async { DispatchQueue.main.async { delivered.fulfill() } }
        wait(for: [delivered], timeout: 2)
    }

    func testFollowsTheSystemSettingLive() {
        let center = NotificationCenter()
        let motion = makeMotion(center)
        XCTAssertFalse(motion.isReduced)
        setReduced(true, center)
        XCTAssertTrue(motion.isReduced)
        setReduced(false, center)
        XCTAssertFalse(motion.isReduced)
    }

    func testEveryKindAnimatesUnlessReduced() {
        let center = NotificationCenter()
        let motion = makeMotion(center)
        for kind in Motion.Kind.allCases { XCTAssertEqual(motion.animation(kind), kind.full, "\(kind)") }
        setReduced(true, center)
        for kind in Motion.Kind.allCases { XCTAssertEqual(motion.animation(kind), kind.reduced, "\(kind)") }
    }

    func testReducedNeverMovesOrLoops() {
        for kind in [Motion.Kind.layout, .level, .selection, .demo] { XCTAssertNil(kind.reduced, "\(kind)") }
        let fade = Animation.easeOut(duration: 0.15)
        for kind in [Motion.Kind.page, .state, .feedback] { XCTAssertEqual(kind.reduced, fade, "\(kind)") }
    }

    func testPopoverFollowsTheSwitch() {
        let center = NotificationCenter()
        let motion = makeMotion(center)
        let popover = NSPopover()
        let subscription = motion.drive(popover)
        defer { subscription.cancel() }
        XCTAssertTrue(popover.animates)
        setReduced(true, center)
        XCTAssertFalse(popover.animates)
        setReduced(false, center)
        XCTAssertTrue(popover.animates)
    }

    // MARK: Layers

    /// The whole movement is on the layer at once, and the layer itself already is where it ends.
    func testPlayHandsTheWholeMovementOver() throws {
        CATransaction.begin()   // a layer that is nowhere on screen loses its animations when the transaction ends
        defer { CATransaction.commit() }
        let layer = CALayer(), start = CACurrentMediaTime()
        let tracks = [MotionTrack<Double>(layer: layer, key: "opacity") { 1 - $0 / 2 },
                      MotionTrack<Double>(layer: layer, key: "position.x") { _ in 7 },
                      MotionTrack<Double>(layer: layer, key: "name", isSwapped: true) { $0 < 0.5 ? "a" : "b" }]
        Motion.play(tracks, from: start, for: 1) { $0 }

        XCTAssertEqual(layer.opacity, 0.5)
        XCTAssertEqual(layer.name, "b")
        let glide = try XCTUnwrap(layer.animation(forKey: "opacity") as? CAKeyframeAnimation)
        XCTAssertEqual(glide.values?.first as? Double, 1)
        XCTAssertEqual(glide.values?.last as? Double, 0.5)
        XCTAssertGreaterThan(glide.values?.count ?? 0, 100)
        XCTAssertEqual(glide.beginTime, start, accuracy: 0.001)
        XCTAssertEqual(glide.duration, 1)

        XCTAssertEqual(layer.position.x, 7)
        XCTAssertNil(layer.animation(forKey: "position.x"), "it doesn't change")

        let swap = try XCTUnwrap(layer.animation(forKey: "name") as? CAKeyframeAnimation)
        XCTAssertEqual(swap.calculationMode, .discrete)
        XCTAssertEqual(swap.values as? [String], ["a", "b"])
        XCTAssertEqual(swap.keyTimes, [0, 0.5, 1])
    }

    func testPlayReplacesWhatWasPlayingAndSkipsWhatIsOver() {
        CATransaction.begin()
        defer { CATransaction.commit() }
        let layer = CALayer(), now = CACurrentMediaTime()
        let track = [MotionTrack<Double>(layer: layer, key: "opacity") { $0 }]
        Motion.play(track, from: now, for: 1) { $0 }
        XCTAssertNotNil(layer.animation(forKey: "opacity"))
        Motion.play(track, from: now, for: 0) { _ in 0.3 }
        XCTAssertNil(layer.animation(forKey: "opacity"))
        XCTAssertEqual(layer.opacity, 0.3)
        Motion.play(track, from: now - 5, for: 1) { $0 }
        XCTAssertNil(layer.animation(forKey: "opacity"))
        XCTAssertEqual(layer.opacity, 1)
    }

    // MARK: Nothing goes around it

    /// Ways to animate, or to read the setting, that belong in Motion.swift only.
    private static let banned = [
        #"\bwithAnimation\b"#, #"\.animation\s*\("#, #"\.transition\s*\("#, #"\bTransaction\s*\(\s*animation"#,
        #"\brepeatForever\b"#, #"\b(TimelineView|phaseAnimator|keyframeAnimator|symbolEffect|contentTransition|matchedGeometryEffect)\b"#,
        #"\bNSAnimationContext\b"#, #"\.animator\s*\(\)"#, #"\.animates\s*="#, #"\banimate:\s*true"#, #"\bNSViewAnimation\b"#,
        #"\bCA\w*(Animation|Transition|DisplayLink)\w*"#, #"\bCVDisplayLink\w*"#,
        #"\baccessibility(Display)?(Should)?ReduceMotion\b"#,
    ]

    private static func violations(in source: String) -> [(line: Int, text: String)] {
        source.components(separatedBy: "\n").enumerated().compactMap { index, line in
            let code = line.components(separatedBy: "//")[0]
            guard banned.contains(where: { code.range(of: $0, options: .regularExpression) != nil }) else { return nil }
            return (index + 1, line.trimmingCharacters(in: .whitespaces))
        }
    }

    func testNothingAnimatesAroundTheSwitch() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/Padlet")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 20, "sources not found at \(root.path)")

        for file in files {
            let found = Self.violations(in: try String(contentsOf: file, encoding: .utf8))
            if file.lastPathComponent == "Motion.swift" {
                XCTAssertFalse(found.isEmpty, "the patterns no longer match real animation code")
                continue
            }
            for hit in found {
                XCTFail("\(file.lastPathComponent):\(hit.line) animates around Motion, so Reduce Motion misses it: \(hit.text)")
            }
        }
    }

    func testThePatternsCatchEachWayToAnimate() {
        for line in ["withAnimation { x = 1 }", "withAnimation(.spring()) {", ".animation(.easeOut, value: x)",
                     "Toggle(\"\", isOn: $on.animation())", ".transition(.slide)", "NSAnimationContext.runAnimationGroup {",
                     "window.animator().alphaValue = 0", "popover.animates = true", "setFrame(f, display: true, animate: true)",
                     "let a = CABasicAnimation(keyPath: \"position\")", "CATransition()", "TimelineView(.animation) {",
                     "NSWorkspace.shared.accessibilityDisplayShouldReduceMotion", "@Environment(\\.accessibilityReduceMotion) var r"] {
            XCTAssertEqual(Self.violations(in: line).count, 1, line)
        }
        for line in ["// withAnimation is banned", ".motion(.state, value: x)", "Motion.perform(.layout) {", "let transition = 1"] {
            XCTAssertTrue(Self.violations(in: line).isEmpty, line)
        }
    }
}
