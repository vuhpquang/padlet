// UI/WelcomeStage.swift
// Draws a picture of `WelcomeFilm`: the trackpad with everything printed on and around it, through the
// film's camera. It is drawn from shapes and type at every zoom (never a scaled bitmap), so bars, corners,
// fingertip and text stay sharp and in proportion.

import SwiftUI

struct WelcomeStage: View, Equatable {
    let shots: [WelcomeFilm.Shot]

    static let spokenDescription: String = {
        let name = { (zone: WelcomeFilm.Zone) in zone.name.lowercased() }
        return "\(WelcomeFilm.greeting.joined(separator: " ")). Slide a finger along an edge of the trackpad. Right edge: \(name(.right)). "
            + "Left edge: \(name(.left)). Top edge: \(name(.top)). Bottom edge: \(name(.bottom)). "
            + "Double-tap the top-right corner: \(name(.corner))."
    }()

    var body: some View {
        Canvas { context, _ in
            for shot in shots {
                guard shot.opacity < 1 else { Self.draw(shot.frame, in: context); continue }
                context.drawLayer { layer in
                    layer.opacity = shot.opacity
                    layer.drawLayer { Self.draw(shot.frame, in: $0) }
                }
            }
        }
    }

    private typealias Pad = WelcomeFilm.Pad

    // MARK: The trackpad

    private static func draw(_ frame: WelcomeFilm.Frame, in page: GraphicsContext) {
        var pad = page
        pad.translateBy(x: frame.camera.origin.x, y: frame.camera.origin.y)
        pad.scaleBy(x: frame.camera.zoom, y: frame.camera.zoom)

        let outline = CGRect(origin: .zero, size: Pad.size)
        pad.fill(Path(roundedRect: outline, cornerRadius: Pad.radius, style: .continuous), with: .color(Theme.padFill))
        pad.stroke(Path(roundedRect: outline.insetBy(dx: 0.5, dy: 0.5), cornerRadius: Pad.radius - 0.5, style: .continuous),
                   with: .color(Theme.padLine), lineWidth: 1)

        drawStrips(frame.strips, in: pad)
        drawSlide(frame.right, function: EdgeSettings().rightFunction, onRight: true, in: pad)
        drawSlide(frame.left, function: EdgeSettings().leftFunction, onRight: false, in: pad)

        pad.draw(icon, in: Pad.icon)
        drawTitle(WelcomeFilm.greeting, opacity: frame.greeting, in: pad)
        drawTitle(WelcomeFilm.title, opacity: frame.title, in: pad)
        drawHeadline(WelcomeFilm.rightHeadline, opacity: frame.right.headline, anchor: .leading, in: pad)
        drawHeadline(WelcomeFilm.leftHeadline, opacity: frame.left.headline, anchor: .trailing, in: pad)

        for zone in WelcomeFilm.Zone.allCases { drawName(of: zone, opacity: frame.names[zone] ?? 0, in: pad) }
    }

    private static func drawStrips(_ opacity: Double, in pad: GraphicsContext) {
        guard opacity > 0 else { return }
        var pad = pad
        pad.opacity *= opacity
        for (y, color) in [(Pad.inset, Theme.switchApps), (Pad.size.height - Pad.inset, Theme.skipSongs)] {
            let strip = CGRect(x: (Pad.size.width - Pad.stripLength) / 2, y: y - Pad.thickness / 2,
                               width: Pad.stripLength, height: Pad.thickness)
            pad.fill(Path(roundedRect: strip, cornerRadius: Pad.thickness / 2, style: .continuous), with: .color(color))
        }
        pad.stroke(Path(ellipseIn: circle(at: Pad.corner, diameter: 21)), with: .color(Theme.mute), lineWidth: 3)
    }

    /// One side bar filled to its level, with the finger on it and the number beside it.
    private static func drawSlide(_ slide: WelcomeFilm.Slide, function: EdgeFunction, onRight: Bool, in pad: GraphicsContext) {
        guard slide.bar > 0 else { return }
        let x = onRight ? Pad.size.width - Pad.inset : Pad.inset
        let y = Pad.y(at: slide.level)
        let color = Theme.color(for: function)

        var bar = pad
        bar.opacity *= slide.bar
        let well = CGRect(x: x - Pad.thickness / 2, y: Pad.barTop, width: Pad.thickness, height: Pad.barBottom - Pad.barTop)
        let fill = CGRect(x: well.minX, y: y, width: well.width, height: Pad.barBottom - y)
        bar.fill(Path(roundedRect: well, cornerRadius: Pad.thickness / 2, style: .continuous), with: .color(Theme.padWell))
        bar.fill(Path(roundedRect: fill, cornerRadius: Pad.thickness / 2, style: .continuous), with: .color(color))

        if slide.prints {
            let start = Pad.y(at: (onRight ? WelcomeFilm.volume : WelcomeFilm.brightness).lowerBound)
            for i in 0..<4 {
                let t = CGFloat(i) / 3
                drawFingertip(at: CGPoint(x: x, y: start + (y - start) * t), opacity: slide.finger * (0.25 + 0.75 * t), in: pad)
            }
        } else {
            drawFingertip(at: CGPoint(x: x, y: y), opacity: slide.finger, in: pad)
        }
        drawReadout(slide, function: function, color: color, onRight: onRight, y: y, in: pad)
    }

    private static func drawFingertip(at point: CGPoint, opacity: Double, in pad: GraphicsContext) {
        guard opacity > 0 else { return }
        var pad = pad
        pad.opacity *= opacity
        pad.fill(Path(ellipseIn: circle(at: point, diameter: Pad.fingertip)), with: .color(Theme.fingertip))
        pad.stroke(Path(ellipseIn: circle(at: point, diameter: Pad.fingertip - 0.5)), with: .color(Theme.fingertipLine), lineWidth: 0.5)
    }

    private static func circle(at center: CGPoint, diameter: CGFloat) -> CGRect {
        CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
    }

    // MARK: Words and numbers

    /// Type for the close-up is set at the size it has there and drawn at half, so the camera brings it to full size.
    private static func closeUp(_ pad: GraphicsContext, at point: CGPoint) -> GraphicsContext {
        var context = pad
        context.translateBy(x: point.x, y: point.y)
        context.scaleBy(x: 0.5, y: 0.5)
        return context
    }

    private static func drawReadout(_ slide: WelcomeFilm.Slide, function: EdgeFunction, color: Color, onRight: Bool,
                                    y: CGFloat, in pad: GraphicsContext) {
        guard slide.readout > 0 else { return }
        var context = closeUp(pad, at: CGPoint(x: onRight ? Pad.size.width + 11 : -11, y: y))
        context.opacity *= slide.readout
        let anchor: UnitPoint = onRight ? .leading : .trailing
        context.draw(label(function.title, symbol: function.symbol, color: color, size: 13), at: CGPoint(x: 0, y: -29), anchor: anchor)
        let number = Text("\(Int((slide.level * 100).rounded()))").font(.system(size: 54, design: .rounded)).monospacedDigit()
        let percent = Text("%").font(.system(size: 24, design: .rounded)).foregroundColor(.secondary)
        context.draw(number + percent, at: CGPoint(x: 0, y: 9), anchor: anchor)
    }

    private static func drawHeadline(_ lines: [String], opacity: Double, anchor: UnitPoint, in pad: GraphicsContext) {
        guard opacity > 0 else { return }
        let x = anchor == .leading ? Pad.headlineLeading : Pad.size.width - Pad.headlineLeading
        var context = closeUp(pad, at: CGPoint(x: x, y: Pad.headlineMiddle))
        context.opacity *= opacity
        for (line, y) in zip(lines, [-20.0, 20.0]) {
            context.draw(Text(line).font(.system(size: 34, weight: .bold)).tracking(-0.5), at: CGPoint(x: 0, y: y), anchor: anchor)
        }
    }

    private static func drawTitle(_ lines: [String], opacity: Double, in pad: GraphicsContext) {
        guard opacity > 0 else { return }
        var pad = pad
        pad.opacity *= opacity
        for (i, line) in lines.enumerated() {
            pad.draw(Text(line).font(.system(size: 24, weight: .bold)).tracking(-0.3),
                     at: CGPoint(x: Pad.size.width / 2, y: Pad.titleTop + 28 * CGFloat(i)))
        }
    }

    private static func drawName(of zone: WelcomeFilm.Zone, opacity: Double, in pad: GraphicsContext) {
        guard opacity > 0 else { return }
        var pad = pad
        pad.opacity *= opacity
        let middle = CGPoint(x: Pad.size.width / 2, y: Pad.size.height / 2)
        switch zone {
        case .right: drawStacked(zone, EdgeSettings().rightFunction, at: CGPoint(x: Pad.size.width + 54, y: middle.y), in: pad)
        case .left: drawStacked(zone, EdgeSettings().leftFunction, at: CGPoint(x: -54, y: middle.y), in: pad)
        case .top:
            pad.draw(label(zone.name, symbol: "rectangle.grid.3x2.fill", color: Theme.switchApps, size: 14), at: CGPoint(x: middle.x, y: -22))
        case .bottom:
            pad.draw(label(zone.name, symbol: "forward.fill", color: Theme.skipSongs, size: 14), at: CGPoint(x: middle.x, y: Pad.size.height + 22))
        case .corner:
            pad.draw(label(zone.name, symbol: "speaker.slash.fill", color: Theme.mute, size: 14),
                     at: CGPoint(x: Pad.size.width + 14, y: Pad.corner.y), anchor: .leading)
        }
    }

    /// The sides are narrow: icon over name.
    private static func drawStacked(_ zone: WelcomeFilm.Zone, _ function: EdgeFunction, at point: CGPoint, in pad: GraphicsContext) {
        pad.draw(Text(Image(systemName: function.symbol)).font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.color(for: function)),
                 at: CGPoint(x: point.x, y: point.y - 12))
        pad.draw(Text(zone.name).font(.system(size: 14, weight: .semibold)), at: CGPoint(x: point.x, y: point.y + 12))
    }

    private static func label(_ text: String, symbol: String, color: Color, size: CGFloat) -> Text {
        (Text(Image(systemName: symbol)).foregroundColor(color) + Text("  \(text)")).font(.system(size: size, weight: .semibold))
    }

    private static let icon = Image(nsImage: padletIcon).interpolation(.high)
}
