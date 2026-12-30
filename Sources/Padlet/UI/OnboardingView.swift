// UI/OnboardingView.swift
// First-launch welcome, one press of Next at a time (`WelcomeGuide`): 1–4) what Padlet does, on one trackpad
// (`WelcomeFilm`, shown by `WelcomeStage`), each with Replay  5) Accessibility permission (watched live, advances
// by itself once granted)  6) try an edge slide, with a live readout.

import AppKit
import Combine
import SwiftUI

// MARK: - Window

final class OnboardingWindowController: NSObject, NSWindowDelegate {

    private var window: NSWindow?
    private let onFinish: () -> Void

    init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
    }

    func show() {
        if window == nil { window = makeWindow() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func makeWindow(guide: WelcomeGuide = WelcomeGuide()) -> NSWindow {
        let view = OnboardingView(finish: { [weak self] in self?.close() }, guide: guide)
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 470),
                         styleMask: [.titled, .closable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        // Up to the top edge, under the title bar: by default the page starts below it, which makes the window
        // 28 pt taller than its content and cuts the close-ups off at the top.
        let hosting = NSHostingView(rootView: view.ignoresSafeArea())
        hosting.sizingOptions = []
        w.contentView = hosting
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        return w
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        onFinish()
    }
}

// MARK: - View

struct OnboardingView: View {
    let finish: () -> Void
    @State var guide = WelcomeGuide()

    @ObservedObject private var motion = Motion.shared

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let step = guide.page.scene {
                    // One view for all its steps: the trackpad goes on from one to the next.
                    WelcomeStage(film: guide.film, onVisible: begin)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(WelcomeStage.description(of: step))
                        .accessibilityAddTraits(.isImage)
                } else if guide.page == .permission {
                    PermissionStep(onGranted: { if guide.page == .permission { next() } })
                } else {
                    TryItStep()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .motionPageTransition()

            HStack(spacing: 10) {
                if guide.page != .welcome {
                    Button("Back") { change { $0.back(at: $1, reduced: $2) } }
                        .buttonStyle(.borderless)
                        .keyboardShortcut("[")
                }
                Spacer()
                if guide.canReplay {
                    Button { guide.replay(at: CACurrentMediaTime(), reduced: motion.isReduced) } label: {
                        Label("Replay", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .keyboardShortcut("r")
                }
                Button(guide.isLast ? "Done" : "Next") { if guide.isLast { finish() } else { next() } }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .overlay(dots)
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
        }
        .frame(width: 560, height: 470)
        .tint(Theme.accent)
        .background(
            LinearGradient(colors: [Theme.accent.opacity(0.10), Color.clear],
                           startPoint: .top, endPoint: .center)
        )
        .onChange(of: motion.isReduced) { guide.settle(at: CACurrentMediaTime(), reduced: $0) }
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(WelcomeGuide.Page.allCases, id: \.self) { page in
                Capsule()
                    .fill(page == guide.page ? Theme.accent : Color.primary.opacity(0.15))
                    .frame(width: page == guide.page ? 18 : 7, height: 7)
            }
        }
        .motionStillWhenReduced()   // they stretch and shift
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(guide.page.rawValue + 1) of \(WelcomeGuide.Page.allCases.count)")
        .accessibilityAddTraits(.isStaticText)
    }

    private func begin() { guide.begin(at: CACurrentMediaTime(), reduced: motion.isReduced) }

    private func next() { change { $0.next(at: $1, reduced: $2) } }

    private func change(_ action: (inout WelcomeGuide, TimeInterval, Bool) -> Void) {
        Motion.perform(.page) { action(&guide, CACurrentMediaTime(), motion.isReduced) }
    }
}

// MARK: - Permission

private struct PermissionStep: View {
    let onGranted: () -> Void
    @State private var granted = PermissionsManager.isAccessibilityGranted()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(granted ? Color.green.opacity(0.15) : Theme.accent.opacity(0.13))
                    .frame(width: 96, height: 96)
                Image(systemName: granted ? "checkmark.shield.fill" : "hand.raised.square.on.square.fill")
                    .font(.system(size: 42))
                    .foregroundColor(granted ? .green : Theme.accent)
            }
            .padding(.top, 34)

            VStack(spacing: 8) {
                Text(granted ? "You're all set" : "Allow Padlet to use your trackpad")
                    .font(.system(size: 22, weight: .bold))
                Text(granted
                     ? "Accessibility access is on. Padlet is listening for gestures."
                     : "Padlet needs Accessibility access to read gestures and to send clicks, shortcuts and media keys. It never sees your screen or what you type.")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !granted {
                VStack(alignment: .leading, spacing: 8) {
                    StepLine(n: 1, text: "Click **Open System Settings**")
                    StepLine(n: 2, text: "Turn on **Padlet** under Accessibility")
                    StepLine(n: 3, text: "Come back — this page updates by itself")
                }
                .padding(.top, 4)

                Button {
                    PermissionsManager().requestAccessibilityPermission()
                    openAccessibilitySettings()
                } label: {
                    Label("Open System Settings", systemImage: "gearshape")
                }
                .controlSize(.large)
            }
            Spacer()
        }
        .padding(.horizontal, 28)
        .onReceive(timer) { _ in
            let now = PermissionsManager.isAccessibilityGranted()
            if now && !granted {
                Motion.perform(.feedback) { granted = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: onGranted)
            }
        }
    }
}

private struct StepLine: View {
    let n: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: 10) {
            Text("\(n)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.accent))
            Text(text).font(.system(size: 13))
        }
    }
}

// MARK: - Try it

private final class EdgeActivityWatcher: ObservableObject {
    @Published var lastFunction: EdgeFunction?
    @Published var lastValue: Float?
    private var cancellable: AnyCancellable?

    init() {
        cancellable = NotificationCenter.default.publisher(for: .padletEdgeActivity)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                self?.lastFunction = note.userInfo?["function"] as? EdgeFunction
                self?.lastValue = note.userInfo?["value"] as? Float
            }
    }
}

private struct TryItStep: View {
    @ObservedObject private var prefs = Preferences.shared
    @StateObject private var watcher = EdgeActivityWatcher()

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text("Try it")
                    .font(.system(size: 26, weight: .bold))
                Text("Slide one finger up or down along the \(edgeHint).")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                if prefs.edge.requireModifier {
                    Label("Hold Fn or ⌥ while you slide — you turned that on", systemImage: "option")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.orange)
                }
            }
            .padding(.top, 30)

            TrackpadIllustration(left: prefs.edge.leftFunction, right: prefs.edge.rightFunction,
                                 active: watcher.lastFunction)
                .frame(width: 300, height: 190)

            Group {
                if let f = watcher.lastFunction {
                    Label(feedback(f), systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green)
                } else {
                    Label("Waiting for your first slide\u{2026}", systemImage: "hand.point.up.left")
                        .foregroundColor(.secondary)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .motion(.feedback, value: watcher.lastFunction)

            Text("Everything lives in the menu bar.")
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var edgeHint: String {
        let l = prefs.edge.leftFunction, r = prefs.edge.rightFunction
        switch (l == .off, r == .off) {
        case (false, false): return "right edge (\(r.title.lowercased())) or left edge (\(l.title.lowercased()))"
        case (true, false): return "right edge (\(r.title.lowercased()))"
        case (false, true): return "left edge (\(l.title.lowercased()))"
        case (true, true): return "trackpad edge (turn an edge on in the menu bar panel first)"
        }
    }

    private func feedback(_ f: EdgeFunction) -> String {
        if let v = watcher.lastValue { return "Nice! \(f.title) \(Int((v * 100).rounded()))%" }
        return "Nice! \(f.title) changed"
    }
}

/// A trackpad drawing with a fingertip gliding up and down each active edge. With Reduce Motion the
/// fingertip stands still at the end of its slide, with the path behind it as fading prints.
struct TrackpadIllustration: View {
    let left: EdgeFunction
    let right: EdgeFunction
    var active: EdgeFunction?

    @ObservedObject private var motion = Motion.shared

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.padFill)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.padLine, lineWidth: 1)

                strip(left, x: 14, h: h)
                strip(right, x: w - 14, h: h)

                if left != .off { finger(x: 14, h: h, startsUp: true) }
                if right != .off { finger(x: w - 14, h: h, startsUp: false) }

                // The other places the guide named, quieter: app switcher, songs, mute
                Group {
                    Capsule().fill(Theme.switchApps)
                        .frame(width: w * 0.45, height: 5)
                        .position(x: w / 2, y: 10)
                    Capsule().fill(Theme.skipSongs)
                        .frame(width: w * 0.45, height: 5)
                        .position(x: w / 2, y: h - 10)
                    Circle().strokeBorder(Theme.mute, lineWidth: 2)
                        .frame(width: 14, height: 14)
                        .position(x: w - 22, y: 20)
                }
                .opacity(0.4)
            }
        }
    }

    private func strip(_ f: EdgeFunction, x: CGFloat, h: CGFloat) -> some View {
        let color = Theme.color(for: f)
        let lit = active == f
        return Capsule()
            .fill(f == .off ? Color.primary.opacity(0.08) : color.opacity(lit ? 0.95 : 0.55))
            .frame(width: 6, height: h - 50)
            .shadow(color: lit ? color : .clear, radius: 8)
            .position(x: x, y: h / 2)
            .overlay(
                Image(systemName: f.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(f == .off ? .secondary : color)
                    .position(x: x < 50 ? x + 22 : x - 22, y: h / 2)
            )
    }

    /// Two views, not one with a flag: leaving the gliding one ends its endless animation.
    @ViewBuilder
    private func finger(x: CGFloat, h: CGFloat, startsUp: Bool) -> some View {
        let from = startsUp ? 40 : h - 40, to = startsUp ? h - 40 : 40
        if motion.isReduced {
            ForEach(0..<4) { i in
                let t = CGFloat(i) / 3
                Fingertip().opacity(0.25 + 0.75 * t).position(x: x, y: from + (to - from) * t)
            }
        } else {
            GlidingFingertip(x: x, from: from, to: to)
        }
    }
}

private struct GlidingFingertip: View {
    let x: CGFloat
    let from: CGFloat
    let to: CGFloat
    @State private var arrived = false

    var body: some View {
        Fingertip()
            .position(x: x, y: arrived ? to : from)
            .onAppear { Motion.perform(.demo) { arrived = true } }
    }
}

private struct Fingertip: View {
    var body: some View {
        Circle()
            .fill(Theme.fingertip)
            .overlay(Circle().strokeBorder(Theme.fingertipLine, lineWidth: 1))
            .frame(width: 22, height: 22)
    }
}
