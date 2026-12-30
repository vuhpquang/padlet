// UI/WelcomeStage.swift
// Shows a `WelcomeFilm.Playback`: the trackpad with everything printed on and around it, as Core Animation
// layers, seen through the film's camera. `Motion.play` hands each movement to the window server.
// Bars, corners and fingertips are shapes and stay sharp at any zoom. Words are pictures made at the size
// they have when their step rests and set on whole pixels there, so what stands still is always sharp.

import AppKit
import SwiftUI

struct WelcomeStage: NSViewRepresentable {
    let film: WelcomeFilm.Playback
    /// The window has come on screen.
    var onVisible: () -> Void = {}

    func makeNSView(context: Context) -> WelcomeStageView { WelcomeStageView() }

    func updateNSView(_ view: WelcomeStageView, context: Context) {
        view.onVisible = onVisible
        view.show(film)
    }

    static func description(of step: WelcomeFilm.Step) -> String {
        let name = { (zone: WelcomeFilm.Zone) in zone.name.lowercased() }
        switch step {
        case .welcome: return "\(WelcomeFilm.greeting.joined(separator: " ")). A trackpad."
        case .volume: return "Right edge of the trackpad. \(WelcomeFilm.rightHeadline.joined(separator: " "))"
        case .brightness: return "Left edge of the trackpad. \(WelcomeFilm.leftHeadline.joined(separator: " "))"
        case .overview:
            return "\(WelcomeFilm.title.joined(separator: " ")). Right edge: \(name(.right)). Left edge: \(name(.left)). "
                + "Top edge: \(name(.top)). Bottom edge: \(name(.bottom)). Double-tap the top-right corner: \(name(.corner))."
        }
    }
}

// MARK: - The view

final class WelcomeStageView: NSView {

    var onVisible: () -> Void = {}

    private(set) var film: WelcomeFilm.Playback?
    private var plates: [Int: WelcomePlate] = [:]
    private var artwork: WelcomeArtwork?
    private var visibility: NSObjectProtocol?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    deinit { visibility.map(NotificationCenter.default.removeObserver) }

    override var isFlipped: Bool { true }

    func show(_ film: WelcomeFilm.Playback) {
        guard film != self.film else { return }
        let before = Dictionary(uniqueKeysWithValues: (self.film?.plates ?? []).map { ($0.id, $0) })
        self.film = film
        let artwork = artwork ?? makeArtwork()

        for (id, gone) in plates where !film.plates.contains(where: { $0.id == id }) {
            gone.layer.removeFromSuperlayer()
            plates[id] = nil
        }
        for plate in film.plates {
            let shown = plates[plate.id] ?? {
                let new = WelcomePlate(artwork)
                layer?.addSublayer(new.layer)
                plates[plate.id] = new
                return new
            }()
            let old = before[plate.id]
            if old?.movement != plate.movement || old?.start != plate.start {
                Motion.play(shown.tracks, from: plate.start, for: plate.movement.duration, picture: plate.movement.frame)
            }
            if old?.fade != plate.fade {
                let fade = plate.fade
                Motion.play([MotionTrack(layer: shown.layer, key: "opacity") { (opacity: Double) in opacity }],
                            from: fade.start, for: fade.duration) { fade.value(at: fade.start + $0) }
            }
        }
    }

    // MARK: Light, dark, and the display's scale

    private func makeArtwork() -> WelcomeArtwork {
        let new = WelcomeArtwork(appearance: effectiveAppearance, scale: window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        artwork = new
        DispatchQueue.main.async { new.makeNumbers() }   // while the first step plays; it doesn't need the app
        return new
    }

    /// The same moment again with other colours or pixels; what was playing plays on.
    private func redraw() {
        guard let film, let artwork else { return }
        let scale = window?.backingScaleFactor ?? artwork.scale
        guard artwork.scale != scale || artwork.appearance.name != effectiveAppearance.name else { return }
        self.artwork = nil
        self.film = nil
        plates.values.forEach { $0.layer.removeFromSuperlayer() }
        plates = [:]
        show(film)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        redraw()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        redraw()
    }

    // MARK: On screen

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visibility.map(NotificationCenter.default.removeObserver)
        visibility = window.map { window in
            NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                self?.tellWhenVisible()
            }
        }
        redraw()
        tellWhenVisible()
    }

    private func tellWhenVisible() {
        if window?.occlusionState.contains(.visible) == true { onVisible() }
    }
}

// MARK: - The trackpad

/// The layers of one trackpad and everything on it.
final class WelcomePlate {

    typealias Track = MotionTrack<WelcomeFilm.Frame>
    private typealias Film = WelcomeFilm
    private typealias Pad = WelcomeFilm.Pad

    /// The page, as large as the window's; its opacity belongs to the cross-fade between plates.
    let layer = CALayer()
    /// Everything in here is placed in the trackpad's own points and seen through the camera.
    private let pad = CALayer()
    private(set) var tracks: [Track] = []

    private let art: WelcomeArtwork

    init(_ artwork: WelcomeArtwork) {
        art = artwork
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pad.anchorPoint = .zero
        layer.addSublayer(pad)
        tracks.append(Track(layer: pad, key: "transform") { frame in
            CATransform3DScale(CATransform3DMakeTranslation(frame.camera.origin.x, frame.camera.origin.y, 0), frame.camera.zoom, frame.camera.zoom, 1)
        })

        shape(CGRect(origin: .zero, size: Pad.size), radius: Pad.radius, fill: Theme.padFill, line: Theme.padLine, width: 1, in: pad)
        addStrips()
        addSide(\.right, EdgeSettings().rightFunction, from: Film.volume.lowerBound, onRight: true)
        addSide(\.left, EdgeSettings().leftFunction, from: Film.brightness.lowerBound, onRight: false)

        let icon = CALayer()
        icon.contents = art.icon
        icon.minificationFilter = .trilinear   // at zoom 1 it is half as large as it was made
        icon.frame = Pad.icon
        pad.addSublayer(icon)

        let whole = Film.Camera.whole, middle = Pad.size.width / 2
        words(Film.greeting, .title, \.greeting, at: CGPoint(x: middle, y: Pad.titleTop), spacing: 28, anchor: .center, seenBy: whole)
        words(Film.title, .title, \.title, at: CGPoint(x: middle, y: Pad.titleTop), spacing: 28, anchor: .center, seenBy: whole)
        words(Film.rightHeadline, .headline, \.right.headline, at: CGPoint(x: Pad.headlineLeading, y: Pad.headlineMiddle - 10),
              spacing: 20, anchor: .leading, seenBy: .right)
        words(Film.leftHeadline, .headline, \.left.headline, at: CGPoint(x: Pad.size.width - Pad.headlineLeading, y: Pad.headlineMiddle - 10),
              spacing: 20, anchor: .trailing, seenBy: .left)
        for zone in Film.Zone.allCases { addName(of: zone) }
        CATransaction.commit()
    }

    // MARK: Shapes

    @discardableResult
    private func shape(_ frame: CGRect, radius: CGFloat, fill: Color?, line: Color? = nil, width: CGFloat = 0, in parent: CALayer) -> CALayer {
        let layer = CALayer()
        layer.frame = frame
        layer.cornerRadius = radius
        if radius * 2 < min(frame.width, frame.height) { layer.cornerCurve = .continuous }   // the rest are capsules and circles
        layer.backgroundColor = fill.map(art.color)
        layer.borderColor = line.map(art.color)
        layer.borderWidth = width
        parent.addSublayer(layer)
        return layer
    }

    private func circle(at center: CGPoint, diameter: CGFloat, fill: Color?, line: Color, width: CGFloat, in parent: CALayer) -> CALayer {
        shape(CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter),
              radius: diameter / 2, fill: fill, line: line, width: width, in: parent)
    }

    private func group(_ opacity: KeyPath<Film.Frame, Double>, at point: CGPoint = .zero, in parent: CALayer) -> CALayer {
        let group = CALayer()
        group.position = point
        parent.addSublayer(group)
        fade(group, opacity)
        return group
    }

    private func fade(_ layer: CALayer, _ opacity: KeyPath<Film.Frame, Double>) {
        tracks.append(Track(layer: layer, key: "opacity") { $0[keyPath: opacity] })
    }

    private func addStrips() {
        let strips = group(\.strips, in: pad)
        for (y, color) in [(Pad.inset, Theme.switchApps), (Pad.size.height - Pad.inset, Theme.skipSongs)] {
            shape(CGRect(x: (Pad.size.width - Pad.stripLength) / 2, y: y - Pad.thickness / 2, width: Pad.stripLength, height: Pad.thickness),
                  radius: Pad.thickness / 2, fill: color, in: strips)
        }
        _ = circle(at: Pad.corner, diameter: 24, fill: nil, line: Theme.mute, width: 3, in: strips)
    }

    /// One side bar filled to its level, with the finger on it and the number beside it.
    private func addSide(_ side: KeyPath<Film.Frame, Film.Slide>, _ function: EdgeFunction, from start: Double, onRight: Bool) {
        let x = onRight ? Pad.size.width - Pad.inset : Pad.inset, color = Theme.color(for: function)

        let bar = group(side.appending(path: \.bar), in: pad)
        let well = CGRect(x: x - Pad.thickness / 2, y: Pad.barTop, width: Pad.thickness, height: Pad.barBottom - Pad.barTop)
        shape(well, radius: Pad.thickness / 2, fill: Theme.padWell, in: bar)
        let fill = shape(well, radius: Pad.thickness / 2, fill: color, in: bar)
        fill.anchorPoint = CGPoint(x: 0.5, y: 1)
        fill.position = CGPoint(x: x, y: Pad.barBottom)
        tracks.append(Track(layer: fill, key: "bounds.size.height") { Pad.barBottom - Pad.y(at: $0[keyPath: side].level) })

        // Where it has been, when it isn't seen moving.
        for i in 0..<3 {
            let t = Double(i) / 3
            let print = finger(at: CGPoint(x: x, y: Pad.barTop))
            tracks.append(Track(layer: print, key: "position.y") { Pad.y(at: start + ($0[keyPath: side].level - start) * t) })
            tracks.append(Track(layer: print, key: "opacity") {
                $0[keyPath: side].prints ? $0[keyPath: side].finger * (0.25 + 0.75 * t) : 0
            })
        }
        let finger = finger(at: CGPoint(x: x, y: Pad.barTop))
        fade(finger, side.appending(path: \.finger))
        tracks.append(Track(layer: finger, key: "position.y") { Pad.y(at: $0[keyPath: side].level) })

        addReadout(side, function, color: color, x: onRight ? Pad.size.width + 11 : -11, anchor: onRight ? .leading : .trailing,
                   seenBy: onRight ? .right : .left)
    }

    private func finger(at point: CGPoint) -> CALayer {
        circle(at: point, diameter: Pad.fingertip, fill: Theme.fingertip, line: Theme.fingertipLine, width: 0.5, in: pad)
    }

    // MARK: Words and numbers

    /// `point` is where the text's anchor is on the trackpad. At `camera` it lands on whole pixels at the size it was made.
    private func place(_ picture: CGImage, at point: CGPoint, anchor: UnitPoint, seenBy camera: Film.Camera, in parent: CALayer) -> CALayer {
        let size = CGSize(width: CGFloat(picture.width) / art.scale, height: CGFloat(picture.height) / art.scale)
        let origin = CGPoint(x: parent.position.x + point.x, y: parent.position.y + point.y)
        let onPage = camera.point(origin)
        let pixel = { (value: CGFloat) in (value * self.art.scale).rounded() / self.art.scale }
        let corner = CGPoint(x: pixel(onPage.x - size.width * anchor.x), y: pixel(onPage.y - size.height * anchor.y))

        let layer = CALayer()
        layer.contents = picture
        layer.contentsScale = art.scale
        layer.anchorPoint = .zero
        layer.bounds.size = size
        layer.transform = CATransform3DMakeScale(1 / camera.zoom, 1 / camera.zoom, 1)
        layer.position = CGPoint(x: point.x + (corner.x - onPage.x) / camera.zoom, y: point.y + (corner.y - onPage.y) / camera.zoom)
        parent.addSublayer(layer)
        return layer
    }

    private func words(_ lines: [String], _ style: WelcomeArtwork.Style, _ opacity: KeyPath<Film.Frame, Double>, at point: CGPoint,
                       spacing: CGFloat, anchor: UnitPoint, seenBy camera: Film.Camera) {
        let block = group(opacity, in: pad)
        for (i, line) in lines.enumerated() {
            _ = place(art.words(line, style), at: CGPoint(x: point.x, y: point.y + spacing * CGFloat(i)), anchor: anchor, seenBy: camera, in: block)
        }
    }

    /// Name and number ride along with the finger; they stand on whole pixels where the slide ends.
    private func addReadout(_ side: KeyPath<Film.Frame, Film.Slide>, _ function: EdgeFunction, color: Color, x: CGFloat,
                            anchor: UnitPoint, seenBy camera: Film.Camera) {
        let end = side == \Film.Frame.right ? Film.volume.upperBound : Film.brightness.upperBound
        let readout = group(side.appending(path: \.readout), at: CGPoint(x: x, y: Pad.y(at: end)), in: pad)
        tracks.append(Track(layer: readout, key: "position.y") { Pad.y(at: $0[keyPath: side].level) })
        _ = place(art.label(function.title, symbol: function.symbol, color: color, size: 13), at: CGPoint(x: 0, y: -14.5),
                  anchor: anchor, seenBy: camera, in: readout)
        let percent = { (level: Double) in Int((level * 100).rounded()) }
        let number = place(art.number(percent(end)), at: CGPoint(x: 0, y: 4.5), anchor: anchor, seenBy: camera, in: readout)
        let art = art
        tracks.append(Track(layer: number, key: "contents", isSwapped: true) { art.number(percent($0[keyPath: side].level)) })
    }

    private func addName(of zone: Film.Zone) {
        let name = group(\.[name: zone], in: pad), whole = Film.Camera.whole
        let middle = CGPoint(x: Pad.size.width / 2, y: Pad.size.height / 2)
        func label(_ symbol: String, _ color: Color, at point: CGPoint, anchor: UnitPoint = .center) {
            _ = place(art.label(zone.name, symbol: symbol, color: color, size: 14), at: point, anchor: anchor, seenBy: whole, in: name)
        }
        /// The sides are narrow: icon over name.
        func stacked(_ function: EdgeFunction, x: CGFloat) {
            _ = place(art.symbol(function.symbol, color: Theme.color(for: function)), at: CGPoint(x: x, y: middle.y - 12), anchor: .center, seenBy: whole, in: name)
            _ = place(art.words(zone.name, .name), at: CGPoint(x: x, y: middle.y + 12), anchor: .center, seenBy: whole, in: name)
        }
        switch zone {
        case .right: stacked(EdgeSettings().rightFunction, x: Pad.size.width + 54)
        case .left: stacked(EdgeSettings().leftFunction, x: -54)
        case .top: label("rectangle.grid.3x2.fill", Theme.switchApps, at: CGPoint(x: middle.x, y: -22))
        case .bottom: label("forward.fill", Theme.skipSongs, at: CGPoint(x: middle.x, y: Pad.size.height + 22))
        case .corner: label("speaker.slash.fill", Theme.mute, at: CGPoint(x: Pad.size.width + 14, y: Pad.corner.y), anchor: .leading)
        }
    }
}

// MARK: - Colours and words as pictures

/// What the layers are made of, for one appearance and one display scale.
final class WelcomeArtwork {

    enum Style { case title, headline, name }

    let appearance: NSAppearance
    let scale: CGFloat
    private var made: [String: CGImage] = [:]

    init(appearance: NSAppearance, scale: CGFloat) {
        self.appearance = appearance
        self.scale = scale
    }

    func color(_ color: Color) -> CGColor {
        var resolved = CGColor(gray: 0, alpha: 0)
        appearance.performAsCurrentDrawingAppearance { resolved = NSColor(color).cgColor }
        return resolved
    }

    func words(_ text: String, _ style: Style) -> CGImage {
        picture("\(style) \(text)") {
            switch style {
            case .title: return Text(text).font(.system(size: 24, weight: .bold)).tracking(-0.3)
            case .headline: return Text(text).font(.system(size: 34, weight: .bold)).tracking(-0.5)
            case .name: return Text(text).font(.system(size: 14, weight: .semibold))
            }
        }
    }

    func label(_ text: String, symbol: String, color: Color, size: CGFloat) -> CGImage {
        picture("label \(size) \(text)") {
            (Text(Image(systemName: symbol)).foregroundColor(color) + Text("  \(text)")).font(.system(size: size, weight: .semibold))
        }
    }

    func symbol(_ name: String, color: Color) -> CGImage {
        picture("symbol \(name)") { Text(Image(systemName: name)).font(.system(size: 16, weight: .semibold)).foregroundColor(color) }
    }

    func number(_ percent: Int) -> CGImage {
        picture("number \(percent)") {
            Text("\(percent)").font(.system(size: 54, design: .rounded)).monospacedDigit()
                + Text("%").font(.system(size: 24, design: .rounded)).foregroundColor(.secondary)
        }
    }

    /// Every number a slide counts through, made ahead: together they take longer than one refresh of the display.
    func makeNumbers() {
        for level in [WelcomeFilm.volume, WelcomeFilm.brightness] {
            for percent in Int((level.lowerBound * 100).rounded())...Int((level.upperBound * 100).rounded()) { _ = number(percent) }
        }
    }

    /// Twice the size it is printed at, which is its size in the close-ups.
    var icon: CGImage {
        picture("icon") {
            let side = WelcomeFilm.Pad.icon.width * 2
            return Image(nsImage: padletIcon).resizable().interpolation(.high).frame(width: side, height: side)
        }
    }

    private func picture(_ key: String, _ view: () -> some View) -> CGImage {
        if let made = made[key] { return made }
        let picture = MainActor.assumeIsolated {
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let renderer = ImageRenderer(content: view().fixedSize().environment(\.colorScheme, isDark ? .dark : .light))
            renderer.scale = scale
            return renderer.cgImage ?? Self.blank
        }
        made[key] = picture
        return picture
    }

    private static let blank = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
}
