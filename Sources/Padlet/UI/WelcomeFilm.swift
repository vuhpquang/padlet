// UI/WelcomeFilm.swift
// The trackpad of the welcome guide as pure values: one trackpad, one camera, four steps.
//
//   welcome (whole) → volume (right edge) → brightness (left edge) → overview (whole, every place named)
//
// A step is a `Movement`: what is on screen at each moment after a press of Next. It starts from the picture
// that is there, settles in under two seconds and waits. `Playback` is what is showing right now and what a
// press does to it. Nothing here draws or reads a clock: `WelcomeStage` has the layers, `Motion.play` hands a
// movement to the window server. With Reduce Motion the steps are stills that cross-fade.

import CoreGraphics
import Foundation

enum WelcomeFilm {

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
        /// A step back, around the trackpad's middle: where the welcome comes from.
        static let away = Camera(zoom: 0.88, origin: CGPoint(x: 112 + 0.06 * Pad.size.width, y: 104 + 0.06 * Pad.size.height))
        /// The trackpad runs off the page; the edge stands 160 pt from its side, room for the number.
        static let right = Camera(zoom: 2, origin: CGPoint(x: pageWidth - 160 - 2 * Pad.size.width, y: -44))
        static let left = Camera(zoom: 2, origin: CGPoint(x: 160, y: -44))

        func point(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + p.x * zoom, y: origin.y + p.y * zoom) }

        /// Zoom and place change together, so every point of the trackpad travels in a straight line.
        func adding(_ other: Camera, times k: Double) -> Camera {
            Camera(zoom: zoom + other.zoom * k, origin: CGPoint(x: origin.x + other.origin.x * k, y: origin.y + other.origin.y * k))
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
        private var names = [Double](repeating: 0, count: Zone.allCases.count)

        init(camera: Camera) { self.camera = camera }

        subscript(name zone: Zone) -> Double {
            get { names[zone.rawValue] }
            set { names[zone.rawValue] = newValue }
        }

        /// Everything that fades.
        static let opacities: [WritableKeyPath<Frame, Double>] = [
            \.greeting, \.strips, \.title,
            \.right.bar, \.right.finger, \.right.headline, \.right.readout,
            \.left.bar, \.left.finger, \.left.headline, \.left.readout,
        ] + Zone.allCases.map { \.[name: $0] }
    }

    /// Where Padlet listens, with what it does there until someone changes it (`WelcomeFilmTests` checks).
    enum Zone: Int, CaseIterable {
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

    // MARK: The steps

    enum Step: Int, CaseIterable {
        case welcome, volume, brightness, overview

        var previous: Step? { Step(rawValue: rawValue - 1) }

        /// The step when it has played: it stays like this until the next press.
        var rest: Frame {
            switch self {
            case .welcome:
                var frame = Frame(camera: .whole)
                frame.greeting = 1
                return frame
            case .volume:
                var frame = Frame(camera: .right)
                frame.right = Slide(level: WelcomeFilm.volume.upperBound, bar: 1, finger: 1, headline: 1, readout: 1)
                return frame
            case .brightness:
                var frame = Frame(camera: .left)
                frame.right = Slide(level: WelcomeFilm.volume.upperBound, bar: 1)
                frame.left = Slide(level: WelcomeFilm.brightness.upperBound, bar: 1, finger: 1, headline: 1, readout: 1)
                return frame
            case .overview:
                var frame = Frame(camera: .whole)
                frame.right = Slide(level: WelcomeFilm.volume.upperBound, bar: 1)
                frame.left = Slide(level: WelcomeFilm.brightness.upperBound, bar: 1)
                frame.strips = 1
                frame.title = 1
                for zone in Zone.allCases { frame[name: zone] = 1 }
                return frame
            }
        }

        /// What it starts from: the step before it at rest, or a bare trackpad a step back.
        var opening: Frame { previous?.rest ?? Frame(camera: .away) }

        /// `rest` with Reduce Motion: the slide that isn't seen moving is drawn as prints.
        var still: Frame {
            var frame = rest
            frame.right.prints = frame.right.finger > 0
            frame.left.prints = frame.left.finger > 0
            return frame
        }

        var reducedOpening: Frame { previous?.still ?? Frame(camera: .whole) }

        fileprivate var sliding: WritableKeyPath<Frame, Slide>? {
            switch self {
            case .volume: return \.right
            case .brightness: return \.left
            case .welcome, .overview: return nil
            }
        }
    }

    // MARK: Time

    typealias Span = ClosedRange<TimeInterval>

    /// Seconds from the press. The camera sets off at once, what is over leaves at once, and the words come while
    /// the camera still travels, so the point is made within the first second.
    private enum Timing {
        static let camera: Span = 0...0.8
        static let leaving: Span = 0...0.2
        static let levels: Span = 0...0.3
        /// The finger's slide, level and number with it.
        static let slide: Span = 0.6...1.7

        static func arriving(_ path: WritableKeyPath<Frame, Double>) -> Span {
            switch path {
            case \.right.bar, \.left.bar: return 0.05...0.35
            case \.right.headline, \.left.headline: return 0.25...0.55
            case \.greeting: return 0.2...0.6
            case \.strips: return 0.3...0.6
            case \.title: return 0.35...0.65
            case \.right.finger, \.left.finger, \.right.readout, \.left.readout: return 0.3...0.55
            default:   // the names, one after the other
                let start = 0.45 + 0.06 * Double(Zone.allCases.first { \Frame.[name: $0] == path }?.rawValue ?? 0)
                return start...(start + 0.25)
            }
        }

        // Back: the way there again, with nothing played.
        static let back: Span = 0...0.5
        static let arrivingBack: Span = 0.15...0.45

        // From one picture to another.
        static let replay = 0.15
        static let reduced = 0.35
    }

    private static func progress(_ time: TimeInterval, _ span: Span) -> Double {
        min(max((time - span.lowerBound) / (span.upperBound - span.lowerBound), 0), 1)
    }

    /// 0 before the span, 1 after it, easing in and out between.
    private static func ramp(_ time: TimeInterval, _ span: Span) -> Double {
        let x = progress(time, span)
        return x * x * (3 - 2 * x)
    }

    // MARK: A step playing

    struct Movement: Equatable {
        private enum Kind { case play, back, still }

        let step: Step
        private let kind: Kind
        private let from: Frame
        private let goal: Frame
        /// How fast the camera is already moving, per second: a press never stops it dead.
        private let speed: Camera

        /// Next (or Replay): from the picture on screen to the step's own, the finger's slide included.
        init(playing step: Step, from: Frame, speed: Camera = .still) {
            (self.step, kind, self.from, goal, self.speed) = (step, .play, from, step.rest, speed)
        }

        /// Back: to the step as it was left, number and all.
        init(backTo step: Step, from: Frame, speed: Camera = .still) {
            (self.step, kind, self.from, goal, self.speed) = (step, .back, from, step.rest, speed)
        }

        init(still frame: Frame, of step: Step) {
            (self.step, kind, from, goal, speed) = (step, .still, frame, frame, .still)
        }

        var duration: TimeInterval {
            switch kind {
            case .still: return 0
            case .back: return Timing.back.upperBound
            case .play:
                let arrivals = Frame.opacities.filter { goal[keyPath: $0] > 0 }.map { Timing.arriving($0).upperBound }
                return max(Timing.camera.upperBound, step.sliding == nil ? 0 : Timing.slide.upperBound, arrivals.max() ?? 0)
            }
        }

        func frame(at time: TimeInterval) -> Frame {
            if kind == .still || time >= duration { return goal }
            if time <= 0 { return from }
            var frame = from
            frame.camera = camera(at: time)
            for path in Frame.opacities {
                let a = from[keyPath: path], b = goal[keyPath: path]
                guard a != b else { continue }
                let span = b < a ? Timing.leaving : kind == .back ? Timing.arrivingBack : Timing.arriving(path)
                frame[keyPath: path] = a + (b - a) * ramp(time, span)
            }
            for side in [\Frame.right, \Frame.left] { frame[keyPath: side].level = level(of: side, at: time) }
            return frame
        }

        func speed(at time: TimeInterval) -> Camera {
            guard kind != .still, time < duration else { return .still }
            let a = max(time - 0.001, 0), b = time + 0.001
            return WelcomeFilm.Camera.still.adding(camera(at: b), times: 1 / (b - a)).adding(camera(at: a), times: -1 / (b - a))
        }

        /// Off at once and landing softly: a twentieth of the way after a tenth of the time, fastest after a third,
        /// never past its stop. The speed it had fades out along the way.
        private func camera(at time: TimeInterval) -> Camera {
            let span = kind == .back ? Timing.back : Timing.camera
            let x = progress(time, span), left = (1 - x) * (1 - x) * (1 - x)
            let way = goal.camera.adding(from.camera, times: -1)
            return from.camera.adding(way, times: 1 - left * (1 + 3 * x))
                .adding(speed, times: span.upperBound * x * left)
        }

        private func level(of side: WritableKeyPath<Frame, Slide>, at time: TimeInterval) -> Double {
            let a = from[keyPath: side], b = goal[keyPath: side]
            /// A bar that isn't there yet can start where it likes.
            func glide(to level: Double) -> Double { a.bar == 0 ? level : a.level + (level - a.level) * ramp(time, Timing.levels) }

            if b.bar == 0 { return a.level }   // on its way out as it is
            guard kind == .play, side == step.sliding else { return glide(to: b.level) }
            let range = side == \Frame.right ? WelcomeFilm.volume : WelcomeFilm.brightness
            return time < Timing.slide.lowerBound
                ? glide(to: range.lowerBound)
                : range.lowerBound + (range.upperBound - range.lowerBound) * ramp(time, Timing.slide)
        }
    }

    // MARK: What is showing, and what a press does

    /// A frame and how much of it shows; two overlap while one still fades into the next.
    struct Shot: Equatable {
        var frame: Frame
        var opacity: Double
    }

    struct Fade: Equatable {
        var from: Double
        var to: Double
        var start: TimeInterval
        var duration: TimeInterval

        static let none = Fade(from: 1, to: 1, start: 0, duration: 0)

        func value(at time: TimeInterval) -> Double {
            duration > 0 ? from + (to - from) * progress(time, start...(start + duration)) : to
        }
    }

    /// One trackpad with its movement. Usually there is one; while pictures cross-fade there are more.
    struct Plate: Equatable {
        let id: Int
        var movement: Movement
        var start: TimeInterval
        var fade: Fade
    }

    struct Playback: Equatable {
        /// Bottom to top; the last one is the step's.
        private(set) var plates: [Plate]

        var step: Step { plates[plates.count - 1].movement.step }

        init(showing frame: Frame, of step: Step) {
            plates = [Plate(id: 0, movement: Movement(still: frame, of: step), start: 0, fade: .none)]
        }

        init(settledOn step: Step, reduced: Bool) {
            self.init(showing: reduced ? step.still : step.rest, of: step)
        }

        init(playing step: Step, at now: TimeInterval) {
            self.init(showing: step.opening, of: step)
            plates[0].movement = Movement(playing: step, from: step.opening)
            plates[0].start = now
        }

        func shots(at time: TimeInterval) -> [Shot] {
            plates.map { Shot(frame: $0.movement.frame(at: time - $0.start), opacity: $0.fade.value(at: time)) }
                .filter { $0.opacity > 0 }
        }

        mutating func next(to step: Step, at now: TimeInterval, reduced: Bool) {
            if reduced { return dissolve(to: Movement(still: step.still, of: step), over: Timing.reduced, at: now) }
            carryOn(at: now) { Movement(playing: step, from: $0, speed: $1) }
        }

        mutating func back(to step: Step, at now: TimeInterval, reduced: Bool) {
            if reduced { return dissolve(to: Movement(still: step.still, of: step), over: Timing.reduced, at: now) }
            carryOn(at: now) { Movement(backTo: step, from: $0, speed: $1) }
        }

        mutating func replay(at now: TimeInterval, reduced: Bool) {
            guard reduced else {
                return dissolve(to: Movement(playing: step, from: step.opening), over: Timing.replay, at: now)
            }
            let step = step
            plates = [Plate(id: nextID, movement: Movement(still: step.reducedOpening, of: step), start: now, fade: .none)]
            dissolve(to: Movement(still: step.still, of: step), over: Timing.reduced, at: now)
        }

        /// Reduce Motion was switched: the same step, finished, in its other form.
        mutating func settle(at now: TimeInterval, reduced: Bool) {
            dissolve(to: Movement(still: reduced ? step.still : step.rest, of: step), over: Timing.reduced, at: now)
        }

        private var nextID: Int { (plates.last?.id ?? 0) + 1 }

        /// The same trackpad goes on from the picture and the speed it has.
        private mutating func carryOn(at now: TimeInterval, _ next: (Frame, Camera) -> Movement) {
            let i = plates.count - 1, time = now - plates[i].start
            plates[i].movement = next(plates[i].movement.frame(at: time), plates[i].movement.speed(at: time))
            plates[i].start = now
        }

        /// Another trackpad comes in while those that are there leave, each from as much of it as shows.
        private mutating func dissolve(to movement: Movement, over duration: TimeInterval, at now: TimeInterval) {
            let id = nextID
            plates = plates.compactMap { plate in
                let shown = plate.fade.value(at: now)
                guard shown > 0 else { return nil }
                var plate = plate
                plate.fade = Fade(from: shown, to: 0, start: now, duration: duration)
                return plate
            }
            plates.append(Plate(id: id, movement: movement, start: now, fade: Fade(from: 0, to: 1, start: now, duration: duration)))
        }
    }
}

extension WelcomeFilm.Camera {
    /// As a speed: not moving.
    static let still = Self(zoom: 0, origin: .zero)
}

// MARK: - The guide

/// The welcome guide's pages. It waits for the person on every one of them.
struct WelcomeGuide: Equatable {

    enum Page: Int, CaseIterable {
        case welcome, volume, brightness, overview, permission, ready

        /// The trackpad's step, on the pages that show it.
        var scene: WelcomeFilm.Step? { WelcomeFilm.Step(rawValue: rawValue) }
    }

    private(set) var page = Page.welcome
    private(set) var film = WelcomeFilm.Playback(showing: WelcomeFilm.Step.welcome.opening, of: .welcome)
    private var hasBegun = false

    init() {}

    init(settledOn page: Page, reduced: Bool) {
        self.page = page
        film = .init(settledOn: page.scene ?? .overview, reduced: reduced)
        hasBegun = true
    }

    /// Standing at one moment of a step, for a snapshot.
    init(holding frame: WelcomeFilm.Frame, on page: Page) {
        self.page = page
        film = .init(showing: frame, of: page.scene ?? .overview)
        hasBegun = true
    }

    var isLast: Bool { page == Page.allCases.last }
    var canReplay: Bool { page.scene != nil }

    /// The window is on screen: the welcome plays, once.
    mutating func begin(at now: TimeInterval, reduced: Bool) {
        guard !hasBegun else { return }
        hasBegun = true
        if reduced { film.replay(at: now, reduced: true) } else { film.next(to: .welcome, at: now, reduced: false) }
    }

    mutating func next(at now: TimeInterval, reduced: Bool) {
        guard let next = Page(rawValue: page.rawValue + 1) else { return }
        hasBegun = true
        page = next
        if let step = next.scene { film.next(to: step, at: now, reduced: reduced) }
    }

    mutating func back(at now: TimeInterval, reduced: Bool) {
        guard let before = Page(rawValue: page.rawValue - 1) else { return }
        if let step = before.scene {
            if page.scene == nil { film = .init(settledOn: step, reduced: reduced) }   // the page slides in with it
            else { film.back(to: step, at: now, reduced: reduced) }
        }
        page = before
    }

    mutating func replay(at now: TimeInterval, reduced: Bool) {
        if canReplay { film.replay(at: now, reduced: reduced) }
    }

    /// Reduce Motion was switched while the guide is open.
    mutating func settle(at now: TimeInterval, reduced: Bool) {
        if canReplay { film.settle(at: now, reduced: reduced) }
    }
}
