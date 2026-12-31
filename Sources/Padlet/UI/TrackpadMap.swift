// UI/TrackpadMap.swift
// The trackpad that is the menu bar panel's menu: each zone wears the colour and the icon of what it does now, the
// side edges fill up to their live level, and a click (or an arrow key) picks the zone whose controls are below.
// The values behind it are in UI/TrackpadZones.swift.

import SwiftUI

struct TrackpadMap: View {
    let model: ZoneModel
    let levels: EdgeLevels      // followed by the strips that show one, not by the map
    let zone: TrackpadZone
    let fingers: Int
    let pick: (TrackpadZone) -> Void

    @FocusState private var focused: Bool
    /// The ring is for the keyboard: it shows after Tab or an arrow key, never after a click.
    @State private var ring = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: PadLayout.radius, style: .continuous)
                .fill(Theme.pad)
                .overlay(RoundedRectangle(cornerRadius: PadLayout.radius, style: .continuous).strokeBorder(Theme.padBorder))
            ForEach(TrackpadZone.allCases) { item in
                let frame = PadLayout.frame(item)
                ZoneButton(zone: item, face: model.face(item, fingers: fingers), levels: levels, selected: item == zone,
                           fingers: fingers) {
                    ring = false
                    pick(item)
                }
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(width: PadLayout.size.width, height: PadLayout.size.height)
        .overlay {
            if ring && focused {
                RoundedRectangle(cornerRadius: PadLayout.radius + 3, style: .continuous)
                    .stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
                    .padding(-3)
            }
        }
        // One stop for Tab, then the arrow keys go from zone to zone.
        .focusable()
        .withoutFocusEffect()
        .focused($focused)
        .onChange(of: focused) { isFocused in ring = isFocused && NSApp.currentEvent?.type == .keyDown }
        .onMoveCommand { direction in
            ring = true
            if let next = zone.neighbour(TrackpadZone.Direction(direction)) { pick(next) }
        }
        .onAppear { focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Trackpad")
    }
}

private extension TrackpadZone.Direction {
    init(_ direction: MoveCommandDirection) {
        switch direction {
        case .left: self = .left
        case .right: self = .right
        case .up: self = .up
        case .down: self = .down
        @unknown default: self = .down
        }
    }
}

private extension View {
    /// The map draws its own ring; before macOS 14 the system's stays too.
    @ViewBuilder
    func withoutFocusEffect() -> some View {
        if #available(macOS 14.0, *) { focusEffectDisabled() } else { self }
    }
}

// MARK: - One zone

private struct ZoneButton: View {
    let zone: TrackpadZone
    let face: ZoneFace
    let levels: EdgeLevels
    let selected: Bool
    let fingers: Int
    let action: () -> Void

    @State private var hovered = false

    private var shape: UnevenRoundedRectangle {
        let c = PadLayout.corners(zone)
        return UnevenRoundedRectangle(topLeadingRadius: c.topLeft, bottomLeadingRadius: c.bottomLeft,
                                      bottomTrailingRadius: c.bottomRight, topTrailingRadius: c.topRight, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .motion(.state, value: face.paint)
                .clipShape(shape)
                .overlay(shape.strokeBorder(face.paint.ink, lineWidth: Theme.Size.outline).opacity(selected ? 1 : hovered ? 0.4 : 0))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovered = $0 }
        .help("\(zone.title): \(face.summary)")
        .accessibilityLabel(zone.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .modifier(ZoneValue(face: face, levels: levels))
    }

    @ViewBuilder
    private var content: some View {
        switch zone {
        case .fingers:
            FingertipsView(touching: PadLayout.touching(fingers), on: face.isOn, selected: selected)
        case .left, .right:
            if let function = face.level {
                LevelStrip(function: function, levels: levels, height: PadLayout.frame(zone).height)
            } else {
                StripGlyph(symbol: face.symbols[0], color: face.paint.ink).background(face.paint.tint)
            }
        case .top, .bottom, .corners:
            HStack(spacing: 24) {
                ForEach(face.symbols, id: \.self) { ZoneGlyph(symbol: $0) }
            }
            .foregroundStyle(face.paint.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(face.paint.tint)
        }
    }
}

/// VoiceOver reads the live level, so this follows the levels, and only this.
private struct ZoneValue: ViewModifier {
    let face: ZoneFace
    @ObservedObject var levels: EdgeLevels

    func body(content: Content) -> some View {
        content.accessibilityValue(face.level.map { "\(face.summary), \(levels.text($0) ?? "not available here")" } ?? face.summary)
    }
}

private struct ZoneGlyph: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .imageScale(.medium)
    }
}

/// The icon at the foot of a side edge.
private struct StripGlyph: View {
    let symbol: String
    let color: Color

    var body: some View {
        ZoneGlyph(symbol: symbol)
            .foregroundStyle(color)
            .frame(width: PadLayout.strip, height: PadLayout.strip)
            .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// A side edge filled up to its level. The icon is dark on the fill and in the function's ink above it.
private struct LevelStrip: View {
    let function: EdgeFunction
    @ObservedObject var levels: EdgeLevels
    let height: CGFloat

    var body: some View {
        let level = levels.value(function)
        let paint = level == nil ? Theme.Paint.off : .of(function)   // this display or output has no level to show
        let glyph = levels.symbol(function)
        StripGlyph(symbol: glyph, color: paint.ink)
            .background(paint.tint)
            .overlay {
                StripGlyph(symbol: glyph, color: Theme.onLevel)
                    .background(paint.fill)
                    .mask(alignment: .bottom) { Rectangle().frame(height: height * CGFloat(level ?? 0)) }
            }
            .motion(.level, value: level)
    }
}

/// Five fingertips; the ones a gesture with this many fingers uses are filled.
private struct FingertipsView: View {
    let touching: Set<Int>
    let on: Bool
    let selected: Bool

    var body: some View {
        ZStack {
            ForEach(PadLayout.fingertips.indices, id: \.self) { i in
                let lit = selected && on && touching.contains(i), marked = selected && touching.contains(i)
                Circle()
                    .fill(lit ? Theme.accent : Theme.tip)
                    .overlay(Circle().strokeBorder(marked ? Theme.ink : Theme.tipBorder, lineWidth: marked ? Theme.Size.outline : 1))
                    .frame(width: Theme.Size.fingertip, height: Theme.Size.fingertip)
                    .position(PadLayout.fingertips[i])
            }
        }
    }
}

extension ZoneFace {
    var paint: Theme.Paint {
        switch job {
        case .slide(let function): return .of(function)
        case .switchApps, .gestures: return .accent
        case .songs: return .songs
        case .mute: return .mute
        case .off: return .off
        }
    }
}
