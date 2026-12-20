import XCTest
@testable import Padlet

final class UsageTests: XCTestCase {

    /// Pulse / TelemetryKit only accept `^[a-z][a-z0-9_]{1,47}$` for names and string ids we group by.
    private func assertValidID(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNotNil(id.range(of: "^[a-z][a-z0-9_]{1,47}$", options: .regularExpression),
                        "invalid feature id \(id)", file: file, line: line)
    }

    func testSnakeCase() {
        XCTAssertEqual(Usage.snakeCase("threeFingerTap"), "three_finger_tap")
        XCTAssertEqual(Usage.snakeCase("volume"), "volume")
        XCTAssertEqual(Usage.snakeCase("keyboardBacklight"), "keyboard_backlight")
    }

    func testGestureAndEdgeIDs() {
        XCTAssertEqual(Usage.gestureID(.threeFingerTap), "gesture_three_finger_tap")
        XCTAssertEqual(Usage.gestureID(.topEdgeSwipeLeft), "gesture_top_edge_swipe_left")
        XCTAssertEqual(Usage.edgeID(.volume), "edge_volume")
        XCTAssertEqual(Usage.edgeID(.keyboardBacklight), "edge_keyboard_backlight")
        GestureSlot.allCases.forEach { assertValidID(Usage.gestureID($0)) }
        EdgeFunction.allCases.forEach { assertValidID(Usage.edgeID($0)) }
    }

    func testActionKindNeverCarriesUserContent() {
        XCTAssertEqual(Usage.actionKind(.builtin(.missionControl)), "mission_control")
        XCTAssertEqual(Usage.actionKind(.keystroke(key: "t", modifiers: [.command])), "keystroke")
        XCTAssertEqual(Usage.actionKind(.openApp(bundleID: "com.apple.Safari")), "open_app")
        XCTAssertEqual(Usage.actionKind(.runShortcut(name: "Secret")), "run_shortcut")
        XCTAssertEqual(Usage.actionKind(.openURL(url: "https://example.com")), "open_url")
        XCTAssertEqual(Usage.actionKind(.pasteText(text: "hello")), "paste_text")
        XCTAssertEqual(Usage.actionKind(.runCommand(command: "rm -rf ~")), "run_command")
        BuiltinAction.allCases.forEach { assertValidID(Usage.actionKind(.builtin($0))) }
    }

    func testThrottleAllowsOncePerIntervalPerID() {
        var throttle = FeatureThrottle(interval: 600)
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(throttle.allow("edge_volume", now: t0))
        XCTAssertFalse(throttle.allow("edge_volume", now: t0.addingTimeInterval(1)))
        XCTAssertFalse(throttle.allow("edge_volume", now: t0.addingTimeInterval(599)))
        XCTAssertTrue(throttle.allow("edge_brightness", now: t0.addingTimeInterval(1)))   // per id
        XCTAssertTrue(throttle.allow("edge_volume", now: t0.addingTimeInterval(600)))
        XCTAssertFalse(throttle.allow("edge_volume", now: t0.addingTimeInterval(700)))
    }
}
