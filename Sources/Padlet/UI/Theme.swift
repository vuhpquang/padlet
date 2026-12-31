// UI/Theme.swift
// Padlet's design tokens (DESIGN.md §3): colours for light and dark, sizes, and what a gesture family is called.

import AppKit
import SwiftUI

enum Theme {

    // MARK: Accent

    static let accent = Color(red: 0.36, green: 0.35, blue: 0.94)
    static let accentNS = NSColor(srgbRed: 0.36, green: 0.35, blue: 0.94, alpha: 1)
    /// The accent as text or as a glyph. The accent itself is only 2.6:1 on a dark surface.
    static let ink = Paint.accent.ink

    // MARK: Text and surfaces of the panel and the quick menu

    static let secondary = Color(nsColor: .shades(0x55565F, 0xB2B3BE))
    static let disabled = Color(nsColor: .disabledControlTextColor)
    static let warning = Color(nsColor: .shades(0x8F4A00, 0xFFB454))
    /// The popover's own background, painted over the system material so that text on it is as readable on every wallpaper.
    static let panel = Color(nsColor: .shades(0xF1F1F5, 0x1E1E23))
    static let card = Color(nsColor: .shades(0xFFFFFF, 0x2A2A31))
    static let line = Color(nsColor: .shades(0xD3D3DB, 0x3B3B44, highContrast: 0x6E6F7A, 0x9A9BA6))

    // MARK: The trackpad in the panel

    static let pad = Color(nsColor: .shades(padLight, padDark))
    static let padBorder = Color(nsColor: .shades(0xC3C3CD, 0x4C4C57, highContrast: 0x6E6F7A, 0x9A9BA6))
    static let tip = Color(nsColor: .shades(0xD6D6D8, 0x46464C))
    static let tipBorder = Color(nsColor: .shades(0x8A8A90, 0x8C8C94))
    fileprivate static let padLight = 0xFAFAFC, padDark = 0x26262C

    /// What a thing Padlet does looks like. `fill` is the colour itself (a level, the onboarding's bars); `ink` is the
    /// same colour as text or a glyph, at least 4.5:1 on the surfaces and on `tint`; `tint` is the colour washed over the pad.
    struct Paint: Equatable {
        let fill: Color
        let ink: Color
        let tint: Color

        init(_ hex: Int, ink light: Int, _ dark: Int) {
            fill = Color(nsColor: NSColor(hex: hex))
            ink = Color(nsColor: .shades(light, dark))
            tint = Color(nsColor: .shades(NSColor(hex: padLight).mixed(with: NSColor(hex: hex), 0.20),
                                          NSColor(hex: padDark).mixed(with: NSColor(hex: hex), 0.26)))
        }

        private init(fill: Color, ink: Color, tint: Color) { (self.fill, self.ink, self.tint) = (fill, ink, tint) }

        static let accent = Paint(0x5C59F0, ink: 0x4744CF, 0xA9A7FF)
        static let volume = Paint(0x30A6FF, ink: 0x0A5C9C, 0x7FC8FF)
        static let brightness = Paint(0xFF9E0A, ink: 0x854B00, 0xFFBE5C)
        static let keyboard = Paint(0xB073FF, ink: 0x6A34AF, 0xD0ACFF)
        static let scroll = Paint(0x33C78C, ink: 0x0A6343, 0x6FE0B3)
        static let songs = Paint(0xFF5C8C, ink: 0xA82A4D, 0xFF9ABA)
        static let mute = Paint(0xE6474D, ink: 0xA82329, 0xFF9C9F)
        /// Something that is off: no colour at all.
        static let off = Paint(fill: .clear, ink: secondary, tint: Color(nsColor: .shades(0xE4E4EA, 0x38383F)))

        static func of(_ function: EdgeFunction) -> Paint {
            switch function {
            case .off: return .off
            case .volume: return .volume
            case .brightness: return .brightness
            case .keyboardBacklight: return .keyboard
            case .scroll: return .scroll
            case .zoom: return .songs
            }
        }
    }

    /// A glyph lying on a level's own colour, which is bright in light and dark alike.
    static let onLevel = Color(nsColor: NSColor(hex: 0x1B1B20))

    // MARK: Sizes

    static let panelWidth: CGFloat = 340
    static let quickMenuWidth: CGFloat = 272

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        /// Panel and quick menu side padding.
        static let edge: CGFloat = 14
    }

    enum Size {
        static let row: CGFloat = 36
        static let quickRow: CGFloat = 28
        static let appIcon: CGFloat = 26
        static let glyph: CGFloat = 18
        static let titleGlyph: CGFloat = 24
        static let iconButton: CGFloat = 28
        static let picker: CGFloat = 168
        static let field: CGFloat = 220
        static let slider: CGFloat = 112
        static let shortSlider: CGFloat = 80
        static let label: CGFloat = 34
        static let wideLabel: CGFloat = 50
        static let fingertip: CGFloat = 22
        static let outline: CGFloat = 2
    }

    enum Radius {
        static let card: CGFloat = 12
        static let button: CGFloat = 8
    }

    // MARK: The trackpad drawn in the onboarding, and what its edges are for besides an `EdgeFunction`

    static let padFill = Color.primary.opacity(0.06)
    static let padLine = Color.primary.opacity(0.18)
    static let padWell = Color.primary.opacity(0.10)
    static let fingertip = Color.primary.opacity(0.22)
    static let fingertipLine = Color.primary.opacity(0.35)
    static let switchApps = accent
    static let skipSongs = Paint.songs.fill
    static let mute = Paint.mute.fill

    static func color(for function: EdgeFunction) -> Color {
        function == .off ? .secondary : Paint.of(function).fill
    }

    // MARK: Gesture families

    static func symbol(for family: GestureFamily) -> String {
        switch family {
        case .threeFinger: return "hand.raised.fingers.spread.fill"
        case .fourFinger: return "hand.raised.fill"
        case .fiveFinger: return "hand.wave.fill"
        case .cornerForceClick: return "square.dashed.inset.filled"
        case .topEdge: return "arrow.left.and.right.square.fill"
        case .twoFingerEdgeSwipe: return "2.circle.fill"
        case .threeFingerEdgeSwipe: return "3.circle.fill"
        }
    }

    static func title(for family: GestureFamily) -> String {
        switch family {
        case .threeFinger: return "Three-Finger Tap / Click"
        case .fourFinger: return "Four-Finger Tap / Click"
        case .fiveFinger: return "Five-Finger Tap / Click"
        case .cornerForceClick: return "Corner Force Click"
        case .topEdge: return "Top Edge Swipe"
        case .twoFingerEdgeSwipe: return "Two-Finger Edge Swipe"
        case .threeFingerEdgeSwipe: return "Three-Finger Edge Swipe"
        }
    }

    static func subtitle(for family: GestureFamily) -> String {
        switch family {
        case .threeFinger, .fourFinger, .fiveFinger: return "Quick tap, or hold for a click"
        case .cornerForceClick: return "Press hard in a trackpad corner"
        case .topEdge: return "Flick along the top edge"
        case .twoFingerEdgeSwipe, .threeFingerEdgeSwipe: return "Start at an edge, swipe inward"
        }
    }
}

// MARK: - Colours per appearance

extension NSColor {
    convenience init(hex: Int) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    /// This colour with `amount` of `other` laid over it.
    func mixed(with other: NSColor, _ amount: CGFloat) -> NSColor {
        blended(withFraction: amount, of: other) ?? self
    }

    static func shades(_ light: Int, _ dark: Int) -> NSColor { shades(NSColor(hex: light), NSColor(hex: dark)) }

    /// `highContrast` is used while Increase Contrast is on.
    static func shades(_ light: Int, _ dark: Int, highContrast: Int, _ darkHighContrast: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let looks: [NSAppearance.Name] = [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]
            switch appearance.bestMatch(from: looks) {
            case .darkAqua: return NSColor(hex: dark)
            case .accessibilityHighContrastAqua: return NSColor(hex: highContrast)
            case .accessibilityHighContrastDarkAqua: return NSColor(hex: darkHighContrast)
            default: return NSColor(hex: light)
            }
        }
    }

    static func shades(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
    }
}
