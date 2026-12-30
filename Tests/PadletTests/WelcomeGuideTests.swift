// Tests/PadletTests/WelcomeGuideTests.swift
// The guide's pages: their order, what Next, Back and Replay do, and that it waits for the person.

import XCTest
@testable import Padlet

final class WelcomeGuideTests: XCTestCase {

    func testNextWalksThroughEveryPageAndStopsAtTheLast() {
        var guide = WelcomeGuide(), seen = [guide.page], now = 0.0
        while !guide.isLast {
            guide.next(at: now, reduced: false)
            seen.append(guide.page)
            now += 0.1
        }
        XCTAssertEqual(seen, [.welcome, .volume, .brightness, .overview, .permission, .ready])
        XCTAssertEqual(seen, WelcomeGuide.Page.allCases)
        guide.next(at: now, reduced: false)
        XCTAssertEqual(guide.page, .ready)
    }

    /// The trackpad always shows the page's own step.
    func testTheFilmFollowsThePages() {
        for reduced in [false, true] {
            var guide = WelcomeGuide()
            for step in WelcomeFilm.Step.allCases {
                XCTAssertEqual(guide.page.scene, step)
                XCTAssertEqual(guide.film.step, step)
                guide.next(at: Double(step.rawValue), reduced: reduced)
            }
            XCTAssertNil(guide.page.scene)
        }
    }

    func testNothingMovesOnByItself() {
        var guide = WelcomeGuide()
        guide.begin(at: 0, reduced: false)
        XCTAssertEqual(guide.film.shots(at: 3600), [.init(frame: WelcomeFilm.Step.welcome.rest, opacity: 1)])
        XCTAssertEqual(guide.page, .welcome)
    }

    func testWaitsForTheWindowThenPlaysTheWelcomeOnce() {
        var guide = WelcomeGuide()
        XCTAssertEqual(guide.film.shots(at: 99), [.init(frame: WelcomeFilm.Step.welcome.opening, opacity: 1)])
        guide.begin(at: 100, reduced: false)
        XCTAssertEqual(guide.film.shots(at: 100), [.init(frame: WelcomeFilm.Step.welcome.opening, opacity: 1)])
        let playing = guide
        guide.begin(at: 100.4, reduced: false)   // the window was covered and shown again
        XCTAssertEqual(guide, playing)
    }

    /// Pressed before the window had time to show the first step: that step is not played later.
    func testNextBeforeItBeganSkipsTheWelcome() {
        var guide = WelcomeGuide()
        guide.next(at: 1, reduced: false)
        let playing = guide
        guide.begin(at: 1.2, reduced: false)
        XCTAssertEqual(guide, playing)
    }

    func testBackGoesToTheStepBeforeFinished() {
        for page in WelcomeGuide.Page.allCases.dropFirst() {
            var guide = WelcomeGuide(settledOn: page, reduced: false)
            guide.back(at: 10, reduced: false)
            XCTAssertEqual(guide.page.rawValue, page.rawValue - 1)
            if let step = guide.page.scene {
                XCTAssertEqual(guide.film.shots(at: 11), [.init(frame: step.rest, opacity: 1)])
            }
        }
        var first = WelcomeGuide()
        first.back(at: 10, reduced: false)
        XCTAssertEqual(first.page, .welcome)
    }

    /// From the permission page the trackpad is already standing there, all four edges named.
    func testBackFromThePermissionPageShowsTheOverviewAtOnce() {
        var guide = WelcomeGuide()
        for t in 0..<4 { guide.next(at: Double(t) * 0.1, reduced: false) }
        XCTAssertEqual(guide.page, .permission)
        guide.back(at: 0.5, reduced: false)
        XCTAssertEqual(guide.film.shots(at: 0.5), [.init(frame: WelcomeFilm.Step.overview.rest, opacity: 1)])
    }

    func testReplayIsOnEveryStepWithATrackpadAndStaysOnIt() {
        for page in WelcomeGuide.Page.allCases {
            var guide = WelcomeGuide(settledOn: page, reduced: false)
            XCTAssertEqual(guide.canReplay, page.scene != nil)
            let before = guide
            guide.replay(at: 10, reduced: false)
            XCTAssertEqual(guide.page, page)
            XCTAssertEqual(guide == before, page.scene == nil)
        }
        XCTAssertEqual(WelcomeGuide.Page.allCases.filter { $0.scene != nil }.count, 4)
    }

    func testSwitchingReduceMotionKeepsThePage() {
        for page in WelcomeGuide.Page.allCases {
            var guide = WelcomeGuide(settledOn: page, reduced: false)
            guide.settle(at: 10, reduced: true)
            XCTAssertEqual(guide.page, page)
        }
    }
}
