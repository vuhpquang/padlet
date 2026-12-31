// UI/TrackpadZones.swift
// The menu bar panel's trackpad as plain values: which zones it has, what each one shows for the current settings,
// which gestures are set in it, where it lies and which zone an arrow key goes to. Drawn by UI/TrackpadMap.swift.

import CoreGraphics

/// Raw values are persisted (`PanelRouter`): the panel opens on the zone picked last.
enum TrackpadZone: String, CaseIterable, Identifiable {
    case left, right, top, bottom, corners, fingers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: return "Left edge"
        case .right: return "Right edge"
        case .top: return "Top edge"
        case .bottom: return "Bottom edge"
        case .corners: return "Corners"
        case .fingers: return "Fingers"
        }
    }

    /// The gesture families set in this zone. In the middle that depends on the number of fingers.
    func families(fingers: Int) -> [GestureFamily] {
        switch self {
        case .left, .right, .bottom: return []
        case .top: return [.topEdge]
        case .corners: return [.cornerForceClick]
        case .fingers:
            switch fingers {
            case 2: return [.twoFingerEdgeSwipe]
            case 3: return [.threeFinger, .threeFingerEdgeSwipe]
            case 4: return [.fourFinger]
            case 5: return [.fiveFinger]
            default: return []
            }
        }
    }

    static let fingerCounts = 2...5
}

// MARK: - What a zone shows

struct ZoneFace: Equatable {
    /// What the zone is for right now; `off` = a touch there does nothing.
    enum Job: Equatable {
        case slide(EdgeFunction), switchApps, songs, mute, gestures, off
    }

    var job: Job
    /// SF Symbols, left to right.
    var symbols: [String]
    /// The job in words, for VoiceOver and the tooltip.
    var summary: String

    var isOn: Bool { job != .off }

    /// The function whose level the zone fills up to (volume and brightness have one).
    var level: EdgeFunction? {
        if case .slide(let function) = job, function.kind == .level { return function }
        return nil
    }
}

/// The settings the trackpad drawing depends on.
struct ZoneModel: Equatable {
    var flags: FeatureFlags
    var edge: EdgeSettings
    var mapping: GestureMapping

    private var edges: Bool { flags.masterEnabled && flags.edgeControls }

    /// A family that is on and does something in at least one of its slots.
    private func works(_ family: GestureFamily) -> Bool {
        flags.masterEnabled && flags.isEnabled(family) && GestureSlot.slots(in: family).contains { mapping[$0] != .none }
    }

    func face(_ zone: TrackpadZone, fingers: Int = 3) -> ZoneFace {
        switch zone {
        case .left, .right:
            let function = edge.function(forLeftEdge: zone == .left)
            guard edges, function != .off else { return ZoneFace(job: .off, symbols: [function.symbol], summary: "Off") }
            return ZoneFace(job: .slide(function), symbols: [function.symbol], summary: function.title)

        case .top:
            let switcher = edges && edge.topAppSwitcher, swipe = works(.topEdge)
            let words = [switcher ? "App switcher" : nil, swipe ? "Swipe" : nil].compactMap { $0 }
            guard let first = words.first else { return ZoneFace(job: .off, symbols: ["square.grid.3x2"], summary: "Off") }
            return ZoneFace(job: switcher ? .switchApps : .gestures,
                            symbols: [switcher ? "square.grid.3x2.fill" : "arrow.left.and.right"],
                            summary: words.count == 1 ? first : "App switcher and swipe")

        case .bottom:
            let skip = edge.invertMediaSwipe ? ["forward.fill", "backward.fill"] : ["backward.fill", "forward.fill"]
            guard edges, edge.mediaStrip || edge.mediaTap else { return ZoneFace(job: .off, symbols: skip, summary: "Off") }
            let symbols = !edge.mediaStrip ? ["playpause.fill"] : edge.mediaTap ? [skip[0], "playpause.fill", skip[1]] : skip
            return ZoneFace(job: .songs, symbols: symbols, summary: edge.mediaStrip ? "Media strip" : "Play or pause")

        case .corners:
            let mute = edges && edge.quickMute, click = works(.cornerForceClick)
            guard mute || click else { return ZoneFace(job: .off, symbols: ["speaker.slash.fill"], summary: "Off") }
            return ZoneFace(job: mute ? .mute : .gestures, symbols: [mute ? "speaker.slash.fill" : "hand.tap.fill"],
                            summary: mute && click ? "Mute and force click" : mute ? "Mute" : "Force click")

        case .fingers:
            let on = flags.masterEnabled && zone.families(fingers: fingers).contains(where: flags.isEnabled)
            return ZoneFace(job: on ? .gestures : .off, symbols: ["hand.raised.fingers.spread.fill"],
                            summary: "\(fingers) fingers, \(on ? "on" : "off")")
        }
    }
}

// MARK: - Where the zones lie

enum PadLayout {
    static let size = CGSize(width: 312, height: 204)
    static let radius: CGFloat = 20
    static let inset: CGFloat = 8
    static let strip: CGFloat = 30
    static let gap: CGFloat = 4
    /// Where a zone follows the pad's own corner, and everywhere else.
    static let outer = radius - inset, inner: CGFloat = 9

    struct Corners: Equatable { var topLeft = inner, bottomLeft = inner, bottomRight = inner, topRight = inner }

    static func frame(_ zone: TrackpadZone) -> CGRect {
        let right = size.width - inset - strip, bottom = size.height - inset - strip, start = inset + strip + gap
        switch zone {
        case .left: return CGRect(x: inset, y: inset, width: strip, height: size.height - 2 * inset)
        case .right: return CGRect(x: right, y: start, width: strip, height: size.height - inset - start)
        case .top: return CGRect(x: start, y: inset, width: right - gap - start, height: strip)
        case .bottom: return CGRect(x: start, y: bottom, width: right - gap - start, height: strip)
        case .corners: return CGRect(x: right, y: inset, width: strip, height: strip)
        case .fingers: return CGRect(x: start, y: start, width: right - gap - start, height: bottom - gap - start)
        }
    }

    static func corners(_ zone: TrackpadZone) -> Corners {
        switch zone {
        case .left: return Corners(topLeft: outer, bottomLeft: outer)
        case .right: return Corners(bottomRight: outer)
        case .corners: return Corners(topRight: outer)
        case .top, .bottom, .fingers: return Corners()
        }
    }

    /// The middles of five fingertips lying like a hand, in the middle zone, thumb first.
    static let fingertips = [CGPoint(x: 44, y: 74), CGPoint(x: 78, y: 50), CGPoint(x: 114, y: 42),
                             CGPoint(x: 150, y: 52), CGPoint(x: 182, y: 78)]

    /// The fingertips that touch in a gesture with this many fingers: all but the thumb first, then the thumb.
    static func touching(_ fingers: Int) -> Set<Int> {
        switch fingers {
        case 2: return [1, 2]
        case 3: return [1, 2, 3]
        case 4: return [1, 2, 3, 4]
        default: return [0, 1, 2, 3, 4]
        }
    }
}

// MARK: - Arrow keys

extension TrackpadZone {
    enum Direction: CaseIterable { case left, right, up, down }

    /// The zone next to this one on the trackpad, or nil at its border.
    func neighbour(_ direction: Direction) -> TrackpadZone? {
        switch (self, direction) {
        case (.fingers, .left), (.top, .left), (.bottom, .left): return .left
        case (.fingers, .right), (.bottom, .right), (.corners, .down): return .right
        case (.fingers, .up), (.left, .up), (.corners, .left): return .top
        case (.fingers, .down), (.left, .down), (.right, .down): return .bottom
        case (.top, .right), (.right, .up): return .corners
        case (.left, .right), (.right, .left), (.top, .down), (.bottom, .up): return .fingers
        default: return nil
        }
    }
}
