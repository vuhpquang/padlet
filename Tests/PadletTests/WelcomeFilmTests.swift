// Tests/PadletTests/WelcomeFilmTests.swift
// The welcome guide's trackpad as values: what each step shows and when, that a press always carries on
// from the picture on screen, that a step stops by itself, and that its words match the defaults.

import XCTest
@testable import Padlet

final class WelcomeFilmTests: XCTestCase {

    private typealias Film = WelcomeFilm
    private typealias Step = WelcomeFilm.Step
    private typealias Playback = WelcomeFilm.Playback

    private let refresh = 1.0 / 144

    /// Every step as it plays when Next is pressed on the one before, at rest.
    private func plays() -> [Film.Movement] {
        Step.allCases.map { Film.Movement(playing: $0, from: $0.opening) }
    }

    private func times(_ duration: TimeInterval, step: TimeInterval = 1.0 / 144) -> [TimeInterval] {
        Array(stride(from: 0, through: duration, by: step)) + [duration]
    }

    // MARK: What each step shows

    func testTheStepsAreWelcomeVolumeBrightnessOverview() {
        XCTAssertEqual(Step.allCases, [.welcome, .volume, .brightness, .overview])
        XCTAssertEqual(Step.allCases.map(\.rest.camera), [.whole, .right, .left, .whole])
    }

    func testWelcomeIsABareTrackpad() {
        let rest = Step.welcome.rest
        XCTAssertEqual(rest.greeting, 1)
        for path in Film.Frame.opacities where path != \.greeting { XCTAssertEqual(rest[keyPath: path], 0) }
    }

    func testEachSideGetsItsCloseUp() {
        let volume = Step.volume.rest, brightness = Step.brightness.rest
        XCTAssertEqual(volume.right, .init(level: 0.86, bar: 1, finger: 1, headline: 1, readout: 1))
        XCTAssertEqual(volume.left.bar, 0)
        XCTAssertEqual(brightness.left, .init(level: 0.80, bar: 1, finger: 1, headline: 1, readout: 1))
        XCTAssertEqual(brightness.right, .init(level: 0.86, bar: 1))
        for rest in [volume, brightness] { XCTAssertEqual([rest.greeting, rest.title, rest.strips], [0, 0, 0]) }
    }

    func testTheCloseUpsMirrorEachOther() {
        let pad = Film.Pad.size.width
        let rightEdge = Film.Camera.right.point(CGPoint(x: pad, y: 0)).x, leftEdge = Film.Camera.left.point(.zero).x
        XCTAssertEqual(rightEdge, 400)
        XCTAssertEqual(leftEdge, Film.pageWidth - rightEdge)
        XCTAssertEqual(Film.Camera.right.zoom, Film.Camera.left.zoom)
    }

    func testOverviewNamesEveryPlace() {
        let rest = Step.overview.rest
        XCTAssertEqual([rest.title, rest.strips, rest.right.bar, rest.left.bar], [1, 1, 1, 1])
        for zone in Film.Zone.allCases { XCTAssertEqual(rest[name: zone], 1, "\(zone)") }
        for hidden in [rest.greeting, rest.right.finger, rest.left.finger, rest.right.headline, rest.left.headline,
                       rest.right.readout, rest.left.readout] { XCTAssertEqual(hidden, 0) }
    }

    // MARK: Pace

    func testEachStepSettlesInAboutTwoSecondsAndStays() {
        for play in plays() {
            XCTAssertLessThanOrEqual(play.duration, 2, "\(play.step)")
            XCTAssertGreaterThan(play.duration, 0.5, "\(play.step): Replay has to show something")
            for t in [play.duration, play.duration + 60] { XCTAssertEqual(play.frame(at: t), play.step.rest, "\(play.step)") }
            XCTAssertEqual(play.frame(at: -1), play.step.opening)
        }
    }

    /// The point has been made within a second: the words stand, and the finger is on its way.
    func testThePointIsClearInTheFirstSecond() {
        let volume = Film.Movement(playing: .volume, from: Step.welcome.rest)
        let brightness = Film.Movement(playing: .brightness, from: Step.volume.rest)
        XCTAssertEqual(volume.frame(at: 0.7).right.headline, 1)
        XCTAssertEqual(brightness.frame(at: 0.7).left.headline, 1)
        XCTAssertGreaterThan(volume.frame(at: 1).right.level, 0.22 + 0.15)
        XCTAssertGreaterThan(brightness.frame(at: 1).left.level, 0.30 + 0.10)
        XCTAssertEqual(Film.Movement(playing: .overview, from: Step.brightness.rest).frame(at: 1), Step.overview.rest)
        XCTAssertEqual(Film.Movement(playing: .welcome, from: Step.welcome.opening).frame(at: 1), Step.welcome.rest)
    }

    /// A press is answered at once: a twentieth of a second later the trackpad has visibly set off.
    func testMovesAsSoonAsItIsAsked() {
        for play in plays() where play.step != .welcome {
            let corner = CGPoint(x: Film.Pad.size.width, y: 0)
            let a = play.frame(at: 0).camera.point(corner), b = play.frame(at: 0.05).camera.point(corner)
            XCTAssertGreaterThan(hypot(a.x - b.x, a.y - b.y), 3, "\(play.step)")
        }
    }

    func testTheNumberOnlyRises() {
        for (step, side) in [(Step.volume, \Film.Frame.right.level), (.brightness, \.left.level)] {
            let play = Film.Movement(playing: step, from: step.opening)
            let levels = times(play.duration).map { play.frame(at: $0)[keyPath: side] }
            XCTAssertEqual(levels, levels.sorted(), "\(step)")
        }
    }

    // MARK: Nothing jumps

    private static let corners = [CGPoint.zero, CGPoint(x: Film.Pad.size.width, y: 0), CGPoint(x: 0, y: Film.Pad.size.height),
                                  CGPoint(x: Film.Pad.size.width, y: Film.Pad.size.height)]

    /// The furthest anything on the trackpad moves, and the most anything fades, between two pictures.
    private func change(_ a: Film.Frame, _ b: Film.Frame) -> (points: Double, opacity: Double) {
        var moved = Self.corners.map { corner -> Double in
            let p = a.camera.point(corner), q = b.camera.point(corner)
            return hypot(p.x - q.x, p.y - q.y)
        }
        for side in [\Film.Frame.right, \.left] where a[keyPath: side].bar > 0 && b[keyPath: side].bar > 0 {
            moved.append(abs(Film.Pad.y(at: a[keyPath: side].level) - Film.Pad.y(at: b[keyPath: side].level)) * a.camera.zoom)
        }
        return (moved.max()!, Film.Frame.opacities.map { abs(a[keyPath: $0] - b[keyPath: $0]) }.max()!)
    }

    func testNothingJumpsWhileAStepPlays() {
        for play in plays() {
            for t in times(play.duration) {
                let step = change(play.frame(at: t), play.frame(at: t + refresh))
                XCTAssertLessThan(step.points, 11, "\(play.step) at \(t)")
                XCTAssertLessThan(step.opacity, 0.06, "\(play.step) at \(t)")
            }
        }
    }

    func testTheCameraNeverRunsPastItsStops() {
        for play in plays() {
            let from = play.step.opening.camera, to = play.step.rest.camera
            for t in times(play.duration) {
                let camera = play.frame(at: t).camera
                XCTAssertTrue((min(from.zoom, to.zoom)...max(from.zoom, to.zoom)).contains(camera.zoom), "\(play.step) at \(t)")
                XCTAssertTrue((min(from.origin.x, to.origin.x)...max(from.origin.x, to.origin.x)).contains(camera.origin.x), "\(play.step) at \(t)")
            }
        }
    }

    // MARK: Pressing while it moves

    /// Next or Back at any moment: the picture carries on from where it was, at the speed it had.
    func testNextAndBackCarryOnFromThePictureOnScreen() {
        for step in Step.allCases {
            for press in stride(from: 0.0, through: 2.0, by: 0.05) {
                for other in [Step(rawValue: step.rawValue + 1), step.previous].compactMap({ $0 }) {
                    var film = Playback(playing: step, at: 100)
                    let before = film.shots(at: 100 + press - refresh), at = film.shots(at: 100 + press)
                    if other.rawValue > step.rawValue { film.next(to: other, at: 100 + press, reduced: false) }
                    else { film.back(to: other, at: 100 + press, reduced: false) }
                    XCTAssertEqual(film.shots(at: 100 + press), at, "\(step) → \(other) at \(press)")

                    let after = film.shots(at: 100 + press + refresh)
                    XCTAssertEqual(after.count, 1)
                    let jump = change(at[0].frame, after[0].frame)
                    XCTAssertLessThan(jump.points, 11)
                    XCTAssertLessThan(jump.opacity, 0.06)
                    // Neither a dead stop nor a kick: the speed is the one it had.
                    let corner = Self.corners[1]
                    let speeds = [(before[0], at[0]), (at[0], after[0])].map { a, b in
                        a.frame.camera.point(corner).x - b.frame.camera.point(corner).x
                    }
                    XCTAssertEqual(speeds[0], speeds[1], accuracy: 1, "\(step) → \(other) at \(press)")

                    XCTAssertEqual(film.shots(at: 200), [.init(frame: other.rest, opacity: 1)])
                }
            }
        }
    }

    func testNextNextNextEndsOnTheOverview() {
        var film = Playback(playing: .welcome, at: 0)
        film.next(to: .volume, at: 0.1, reduced: false)
        film.next(to: .brightness, at: 0.25, reduced: false)
        film.next(to: .overview, at: 0.4, reduced: false)
        for t in times(2) {
            let zoom = film.shots(at: 0.4 + t)[0].frame.camera.zoom
            XCTAssertTrue((0.85...2.15).contains(zoom), "zoom \(zoom)")
        }
        XCTAssertEqual(film.shots(at: 3), [.init(frame: Step.overview.rest, opacity: 1)])
    }

    /// Back arrives at the finished picture: the number stands from the start, no finger slides again.
    func testBackDoesNotPlayTheStepAgain() {
        var film = Playback(settledOn: .brightness, reduced: false)
        film.back(to: .volume, at: 10, reduced: false)
        XCTAssertEqual(film.step, .volume)
        for t in times(1) { XCTAssertEqual(film.shots(at: 10 + t)[0].frame.right.level, 0.86) }
        XCTAssertEqual(film.shots(at: 10.6)[0].frame, Step.volume.rest)
    }

    // MARK: Replay

    func testReplayPlaysThatStepOnlyFromItsStart() {
        for step in Step.allCases {
            for press in [0.3, 5] {
                var film = Playback(playing: step, at: 100)
                let before = film.shots(at: 100 + press)[0]
                film.replay(at: 100 + press, reduced: false)
                XCTAssertEqual(film.step, step)
                // The picture that was there leaves over the first moments, it isn't cut away.
                XCTAssertEqual(film.shots(at: 100 + press), [before])
                let start = film.shots(at: 100 + press + 0.001)
                XCTAssertEqual(start.count, 2)
                XCTAssertLessThan(change(start[1].frame, step.opening).points, 0.1)
                // Then it is the step as Next plays it.
                let alone = Film.Movement(playing: step, from: step.opening)
                for t in [0.25, 0.6, 1.1, 9] {
                    let shots = film.shots(at: 100 + press + t)
                    XCTAssertEqual(shots.count, 1)
                    XCTAssertLessThan(change(shots[0].frame, alone.frame(at: t)).points, 0.001)
                }
            }
        }
    }

    // MARK: Reduce Motion

    func testReducedNeverMovesOnlyFades() {
        var film = Playback(settledOn: .welcome, reduced: true)
        var now = 10.0
        let stills = Step.allCases.flatMap { [$0.still, $0.reducedOpening] }
        func watch(_ action: (inout Playback) -> Void) {
            action(&film)
            for t in times(1) {
                let shots = film.shots(at: now + t)
                XCTAssertEqual(shots.map(\.opacity).reduce(0, +), 1, accuracy: 0.0001)
                for shot in shots { XCTAssertTrue(stills.contains(shot.frame), "something moves") }
            }
            XCTAssertEqual(film.shots(at: now + 0.4), [.init(frame: film.step.still, opacity: 1)])
            now += 1
        }
        watch { $0.replay(at: now, reduced: true) }
        for step in [Step.volume, .brightness, .overview] {
            watch { $0.next(to: step, at: now, reduced: true) }
            watch { $0.replay(at: now, reduced: true) }
        }
        watch { $0.back(to: .brightness, at: now, reduced: true) }
    }

    /// Pressing twice while one still fades into the next: what was half there leaves from half there.
    func testReducedNextMidFadeDoesNotPop() {
        var film = Playback(settledOn: .welcome, reduced: true)
        film.next(to: .volume, at: 0, reduced: true)
        let before = film.shots(at: 0.17)
        film.next(to: .brightness, at: 0.17, reduced: true)
        XCTAssertEqual(film.shots(at: 0.17), before)
        let after = film.shots(at: 0.18)
        XCTAssertEqual(after.count, 3)
        for (a, b) in zip(before, after) { XCTAssertEqual(a.opacity, b.opacity, accuracy: 0.05) }
        XCTAssertEqual(film.shots(at: 1), [.init(frame: Step.brightness.still, opacity: 1)])
    }

    func testReducedShowsTheSlideAsPrints() {
        XCTAssertTrue(Step.volume.still.right.prints && Step.brightness.still.left.prints)
        for play in plays() { for t in times(play.duration) { XCTAssertFalse(play.frame(at: t).right.prints || play.frame(at: t).left.prints) } }
        XCTAssertEqual(Step.overview.still, Step.overview.rest)
    }

    func testSwitchingReduceMotionStaysOnTheStep() {
        for reduced in [true, false] {
            var film = Playback(playing: .volume, at: 0)
            film.settle(at: 0.4, reduced: reduced)
            XCTAssertEqual(film.step, .volume)
            XCTAssertEqual(film.shots(at: 0.4).count, 1)
            XCTAssertEqual(film.shots(at: 1), [.init(frame: reduced ? Step.volume.still : Step.volume.rest, opacity: 1)])
        }
    }

    // MARK: The words

    /// The page tells newcomers what Padlet does before they change anything.
    func testTheWordsMatchTheDefaults() {
        let edge = EdgeSettings(), flags = FeatureFlags()
        XCTAssertTrue(flags.masterEnabled && flags.edgeControls)
        XCTAssertEqual(Film.Zone.right.name, edge.rightFunction.title)
        XCTAssertEqual(Film.Zone.left.name, edge.leftFunction.title)
        XCTAssertEqual(edge.rightFunction, .volume, "the film shows a percentage; another default needs another scene")
        XCTAssertEqual(edge.leftFunction, .brightness, "the film shows a percentage; another default needs another scene")
        XCTAssertTrue(edge.topAppSwitcher, "the top edge says “\(Film.Zone.top.name)”")
        XCTAssertTrue(edge.mediaStrip, "the bottom edge says “\(Film.Zone.bottom.name)”")
        XCTAssertTrue(edge.quickMute, "the corner says “\(Film.Zone.corner.name)”")
        XCTAssertFalse(edge.requireModifier, "a bare finger has to be enough")
    }
}
