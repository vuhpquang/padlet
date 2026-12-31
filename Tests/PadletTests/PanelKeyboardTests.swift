// Tests/PadletTests/PanelKeyboardTests.swift
// The panel without a mouse: it opens with the trackpad focused, and arrow keys pick the zones.

import AppKit
import SwiftUI
import XCTest
@testable import Padlet

@MainActor
final class PanelKeyboardTests: XCTestCase {

    /// Never on screen, so it takes no focus from the app in front, and still the key window for what is in it.
    private final class KeyWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var canBecomeKey: Bool { true }
    }

    private final class Picked: ObservableObject { @Published var zone = TrackpadZone.left }

    private struct Map: View {
        @ObservedObject var picked: Picked
        let levels = LiveStatus(source: LiveSource(level: { _ in 0.5 }, muted: { false }, problem: { nil }, launchAtLogin: { false })).levels

        var body: some View {
            TrackpadMap(model: ZoneModel(flags: FeatureFlags(), edge: EdgeSettings(), mapping: .defaults), levels: levels,
                        zone: picked.zone, fingers: 3) { picked.zone = $0 }
        }
    }

    private func wait(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func press(_ key: Int, _ code: UInt16, in window: NSWindow) throws {
        let characters = String(try XCTUnwrap(UnicodeScalar(UInt16(key))))
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            window.sendEvent(try XCTUnwrap(NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [.numericPad, .function], timestamp: 0, windowNumber: window.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)))
        }
        wait(0.05)
    }

    private func open(_ picked: Picked) -> NSWindow {
        _ = NSApplication.shared
        let window = KeyWindow(contentRect: NSRect(origin: .zero, size: PadLayout.size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Map(picked: picked))
        window.layoutIfNeeded()
        window.becomeKey()
        wait(0.3)
        return window
    }

    func testArrowKeysPickZonesAsSoonAsThePanelIsOpen() throws {
        let picked = Picked()
        let window = open(picked)
        defer { window.close() }

        try press(NSRightArrowFunctionKey, 124, in: window)
        XCTAssertEqual(picked.zone, .fingers)
        try press(NSUpArrowFunctionKey, 126, in: window)
        XCTAssertEqual(picked.zone, .top)
        try press(NSRightArrowFunctionKey, 124, in: window)
        XCTAssertEqual(picked.zone, .corners)
        try press(NSDownArrowFunctionKey, 125, in: window)
        XCTAssertEqual(picked.zone, .right)
        try press(NSRightArrowFunctionKey, 124, in: window)
        XCTAssertEqual(picked.zone, .right, "the border of the trackpad")
    }
}
