// Tests/PadletTests/WelcomeStageTests.swift
// The welcome guide's layers: one trackpad that goes on from step to step, a second one only while pictures
// cross-fade, words on whole pixels at rest.

import AppKit
import XCTest
@testable import Padlet

@MainActor
final class WelcomeStageTests: XCTestCase {

    private func trackpads(_ stage: WelcomeStageView) -> [CALayer] { stage.layer?.sublayers ?? [] }

    private func all(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(all) }

    private func playing(_ layer: CALayer) -> Int { all(layer).filter { !($0.animationKeys() ?? []).isEmpty }.count }

    func testNextGoesOnOnTheSameTrackpad() {
        let stage = WelcomeStageView(), now = CACurrentMediaTime()
        var film = WelcomeFilm.Playback(settledOn: .welcome, reduced: false)
        stage.show(film)
        let trackpad = trackpads(stage)
        XCTAssertEqual(trackpad.count, 1)
        XCTAssertEqual(playing(trackpad[0]), 0, "at rest nothing runs")

        film.next(to: .volume, at: now, reduced: false)
        stage.show(film)
        XCTAssertEqual(trackpads(stage), trackpad)
        XCTAssertGreaterThan(playing(trackpad[0]), 5)
    }

    func testReplayFadesTheOldTrackpadOutAndDropsItNextTime() {
        let stage = WelcomeStageView(), now = CACurrentMediaTime()
        var film = WelcomeFilm.Playback(settledOn: .volume, reduced: false)
        stage.show(film)
        let old = trackpads(stage)[0]
        film.replay(at: now, reduced: false)
        stage.show(film)
        XCTAssertEqual(trackpads(stage).count, 2)
        XCTAssertEqual(trackpads(stage).map(\.opacity), [0, 1])
        film.replay(at: now + 5, reduced: false)
        stage.show(film)
        XCTAssertEqual(trackpads(stage).count, 2)
        XCTAssertFalse(trackpads(stage).contains(old))
    }

    func testReducedOnlyFadesWholeTrackpads() {
        let stage = WelcomeStageView(), now = CACurrentMediaTime()
        var film = WelcomeFilm.Playback(settledOn: .welcome, reduced: true)
        stage.show(film)
        film.next(to: .volume, at: now, reduced: true)
        stage.show(film)
        for trackpad in trackpads(stage) {
            XCTAssertEqual(trackpad.animationKeys(), ["opacity"])
            XCTAssertEqual(playing(trackpad), 1, "something on it moves")
        }
    }

    /// A word off the pixel grid is blurred for as long as the step rests; at 1x everyone sees it.
    func testWordsStandOnWholePixels() throws {
        for scale in [1.0, 2.0] {
            for step in WelcomeFilm.Step.allCases {
                let plate = WelcomePlate(WelcomeArtwork(appearance: try XCTUnwrap(NSAppearance(named: .aqua)), scale: scale))
                Motion.play(plate.tracks, from: 0, for: 0) { _ in step.rest }
                func shown(_ layer: CALayer) -> [CALayer] { layer.opacity == 0 ? [] : [layer] + (layer.sublayers ?? []).flatMap(shown) }
                let words = shown(plate.layer).filter { $0.contents != nil && $0.minificationFilter != .trilinear }
                XCTAssertGreaterThan(words.count, 0, "\(step)")
                for word in words {
                    let frame = word.convert(word.bounds, to: plate.layer)
                    for value in [frame.minX, frame.minY] {
                        XCTAssertEqual(value * scale, (value * scale).rounded(), accuracy: 0.001, "\(step) \(frame)")
                    }
                    XCTAssertEqual(frame.width, word.bounds.width, accuracy: 0.001, "\(step): not at the size it was made")
                }
            }
        }
    }
}
