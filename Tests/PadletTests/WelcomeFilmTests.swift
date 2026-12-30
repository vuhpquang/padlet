// Tests/PadletTests/WelcomeFilmTests.swift
// The onboarding's first page as values: what is on screen at each second, that nothing jumps between
// phases, that it stops, and that its words match what Padlet does out of the box.

import XCTest
@testable import Padlet

final class WelcomeFilmTests: XCTestCase {

    private let film = WelcomeFilm.full
    private let still = WelcomeFilm.reduced

    /// The one frame the full film draws at a time (only the reduced one overlaps two).
    private func frame(_ time: TimeInterval, line: UInt = #line) -> WelcomeFilm.Frame {
        let shots = film.picture(at: time)
        XCTAssertEqual(shots.count, 1, line: line)
        XCTAssertEqual(shots[0].opacity, 1, line: line)
        return shots[0].frame
    }

    private func times(_ film: WelcomeFilm, step: TimeInterval = 1.0 / 60) -> [TimeInterval] {
        Array(stride(from: 0, through: film.duration, by: step)) + [film.duration]
    }

    // MARK: The story

    func testPlaysTheFourStopsInOrder() {
        var seen: [WelcomeFilm.Phase] = []
        for t in times(film) where seen.last != film.phase(at: t) { seen.append(film.phase(at: t)) }
        XCTAssertEqual(seen, [.whole, .zoomIn, .right, .across, .left, .zoomOut, .overview])
    }

    func testStartsOnABareTrackpad() {
        let first = frame(0)
        XCTAssertEqual(first.camera, .whole)
        XCTAssertEqual(first.greeting, 1)
        for hidden in [first.title, first.strips, first.right.bar, first.left.bar, first.right.finger, first.left.finger,
                       first.right.headline, first.left.headline, first.right.readout, first.left.readout] {
            XCTAssertEqual(hidden, 0)
        }
        XCTAssertTrue(first.names.values.allSatisfy { $0 == 0 })
    }

    func testEachEdgeGetsItsCloseUp() {
        let right = frame(film.end(of: .right) - 0.3)
        XCTAssertEqual(right.camera, .right)
        XCTAssertEqual(right.right, .init(level: 0.86, bar: 1, finger: 1, headline: 1, readout: 1))
        XCTAssertEqual(right.left.readout, 0)

        let left = frame(film.end(of: .left) - 0.3)
        XCTAssertEqual(left.camera, .left)
        XCTAssertEqual(left.left, .init(level: 0.80, bar: 1, finger: 1, headline: 1, readout: 1))
        XCTAssertEqual(left.right.readout, 0)
    }

    func testTheCloseUpsMirrorEachOther() {
        let page = WelcomeFilm.pageWidth, pad = WelcomeFilm.Pad.size.width
        let rightEdge = WelcomeFilm.Camera.right.point(CGPoint(x: pad, y: 0)).x
        let leftEdge = WelcomeFilm.Camera.left.point(.zero).x
        XCTAssertEqual(rightEdge, 400)
        XCTAssertEqual(leftEdge, page - rightEdge)
        XCTAssertEqual(WelcomeFilm.Camera.right.zoom, WelcomeFilm.Camera.left.zoom)
    }

    func testEndsOnAllFourEdgesNamed() {
        let last = frame(film.duration)
        XCTAssertEqual(last.camera, .whole)
        XCTAssertEqual(last.title, 1)
        XCTAssertEqual(last.strips, 1)
        XCTAssertEqual(last.right.bar, 1)
        XCTAssertEqual(last.left.bar, 1)
        for zone in WelcomeFilm.Zone.allCases { XCTAssertEqual(last.names[zone], 1, "\(zone)") }
        for hidden in [last.greeting, last.right.finger, last.left.finger, last.right.headline, last.left.headline,
                       last.right.readout, last.left.readout] { XCTAssertEqual(hidden, 0) }
    }

    // MARK: Pace

    func testStaysOnItsLastPicture() {
        for film in [film, still] {
            XCTAssertEqual(film.picture(at: film.duration), film.picture(at: film.duration + 60))
            XCTAssertEqual(film.picture(at: 0), film.picture(at: -1))
        }
    }

    func testLongEnoughToReadAndShortEnoughToWait() {
        XCTAssertLessThan(film.duration, 12)
        XCTAssertLessThan(still.duration, 12)
        let step = 1.0 / 60
        func seconds(_ shown: (WelcomeFilm.Frame) -> Bool) -> Double {
            Double(times(film, step: step).filter { shown(frame($0)) }.count) * step
        }
        XCTAssertGreaterThan(seconds { $0.right.headline == 1 }, 2.4)
        XCTAssertGreaterThan(seconds { $0.left.headline == 1 }, 2.2)
        // The number has arrived and stands still.
        XCTAssertGreaterThan(seconds { $0.right.readout == 1 && $0.right.level == 0.86 }, 1)
        XCTAssertGreaterThan(seconds { $0.left.readout == 1 && $0.left.level == 0.80 }, 0.9)
    }

    func testTheNumberOnlyRises() {
        for side in [\WelcomeFilm.Frame.right.level, \WelcomeFilm.Frame.left.level] {
            let levels = times(film).map { frame($0)[keyPath: side] }
            XCTAssertEqual(levels, levels.sorted())
        }
    }

    /// Between two frames at 60 Hz nothing moves or fades by more than a small step, so no phase ends in a cut.
    func testNothingJumpsBetweenPhases() {
        let pad = WelcomeFilm.Pad.size
        let corners = [CGPoint.zero, CGPoint(x: pad.width, y: 0), CGPoint(x: 0, y: pad.height), CGPoint(x: pad.width, y: pad.height)]
        func amounts(_ f: WelcomeFilm.Frame) -> [Double] {
            [f.greeting, f.title, f.strips] + WelcomeFilm.Zone.allCases.map { f.names[$0] ?? 0 }
                + [f.right, f.left].flatMap { [$0.level, $0.bar, $0.finger, $0.headline, $0.readout] }
        }
        var before = frame(0)
        for t in times(film).dropFirst() {
            let now = frame(t)
            for corner in corners {
                let a = before.camera.point(corner), b = now.camera.point(corner)
                XCTAssertLessThan(hypot(a.x - b.x, a.y - b.y), 13, "camera at \(t)")
            }
            for (a, b) in zip(amounts(before), amounts(now)) { XCTAssertLessThan(abs(a - b), 0.13, "at \(t)") }
            before = now
        }
    }

    func testTheCameraNeverOvershoots() {
        for t in times(film) {
            let camera = frame(t).camera
            XCTAssertGreaterThanOrEqual(camera.zoom, WelcomeFilm.Camera.whole.zoom)
            XCTAssertLessThanOrEqual(camera.zoom, WelcomeFilm.Camera.right.zoom)
            XCTAssertGreaterThanOrEqual(camera.origin.x, WelcomeFilm.Camera.right.origin.x)
            XCTAssertLessThanOrEqual(camera.origin.x, WelcomeFilm.Camera.left.origin.x)
        }
    }

    // MARK: Reduce Motion

    func testReducedIsFourStillsThatFade() {
        let stills = WelcomeFilm.stills
        XCTAssertEqual(stills.count, 4)
        var seen = Set<Int>()
        for t in times(still) {
            let shots = still.picture(at: t)
            XCTAssertEqual(shots.map(\.opacity).reduce(0, +), 1, accuracy: 0.0001)
            for shot in shots {
                guard let index = stills.firstIndex(of: shot.frame) else { return XCTFail("something moves at \(t)") }
                seen.insert(index)
            }
        }
        XCTAssertEqual(seen, [0, 1, 2, 3])
    }

    func testReducedShowsTheSlideAsPrints() {
        XCTAssertTrue(WelcomeFilm.stills[1].right.prints)
        XCTAssertTrue(WelcomeFilm.stills[2].left.prints)
        for t in times(film) { XCTAssertFalse(frame(t).right.prints || frame(t).left.prints) }
    }

    func testBothEndOnTheSamePicture() {
        XCTAssertEqual(film.picture(at: film.duration), still.picture(at: still.duration))
    }

    func testSwitchingReduceMotionKeepsThePlace() {
        // Turned on: the still of the stop it was at, or was heading to, with no fade from the one before.
        for (t, index) in [(0.1, 0), (film.end(of: .whole) + 0.5, 1), (film.end(of: .right) - 1, 1),
                           (film.end(of: .right) + 0.5, 2), (film.end(of: .left) - 1, 2)] {
            let there = still.time(matching: t, in: film)
            XCTAssertEqual(still.picture(at: there), [.init(frame: WelcomeFilm.stills[index], opacity: 1)], "\(t)")
        }
        XCTAssertEqual(still.time(matching: film.end(of: .left) + 0.5, in: film), still.duration)
        // Turned off: the same stop, from its beginning.
        XCTAssertEqual(film.phase(at: film.time(matching: 3, in: still)), .right)
        XCTAssertEqual(film.time(matching: still.duration, in: still), film.duration)
    }

    // MARK: The clock

    func testTheClockStopsAtTheEnd() {
        let now = Date()
        XCTAssertEqual(MotionClock.playing(since: now).time(at: now.addingTimeInterval(3), of: 10), 3, accuracy: 0.0001)
        XCTAssertEqual(MotionClock.playing(since: now).time(at: now.addingTimeInterval(99), of: 10), 10)
        XCTAssertEqual(MotionClock.playing(since: now).time(at: now.addingTimeInterval(-1), of: 10), 0)
        XCTAssertEqual(MotionClock.ended.time(at: now, of: 10), 10)
        XCTAssertEqual(MotionClock.held(at: 4).time(at: now, of: 10), 4)
    }

    // MARK: The words

    /// The page tells newcomers what Padlet does before they change anything.
    func testTheWordsMatchTheDefaults() {
        let edge = EdgeSettings(), flags = FeatureFlags()
        XCTAssertTrue(flags.masterEnabled && flags.edgeControls)
        XCTAssertEqual(WelcomeFilm.Zone.right.name, edge.rightFunction.title)
        XCTAssertEqual(WelcomeFilm.Zone.left.name, edge.leftFunction.title)
        XCTAssertEqual(edge.rightFunction, .volume, "the film shows a percentage; another default needs another scene")
        XCTAssertEqual(edge.leftFunction, .brightness, "the film shows a percentage; another default needs another scene")
        XCTAssertTrue(edge.topAppSwitcher, "the top edge says “\(WelcomeFilm.Zone.top.name)”")
        XCTAssertTrue(edge.mediaStrip, "the bottom edge says “\(WelcomeFilm.Zone.bottom.name)”")
        XCTAssertTrue(edge.quickMute, "the corner says “\(WelcomeFilm.Zone.corner.name)”")
        XCTAssertFalse(edge.requireModifier, "a bare finger has to be enough")
    }
}
