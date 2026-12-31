// UI/PanelView.swift
// The menu bar panel (popover): header, page, footer.
//   main        — the trackpad (UI/TrackpadMap.swift) and the controls of the zone picked on it (UI/ZoneControls.swift)
//   settings    — set-once options, appearance, login, updates
//   profiles    — per-app gesture overrides
//   profile(id) — one app's overrides                         (these three: UI/PanelPages.swift)
// Everything writes straight to Preferences.shared (persisted + applied immediately).

import AppKit
import AppShellCore
import AboutKit
import SwiftUI
import UpdaterKit

struct PanelView: View {
    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var router = PanelRouter.shared
    @ObservedObject private var updates: Updater
    @StateObject private var live: LiveStatus
    private let maxHeight: CGFloat?

    /// `maxHeight` is the whole panel's; nil = what fits on the screen.
    init(updates: Updater? = nil, source: LiveSource = .mac, maxHeight: CGFloat? = nil) {
        self.updates = updates ?? MainActor.assumeIsolated { .shared }
        _live = StateObject(wrappedValue: LiveStatus(source: source))
        self.maxHeight = maxHeight
    }

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            header
            if router.page == .main { mainTop }
            scrolling {
                switch router.page {
                case .main: ZoneControls(prefs: prefs, router: router, levels: live.levels).disabled(!prefs.flags.masterEnabled)
                case .settings: SettingsPage(prefs: prefs, live: live, updates: updates)
                case .profiles: ProfilesPage(prefs: prefs)
                case .profile(let id): ProfileDetailPage(prefs: prefs, profileID: id)
                }
            }
            footer
        }
        .padding(.vertical, Theme.Space.m)
        .frame(width: Theme.panelWidth)
        .background(Theme.panel.padding(-Self.arrow))
        .tint(Theme.accent)
        .onAppear { live.start() }
        .onDisappear { live.stop() }
    }

    /// The part that scrolls when the panel would be taller than the screen; as tall as its content otherwise.
    private func scrolling<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let screen = maxHeight ?? (NSScreen.main?.visibleFrame.height ?? 800) - Self.screenMargin
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: Theme.Space.s, content: content)
                .padding(.horizontal, Theme.Space.edge)
                .frame(width: Theme.panelWidth, alignment: .leading)
        }
        .frame(maxHeight: max(screen - (router.page == .main ? mainChrome : Self.pageChrome), 160))
        .fixedSize(horizontal: false, vertical: true)
    }

    /// How far the background reaches out of the panel, to colour the popover's arrow too.
    private static let arrow: CGFloat = 24
    /// Everything that never scrolls, and the room left under the popover.
    private static let pageChrome: CGFloat = 112, screenMargin: CGFloat = 32
    private var mainChrome: CGFloat {
        let notices = (live.problem == nil ? 0 : 1) + (UpdateNotice.shows(updates.state) ? 1 : 0)
        return 320 + CGFloat(notices) * (Theme.Size.row + Theme.Space.m)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Theme.Space.s) {
            if router.page == .main {
                Image(nsImage: padletIcon)
                    .resizable()
                    .frame(width: Theme.Size.appIcon, height: Theme.Size.appIcon)
                    .accessibilityHidden(true)
                Text("Padlet").font(.title3.weight(.semibold))
                Spacer()
                SwitchToggle("Padlet", isOn: $prefs.flags.masterEnabled)
                    .help("Turn every gesture on or off")
            } else {
                IconButton(symbol: "chevron.left", title: "Back") { router.back() }
                    .keyboardShortcut(.cancelAction)
                    .padding(.leading, -Theme.Space.s)
                pageTitle
            }
        }
        .frame(height: Theme.Size.iconButton)
        .padding(.horizontal, Theme.Space.edge)
    }

    @ViewBuilder
    private var pageTitle: some View {
        switch router.page {
        case .main:
            EmptyView()
        case .settings:
            Text("Settings").font(.title3.weight(.semibold))
            Spacer()
        case .profiles:
            Text("App Profiles").font(.title3.weight(.semibold))
            InfoButton(text: "Gestures can do something else while a specific app is in front")
            Spacer()
            SwitchToggle("App Profiles", isOn: $prefs.flags.appProfiles)
        case .profile(let id):
            if let index = prefs.profiles.firstIndex(where: { $0.id == id }) {
                Image(nsImage: AppInfo(bundleID: prefs.profiles[index].bundleID).icon)
                    .resizable()
                    .frame(width: Theme.Size.appIcon, height: Theme.Size.appIcon)
                    .accessibilityHidden(true)
                Text(prefs.profiles[index].name)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .help(prefs.profiles[index].bundleID)
                Spacer()
                SwitchToggle("\(prefs.profiles[index].name) profile", isOn: $prefs.profiles[index].enabled)
            }
        }
    }

    // MARK: Main page, above the controls

    private var mainTop: some View {
        VStack(spacing: Theme.Space.m) {
            if let problem = live.problem { ProblemNotice(problem: problem) }
            UpdateNotice(updates: updates)
            TrackpadMap(model: ZoneModel(flags: prefs.flags, edge: prefs.edge, mapping: prefs.mapping), levels: live.levels,
                        zone: router.zone, fingers: router.fingers) { router.pick($0) }
        }
        .padding(.horizontal, Theme.Space.edge)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: Theme.Space.xs) {
            if router.page == .main {
                ProfilesButton(count: prefs.profiles.count, on: prefs.flags.appProfiles) { router.go(.profiles) }
                    .padding(.leading, -Theme.Space.s)
            } else {
                Text("Padlet \(updates.currentVersion)").font(.callout).foregroundStyle(Theme.secondary)
            }
            Spacer()
            Group {
                if router.page == .main { IconButton(symbol: "gearshape", title: "Settings") { router.go(.settings) } }
                MoreMenu()
                IconButton(symbol: "power", title: "Quit Padlet") { NSApp.terminate(nil) }
            }
        }
        .frame(height: Theme.Size.iconButton)
        .padding(.leading, Theme.Space.edge)
        .padding(.trailing, Theme.Space.edge - Theme.Space.xs)
    }
}

extension Notification.Name {
    static let padletShowWelcome = Notification.Name("Padlet.showWelcome")
    static let padletShowSettingsWindow = Notification.Name("Padlet.showSettingsWindow")
    static let padletShowAbout = Notification.Name("Padlet.showAbout")
}

// MARK: - Notices

private struct ProblemNotice: View {
    let problem: PanelProblem

    var body: some View {
        switch problem {
        case .accessibility:
            PanelNotice(symbol: "exclamationmark.triangle.fill", color: Theme.warning, title: "Accessibility access needed") {
                Button("Allow\u{2026}") { openAccessibilitySettings() }
            }
        case .unsupported:
            PanelNotice(symbol: "exclamationmark.triangle.fill", color: Theme.warning,
                        title: "This macOS isn't supported") {
                Button("Check for Updates") { AppWindows.shared.checkForUpdates() }
            }
        case .noTrackpad:
            PanelNotice(symbol: "exclamationmark.triangle.fill", color: Theme.warning, title: "No trackpad found") {
                Button("Look Again") { GestureCoordinator.shared.restart() }
            }
        }
    }
}

/// An update from "available" until Padlet relaunches.
private struct UpdateNotice: View {
    @ObservedObject var updates: Updater

    static func shows(_ state: Updater.State) -> Bool {
        switch state {
        case .available, .downloading, .installing: return true
        default: return false
        }
    }

    var body: some View {
        switch updates.state {
        case .available(let version):
            notice("Padlet \(version) is available") { Button("Update") { updates.install() }.buttonStyle(.borderedProminent) }
        case .downloading:
            notice("Downloading the update\u{2026}") { ProgressView() }
        case .installing:
            notice("Installing, Padlet will relaunch") { ProgressView() }
        default:
            EmptyView()
        }
    }

    private func notice<Action: View>(_ title: String, @ViewBuilder _ action: @escaping () -> Action) -> some View {
        PanelNotice(symbol: "arrow.down.circle.fill", color: Theme.ink, title: title, action: action)
    }
}

// MARK: - Footer pieces

private struct ProfilesButton: View {
    let count: Int
    let on: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.s) {
                RowGlyph(symbol: "square.stack.3d.up")
                Text("App Profiles").fontWeight(.medium)
                Text(on ? "\(count)" : "Off")
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, Theme.Space.s)
            .frame(height: Theme.Size.iconButton)
            .hoverWell(hovered)
            .onHover { hovered = $0 }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("App Profiles")
        .accessibilityValue(on ? "\(count)" : "Off")
    }
}

private struct MoreMenu: View {
    var body: some View {
        Menu {
            Button("Settings Window\u{2026}") { NotificationCenter.default.post(name: .padletShowSettingsWindow, object: nil) }
            Button("About Padlet") { NotificationCenter.default.post(name: .padletShowAbout, object: nil) }
            Button("Check for Updates\u{2026}") { AppWindows.shared.checkForUpdates() }
            if let title = WhatsNewTracker.shared.menuTitle {
                Button(title) { AppWindows.shared.showWhatsNew() }
            }
            Button("Welcome Guide\u{2026}") { NotificationCenter.default.post(name: .padletShowWelcome, object: nil) }
            Button("Accessibility Settings\u{2026}") { openAccessibilitySettings() }
            Divider()
            Button("Padlet on GitHub") { NSWorkspace.shared.open(AppIdentity.padlet.repoURL) }
        } label: {
            IconButtonFace(symbol: "ellipsis")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
        .accessibilityLabel("More")
    }
}
