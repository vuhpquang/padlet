// UI/WelcomeFilm.swift
// The onboarding's first page as pure values: one trackpad, one camera, and what they show at any second.
//
//   whole → zoom in → right edge (volume) → across → left edge (brightness) → zoom out → overview
//
// Nothing here draws or reads a clock: `WelcomeStage` draws a picture, `MotionFilm` runs the time.
// `reduced` tells the same story for Reduce Motion as four stills that fade.

import CoreGraphics
import Foundation

struct WelcomeFilm: MotionScript {

    static let full = WelcomeFilm(isReduced: false)
    static let reduced = WelcomeFilm(isReduced: true)

    let isReduced: Bool

    // MARK: The trackpad, in points at zoom 1 from its top-left corner

    enum Pad {
        static let size = CGSize(width: 336, height: 220)
        static let radius: CGFloat = 22
        /// From the trackpad's edge to the middle of a bar.
        static let inset: CGFloat = 14
        static let thickness: CGFloat = 8
        static let barTop: CGFloat = 40
        static let barBottom: CGFloat = 180
        static let stripLength: CGFloat = 160
        static let fingertip: CGFloat = 28
        static let corner = CGPoint(x: size.width - 19, y: 19)
        /// Printed in the middle, so both close-ups have the icon and the headline on the side away from the edge.
        static let icon = CGRect(x: size.width / 2 - 20, y: 66, width: 40, height: 40)
        /// The middle of the title's first line.
        static let titleTop: CGFloat = 126
        static let headlineMiddle: CGFloat = 142
        static let headlineLeading: CGFloat = 152

        static func y(at level: Double) -> CGFloat { barBottom - (barBottom - barTop) * level }
    }

    static let pageWidth: CGFloat = 560

    struct Camera: Equatable {
        var zoom: CGFloat
        /// Where the trackpad's top-left corner is on the page.
        var origin: CGPoint

        static let whole = Camera(zoom: 1, origin: CGPoint(x: 112, y: 104))
        /// The trackpad runs off the page; the edge stands 160 pt from its side, room for the number.
        static let right = Camera(zoom: 2, origin: CGPoint(x: pageWidth - 160 - 2 * Pad.size.width, y: -44))
        static let left = Camera(zoom: 2, origin: CGPoint(x: 160, y: -44))

        func point(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + p.x * zoom, y: origin.y + p.y * zoom) }

        /// Zoom and place change together, so every point of the trackpad travels in a straight line.
        static func between(_ a: Camera, _ b: Camera, _ p: Double) -> Camera {
            Camera(zoom: a.zoom + (b.zoom - a.zoom) * p,
                   origin: CGPoint(x: a.origin.x + (b.origin.x - a.origin.x) * p,
                                   y: a.origin.y + (b.origin.y - a.origin.y) * p))
        }
    }

    // MARK: What is on screen

    /// One side edge being slid. Everything but `level` is an opacity.
    struct Slide: Equatable {
        var level: Double
        var bar = 0.0
        var finger = 0.0
        var headline = 0.0
        var readout = 0.0
        /// The slide drawn as fading fingerprints, for a picture that stands still.
        var prints = false
    }

    struct Frame: Equatable {
        var camera: Camera
        var greeting = 0.0
        var right = Slide(level: volume.lowerBound)
        var left = Slide(level: brightness.lowerBound)
        /// Top and bottom strips and the mute corner.
        var strips = 0.0
        var title = 0.0
        var names: [Zone: Double] = Dictionary(uniqueKeysWithValues: Zone.allCases.map { ($0, 0) })
    }

    /// A frame and how much of it shows; two overlap while one still fades into the next.
    struct Shot: Equatable {
        var frame: Frame
        var opacity: Double
    }

    /// Where Padlet listens, with what it does there until someone changes it (`WelcomeFilmTests` checks).
    enum Zone: CaseIterable {
        case right, left, top, bottom, corner

        var name: String {
            switch self {
            case .right: return EdgeSettings().rightFunction.title
            case .left: return EdgeSettings().leftFunction.title
            case .top: return "Switch apps"
            case .bottom: return "Skip songs"
            case .corner: return "Mute"
            }
        }
    }

    static let greeting = ["Welcome to Padlet"]
    static let title = ["Every edge", "does something"]
    static let rightHeadline = ["Slide the edge.", "Volume follows."]
    static let leftHeadline = ["Slide the left edge.", "Brightness follows."]

    static let volume = 0.22...0.86
    static let brightness = 0.30...0.80

    // MARK: Time

    enum Phase: CaseIterable { case whole, zoomIn, right, across, left, zoomOut, overview }

    private var timing: [(phase: Phase, seconds: TimeInterval)] {
        isReduced
            ? [(.whole, 1.4), (.right, 3.2), (.left, 3.2), (.overview, Self.fade)]
            : [(.whole, 1.4), (.zoomIn, 1.1), (.right, 2.9), (.across, 1.4), (.left, 2.6), (.zoomOut, 1.2), (.overview, 0.4)]
    }

    /// One still into the next.
    private static let fade: TimeInterval = 0.35

    var duration: TimeInterval { timing.reduce(0) { $0 + $1.seconds } }

    func end(of phase: Phase) -> TimeInterval {
        var end = 0.0
        for part in timing {
            end += part.seconds
            if part.phase == phase { break }
        }
        return end
    }

    func phase(at time: TimeInterval) -> Phase {
        timing.first { time < end(of: $0.phase) }?.phase ?? .overview
    }

    func picture(at time: TimeInterval) -> [Shot] {
        isReduced ? stills(at: time) : [Shot(frame: frame(at: time), opacity: 1)]
    }

    /// Reduce Motion was switched while playing: the same stop in this film, moves counting as where they lead.
    func time(matching time: TimeInterval, in other: WelcomeFilm) -> TimeInterval {
        if other == self { return time }
        switch other.phase(at: time) {
        case .whole: return 0
        case .zoomIn, .right: return isReduced ? end(of: .whole) + Self.fade : end(of: .zoomIn)
        case .across, .left: return isReduced ? end(of: .right) + Self.fade : end(of: .across)
        case .zoomOut, .overview: return duration
        }
    }

    // MARK: The film

    private func frame(at time: TimeInterval) -> Frame {
        let zoomIn = end(of: .whole), right = end(of: .zoomIn), across = end(of: .right)
        let left = end(of: .across), zoomOut = end(of: .left)

        /// 0 before `start`, 1 after `end`, easing in and out between.
        func ramp(_ start: TimeInterval, _ end: TimeInterval) -> Double {
            let x = min(max((time - start) / (end - start), 0), 1)
            return x * x * (3 - 2 * x)
        }
        /// The camera's own curve: it sets off and arrives more gently than a fade.
        func glide(_ start: TimeInterval, _ end: TimeInterval) -> Double {
            let x = min(max((time - start) / (end - start), 0), 1)
            return x * x * x * (x * (6 * x - 15) + 10)
        }
        func slide(_ levels: ClosedRange<Double>, bar: Double, from start: TimeInterval, moving: TimeInterval,
                   until end: TimeInterval) -> Slide {
            Slide(level: levels.lowerBound + (levels.upperBound - levels.lowerBound) * ramp(start + 0.3, start + 0.3 + moving),
                  bar: bar,
                  finger: ramp(start, start + 0.25) * (1 - ramp(end - 0.1, end + 0.2)),
                  headline: ramp(start - 0.3, start + 0.15) * (1 - ramp(end, end + 0.3)),
                  readout: ramp(start, start + 0.3) * (1 - ramp(end, end + 0.3)))
        }

        let camera: Camera
        switch phase(at: time) {
        case .whole, .overview: camera = .whole
        case .zoomIn: camera = .between(.whole, .right, glide(zoomIn, right))
        case .right: camera = .right
        case .across: camera = .between(.right, .left, glide(across, left))
        case .left: camera = .left
        case .zoomOut: camera = .between(.left, .whole, glide(zoomOut, end(of: .zoomOut)))
        }

        var frame = Frame(camera: camera)
        frame.greeting = 1 - ramp(zoomIn, zoomIn + 0.35)
        frame.right = slide(Self.volume, bar: ramp(zoomIn + 0.2, zoomIn + 0.7), from: right, moving: 1.5, until: across)
        // The left bar is there before the camera is.
        frame.left = slide(Self.brightness, bar: ramp(across, across + 0.3), from: left, moving: 1.3, until: zoomOut)
        frame.strips = ramp(zoomOut + 0.4, zoomOut + 0.9)
        frame.title = ramp(zoomOut + 0.75, zoomOut + 1.15)
        for (i, zone) in Zone.allCases.enumerated() {
            let start = zoomOut + 0.9 + 0.08 * Double(i)
            frame.names[zone] = ramp(start, start + 0.3)
        }
        return frame
    }

    // MARK: The stills

    static let stills: [Frame] = {
        var right = Frame(camera: .right), left = Frame(camera: .left)
        right.right = Slide(level: volume.upperBound, bar: 1, finger: 1, headline: 1, readout: 1, prints: true)
        left.left = Slide(level: brightness.upperBound, bar: 1, finger: 1, headline: 1, readout: 1, prints: true)
        return [full.frame(at: 0), right, left, full.frame(at: full.duration)]
    }()

    private func stills(at time: TimeInterval) -> [Shot] {
        let phases = timing.map(\.phase)
        let i = phases.firstIndex(of: phase(at: time)) ?? phases.count - 1
        let shown = i == 0 ? 1 : min(max((time - end(of: phases[i - 1])) / Self.fade, 0), 1)
        guard shown < 0.999 else { return [Shot(frame: Self.stills[i], opacity: 1)] }
        return [Shot(frame: Self.stills[i - 1], opacity: 1 - shown), Shot(frame: Self.stills[i], opacity: shown)]
    }
}
