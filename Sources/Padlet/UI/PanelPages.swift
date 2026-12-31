// UI/PanelPages.swift
// The menu bar panel's pages behind the trackpad: Settings, App Profiles and one app's profile.
// The Settings window (UI/SettingsPages.swift) edits the same Preferences fields as stock grouped forms.

import AppShellCore
import SwiftUI
import UpdaterKit

// MARK: - Settings

struct SettingsPage: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var live: LiveStatus
    @ObservedObject var updates: Updater
    @State private var loginError: String?

    var body: some View {
        PanelCaption(title: "Sliding")
        PanelCard {
            SwitchRow(symbol: "rectangle.bottomthird.inset.filled", title: "Bottom quarter only", isOn: $prefs.edge.bottomQuarterOnly)
            SwitchRow(symbol: "option", title: "Hold Fn or ⌥ to slide", isOn: $prefs.edge.requireModifier)
            SwitchRow(symbol: "cursorarrow", title: "Freeze cursor", isOn: $prefs.edge.freezeCursor)
            SwitchRow(symbol: "dial.low", title: "Fine steps", info: "Always, not only while ⇧⌥ is held",
                      isOn: $prefs.edge.fineControlAlways)
            SliderRow(symbol: "keyboard", title: "Typing guard", info: "Edges wait this long after a key press",
                      value: $prefs.edge.typingGuardMs, range: 0...1000,
                      label: "\(Int(prefs.edge.typingGuardMs / 10) * 10) ms", wideLabel: true)
        }
        PanelCaption(title: "General")
        PanelCard {
            PanelRow(symbol: "circle.lefthalf.filled", title: "Appearance") {
                Picker("Appearance", selection: $prefs.general.appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .fixedSize()
            }
            SwitchRow(symbol: "power", title: "Open at login", isOn: Binding(
                get: { live.launchAtLogin },
                set: { on in
                    loginError = LaunchAtLogin.set(on)
                    live.refresh()
                }))
            if let loginError { ErrorRow(text: loginError) }
            PanelRow(symbol: "command", title: "On / off shortcut") {
                KeyComboRecorder(combo: $prefs.general.toggleHotKey, placeholder: "Record", requiresModifier: true)
            }
        }
        PanelCaption(title: "Updates")
        PanelCard {
            SwitchRow(symbol: "arrow.triangle.2.circlepath", title: "Check automatically", isOn: $prefs.general.autoCheckUpdates)
            SwitchRow(symbol: "square.and.arrow.down", title: "Install automatically", isOn: $prefs.general.autoInstallUpdates)
                .disabled(!prefs.general.autoCheckUpdates)
            updateRow
        }
    }

    @ViewBuilder
    private var updateRow: some View {
        let version = updates.currentVersion
        switch updates.state {
        case .idle:
            PanelRow(symbol: "checkmark.circle", title: "Version \(version)") { checkButton }
        case .upToDate:
            PanelRow(symbol: "checkmark.circle", title: "\(version), up to date") { checkButton }
        case .checking:
            PanelRow(symbol: "checkmark.circle", title: "Checking\u{2026}") { ProgressView().controlSize(.small) }
        case .available(let new):
            PanelRow(symbol: "arrow.down.circle", title: "\(new) is available") {
                Button("Update") { updates.install() }.buttonStyle(.borderedProminent).controlSize(.small)
            }
        case .downloading:
            PanelRow(symbol: "arrow.down.circle", title: "Downloading\u{2026}") { ProgressView().controlSize(.small) }
        case .installing:
            PanelRow(symbol: "arrow.down.circle", title: "Installing\u{2026}") { ProgressView().controlSize(.small) }
        case .failed(let message):
            PanelRow(symbol: "exclamationmark.triangle", title: "Update failed") { checkButton }
            ErrorRow(text: message)
        }
    }

    private var checkButton: some View {
        Button("Check Now") { updates.check(userInitiated: true) }.controlSize(.small)
    }
}

/// What went wrong, in full, under the row it belongs to.
private struct ErrorRow: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(Theme.warning)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, Theme.Space.s)
            .rowFrame()
    }
}

// MARK: - Profiles

struct ProfilesPage: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject private var tracker = FrontmostAppTracker.shared

    var body: some View {
        PanelCard {
            if prefs.profiles.isEmpty {
                PanelRow(symbol: "square.stack.3d.up", title: "No app profiles yet") {}
            }
            ForEach($prefs.profiles) { $profile in
                ProfileRow(profile: $profile) { PanelRouter.shared.go(.profile(profile.id)) }
            }
        }
        HStack(spacing: Theme.Space.s) {
            if let app = tracker.lastExternalApp, !prefs.profiles.contains(where: { $0.bundleID == app.bundleID }) {
                Button { add(app) } label: { Label("Add \(app.name)", systemImage: "plus").lineLimit(1) }
            }
            Button { chooseApp(add) } label: { Label("Choose App\u{2026}", systemImage: "folder") }
        }
        .padding(.top, Theme.Space.xs)
    }

    private func add(_ app: AppInfo) {
        if let existing = prefs.profiles.first(where: { $0.bundleID == app.bundleID }) {
            PanelRouter.shared.go(.profile(existing.id))
            return
        }
        let profile = AppProfile(bundleID: app.bundleID, name: app.name)
        prefs.profiles.append(profile)
        PanelRouter.shared.go(.profile(profile.id))
    }
}

private struct ProfileRow: View {
    @Binding var profile: AppProfile
    let open: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Button(action: open) {
                HStack(spacing: Theme.Space.s) {
                    Image(nsImage: AppInfo(bundleID: profile.bundleID).icon)
                        .resizable()
                        .frame(width: Theme.Size.appIcon, height: Theme.Size.appIcon)
                        .accessibilityHidden(true)
                    Text(profile.name).lineLimit(1)
                    Spacer(minLength: Theme.Space.s)
                    Text(changes)
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                    Image(systemName: "chevron.right")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Theme.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            SwitchToggle("\(profile.name) profile", isOn: $profile.enabled)
        }
        .padding(.vertical, Theme.Space.xs)
        .rowFrame()
    }

    private var changes: String {
        let n = profile.overrides.count
        return n == 0 ? "No changes" : "\(n) gesture\(n == 1 ? "" : "s")"
    }
}

struct ProfileDetailPage: View {
    @ObservedObject var prefs: Preferences
    let profileID: UUID

    var body: some View {
        if let index = prefs.profiles.firstIndex(where: { $0.id == profileID }) {
            let profile = prefs.profiles[index], count = profile.overrides.count
            ForEach(GestureFamily.allCases, id: \.self) { family in
                PanelCaption(title: Theme.title(for: family), note: prefs.flags.isEnabled(family) ? nil : "Off")
                PanelCard {
                    ForEach(GestureSlot.slots(in: family)) { slot in
                        OverridePickerRow(title: slot.rowTitle, defaultAction: prefs.mapping[slot],
                                          override: $prefs.profiles[index][slot])
                    }
                }
            }
            HStack {
                Button("Reset All") { prefs.profiles[index].overrides = [:] }
                    .disabled(profile.overrides.isEmpty)
                Spacer()
                // A second step inside the menu instead of an alert, which would close the popover.
                Menu("Remove\u{2026}") {
                    Button(count == 0 ? "Remove Profile" : "Remove Profile and Its \(count) Change\(count == 1 ? "" : "s")",
                           role: .destructive) {
                        prefs.profiles.remove(at: index)
                        PanelRouter.shared.go(.profiles)
                    }
                }
                .fixedSize()
            }
            .padding(.top, Theme.Space.xs)
        } else {
            Color.clear.frame(height: 1).onAppear { PanelRouter.shared.go(.profiles) }
        }
    }
}
