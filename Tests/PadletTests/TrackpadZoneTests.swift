// Tests/PadletTests/TrackpadZoneTests.swift
// The menu bar panel's trackpad: nothing is lost between the zones, a zone looks like what it does now, the drawing
// holds together, and arrow keys reach every zone. Plus what the panel remembers and how it reads the levels.

import AppKit
import SwiftUI
import XCTest
@testable import Padlet

final class TrackpadZoneTests: XCTestCase {

    private var model = ZoneModel(flags: FeatureFlags(), edge: EdgeSettings(), mapping: .defaults)

    // MARK: Where things are set

    func testEveryGestureSlotIsInExactlyOnePlace() {
        var slots: [GestureSlot] = []
        for zone in TrackpadZone.allCases where zone != .fingers { slots += zone.families(fingers: 3).flatMap(GestureSlot.slots) }
        for fingers in TrackpadZone.fingerCounts { slots += TrackpadZone.fingers.families(fingers: fingers).flatMap(GestureSlot.slots) }
        XCTAssertEqual(slots.count, GestureSlot.allCases.count)
        XCTAssertEqual(Set(slots), Set(GestureSlot.allCases))
    }

    func testFamilySwitchesReachTheirOwnFlagOnly() {
        for family in GestureFamily.allCases {
            var flags = FeatureFlags()
            flags.setEnabled(family, !flags.isEnabled(family))
            for other in GestureFamily.allCases {
                XCTAssertEqual(flags.isEnabled(other) != FeatureFlags().isEnabled(other), other == family, "\(family) → \(other)")
            }
        }
    }

    func testRowTitles() {
        XCTAssertEqual(GestureSlot.threeFingerFromLeft.rowTitle, "From left")
        XCTAssertEqual(GestureSlot.fourFingerClick.rowTitle, "Click (hold)")
        XCTAssertEqual(GestureSlot.cornerBottomRight.rowTitle, "Bottom right")
        for family in GestureFamily.allCases {
            let titles = GestureSlot.slots(in: family).map(\.rowTitle)
            XCTAssertEqual(Set(titles).count, titles.count, "\(family)")
        }
    }

    // MARK: What a zone shows

    func testSideEdgesWearTheFunctionAssignedNow() {
        XCTAssertEqual(model.face(.left), ZoneFace(job: .slide(.brightness), symbols: ["sun.max.fill"], summary: "Brightness"))
        XCTAssertEqual(model.face(.right).job, .slide(.volume))
        (model.edge.leftFunction, model.edge.rightFunction) = (model.edge.rightFunction, model.edge.leftFunction)
        XCTAssertEqual(model.face(.left), ZoneFace(job: .slide(.volume), symbols: ["speaker.wave.2.fill"], summary: "Volume"))
        XCTAssertEqual(model.face(.left).paint, .volume)
        XCTAssertEqual(model.face(.right).paint, .brightness)
    }

    func testOnlyVolumeAndBrightnessHaveALevel() {
        for function in EdgeFunction.allCases {
            model.edge.leftFunction = function
            XCTAssertEqual(model.face(.left).level, [.volume, .brightness].contains(function) ? function : nil)
            XCTAssertEqual(model.face(.left).isOn, function != .off)
        }
    }

    func testEdgeControlsOffTurnsTheEdgesOffButNotTheGestures() {
        model.flags.edgeControls = false
        for zone in [TrackpadZone.left, .right, .bottom] { XCTAssertEqual(model.face(zone).paint, .off, "\(zone)") }
        XCTAssertEqual(model.face(.left).symbols, ["sun.max.fill"], "it still says what comes back")
        XCTAssertEqual(model.face(.top).job, .gestures, "the swipe is a gesture")
        XCTAssertEqual(model.face(.corners).job, .gestures, "force click has Mission Control by default")
        XCTAssertTrue(model.face(.fingers).isOn)
    }

    func testMasterSwitchTurnsEverythingOff() {
        model.flags.masterEnabled = false
        for zone in TrackpadZone.allCases { XCTAssertFalse(model.face(zone).isOn, "\(zone)") }
    }

    func testTopEdge() {
        XCTAssertEqual(model.face(.top).job, .switchApps)
        XCTAssertEqual(model.face(.top).summary, "App switcher and swipe")
        model.edge.topAppSwitcher = false
        XCTAssertEqual(model.face(.top).symbols, ["arrow.left.and.right"])
        model.mapping[.topEdgeSwipeLeft] = .none
        XCTAssertTrue(model.face(.top).isOn, "one direction still does something")
        model.mapping[.topEdgeSwipeRight] = .none
        XCTAssertFalse(model.face(.top).isOn, "a swipe that does nothing is off")
    }

    func testBottomEdgeShowsWhatEachDirectionDoes() {
        XCTAssertEqual(model.face(.bottom).symbols, ["backward.fill", "forward.fill"])
        model.edge.invertMediaSwipe = true
        XCTAssertEqual(model.face(.bottom).symbols, ["forward.fill", "backward.fill"])
        model.edge.mediaTap = true
        XCTAssertEqual(model.face(.bottom).symbols, ["forward.fill", "playpause.fill", "backward.fill"])
        model.edge.mediaStrip = false
        XCTAssertEqual(model.face(.bottom).symbols, ["playpause.fill"], "the double tap works without the strip")
        model.edge.mediaTap = false
        XCTAssertFalse(model.face(.bottom).isOn)
    }

    func testCorners() {
        XCTAssertEqual(model.face(.corners).job, .mute)
        model.edge.quickMute = false
        XCTAssertEqual(model.face(.corners).job, .gestures)
        model.flags.cornerForceClick = false
        XCTAssertFalse(model.face(.corners).isOn)
    }

    func testFingersFollowTheNumberPicked() {
        XCTAssertFalse(model.face(.fingers, fingers: 2).isOn, "two-finger edge swipes are off by default")
        XCTAssertTrue(model.face(.fingers, fingers: 3).isOn)
        model.flags.threeFinger = false
        XCTAssertFalse(model.face(.fingers, fingers: 3).isOn)
        model.flags.threeFingerEdgeSwipe = true
        XCTAssertTrue(model.face(.fingers, fingers: 3).isOn)
        for fingers in TrackpadZone.fingerCounts { XCTAssertEqual(PadLayout.touching(fingers).count, fingers) }
    }

    func testEverySymbolExists() {
        var faces = TrackpadZone.allCases.map { model.face($0) }
        for function in EdgeFunction.allCases { model.edge.leftFunction = function; faces.append(model.face(.left)) }
        (model.edge.topAppSwitcher, model.edge.quickMute, model.edge.mediaTap) = (false, false, true)
        faces += TrackpadZone.allCases.map { model.face($0) }
        model.flags.masterEnabled = false
        faces += TrackpadZone.allCases.map { model.face($0) }
        for symbol in Set(faces.flatMap(\.symbols)) {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
    }

    // MARK: The drawing

    func testZonesFillThePadWithoutOverlapping() {
        let pad = CGRect(origin: .zero, size: PadLayout.size).insetBy(dx: PadLayout.inset, dy: PadLayout.inset)
        for zone in TrackpadZone.allCases {
            let frame = PadLayout.frame(zone)
            XCTAssertTrue(pad.contains(frame), "\(zone)")
            XCTAssertEqual(frame, frame.integral, "\(zone) is on whole points")
            for other in TrackpadZone.allCases where other != zone {
                XCTAssertFalse(frame.insetBy(dx: -PadLayout.gap + 0.5, dy: -PadLayout.gap + 0.5).intersects(PadLayout.frame(other)),
                               "\(zone) and \(other) are closer than the gap")
            }
        }
        XCTAssertEqual(PadLayout.size.width, Theme.panelWidth - 2 * Theme.Space.edge)
    }

    func testFingertipsLieInTheMiddle() {
        let middle = CGRect(origin: .zero, size: PadLayout.frame(.fingers).size)
        for tip in PadLayout.fingertips {
            XCTAssertTrue(middle.insetBy(dx: Theme.Size.fingertip, dy: Theme.Size.fingertip).contains(tip))
        }
    }

    // MARK: Arrow keys

    func testArrowKeysReachEveryZoneAndComeBack() {
        for start in TrackpadZone.allCases {
            var reached: Set = [start], next = [start]
            while let zone = next.popLast() {
                for direction in TrackpadZone.Direction.allCases {
                    if let other = zone.neighbour(direction), reached.insert(other).inserted { next.append(other) }
                }
            }
            XCTAssertEqual(reached, Set(TrackpadZone.allCases), "from \(start)")
        }
    }

    func testArrowKeysGoTheWayTheyPoint() {
        for zone in TrackpadZone.allCases {
            let from = PadLayout.frame(zone)
            for direction in TrackpadZone.Direction.allCases {
                guard let other = zone.neighbour(direction) else { continue }
                let to = PadLayout.frame(other)
                switch direction {
                case .left: XCTAssertLessThan(to.midX, from.midX, "\(zone) ← \(other)")
                case .right: XCTAssertGreaterThan(to.midX, from.midX, "\(zone) → \(other)")
                case .up: XCTAssertLessThan(to.midY, from.midY, "\(zone) ↑ \(other)")
                case .down: XCTAssertGreaterThan(to.midY, from.midY, "\(zone) ↓ \(other)")
                }
            }
        }
    }

    // MARK: What the panel remembers

    func testThePickedZoneSurvivesARelaunch() throws {
        let name = "PadletTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let first = PanelRouter(defaults: defaults)
        XCTAssertEqual(first.zone, .left)
        XCTAssertEqual(first.fingers, 3)
        first.pick(.corners)
        first.fingers = 5
        let second = PanelRouter(defaults: defaults)
        XCTAssertEqual(second.zone, .corners)
        XCTAssertEqual(second.fingers, 5)
        defaults.set("somewhere", forKey: "panelZone")
        defaults.set(9, forKey: "panelFingers")
        let broken = PanelRouter(defaults: defaults)
        XCTAssertEqual(broken.zone, .left)
        XCTAssertEqual(broken.fingers, 3)
    }

    func testBackGoesOnePageUp() {
        let router = PanelRouter(defaults: UserDefaults())
        router.page = .profile(UUID())
        router.back()
        XCTAssertEqual(router.page, .profiles)
        router.back()
        XCTAssertEqual(router.page, .main)
    }

    // MARK: Live values

    private final class Fake {
        var volume: Float? = 0.5, brightness: Float?, muted = false, problem: PanelProblem?
        var source: LiveSource {
            LiveSource(level: { $0 == .volume ? self.volume : self.brightness }, muted: { self.muted },
                       problem: { self.problem }, launchAtLogin: { false })
        }
    }

    /// A level that moves redraws the views that show it and nothing else; an unchanged Mac redraws nothing.
    func testOnlyRealChangesArePublished() {
        let mac = Fake()
        let live = LiveStatus(source: mac.source)
        var panel = 0, levels = 0
        let watchers = [live.objectWillChange.sink { panel += 1 }, live.levels.objectWillChange.sink { levels += 1 }]
        defer { watchers.forEach { $0.cancel() } }
        live.refresh()
        XCTAssertEqual([panel, levels], [0, 0])
        mac.volume = 0.6
        live.refresh()
        XCTAssertEqual([panel, levels], [0, 1])
        mac.problem = .accessibility
        live.refresh()
        XCTAssertEqual([panel, levels], [1, 1])
        XCTAssertFalse(live.accessibilityGranted)
    }

    func testLevelsInWords() {
        let mac = Fake()
        let live = LiveStatus(source: mac.source)
        XCTAssertEqual(live.levels.text(.volume), "50%")
        XCTAssertNil(live.levels.text(.brightness), "an external display doesn't say")
        mac.muted = true
        live.refresh()
        XCTAssertEqual(live.levels.text(.volume), "Muted")
        XCTAssertEqual(live.levels.value(.volume), 0)
        XCTAssertEqual(live.levels.symbol(.volume), "speaker.slash.fill")
    }

    func testTheWorstProblemComesFirst() {
        XCTAssertNil(PanelProblem.current(granted: true, supported: true, trackpad: true))
        XCTAssertEqual(PanelProblem.current(granted: true, supported: true, trackpad: false), .noTrackpad)
        XCTAssertEqual(PanelProblem.current(granted: false, supported: true, trackpad: false), .accessibility)
        XCTAssertEqual(PanelProblem.current(granted: false, supported: false, trackpad: false), .unsupported)
    }

    // MARK: Colours

    /// Ink is text: 4.5:1 on the zone it lies on, on a card and on the panel, in light and dark.
    func testInkIsReadable() throws {
        func luminance(_ color: NSColor) -> CGFloat {
            let c = color.usingColorSpace(.sRGB)!
            let parts = [c.redComponent, c.greenComponent, c.blueComponent].map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        }
        let paints: [Theme.Paint] = [.accent, .volume, .brightness, .keyboard, .scroll, .songs, .mute, .off]
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                for (i, paint) in paints.enumerated() {
                    let ink = luminance(NSColor(paint.ink))
                    for (what, color) in [("tint", NSColor(paint.tint)), ("card", NSColor(Theme.card)), ("window", .windowBackgroundColor)] {
                        let behind = luminance(color)
                        let ratio = (max(ink, behind) + 0.05) / (min(ink, behind) + 0.05)
                        XCTAssertGreaterThanOrEqual(ratio, 4.5, "paint \(i) on \(what), \(name.rawValue)")
                    }
                }
            }
        }
    }
}
