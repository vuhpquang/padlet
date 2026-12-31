// UI/QuickMenuView.swift
// The top of the right-click menu: the master switch, then one switch per gesture family, to flip things without
// opening the panel. Same rows and tokens as the panel, set tighter. Hosted in an NSMenuItem.

import SwiftUI

struct QuickMenuView: View {
    @ObservedObject private var prefs = Preferences.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                Image(nsImage: padletIcon)
                    .resizable()
                    .frame(width: Theme.Size.appIcon, height: Theme.Size.appIcon)
                    .accessibilityHidden(true)
                Text("Padlet").font(.title3.weight(.semibold))
                Spacer()
                SwitchToggle("Padlet", isOn: $prefs.flags.masterEnabled)
            }
            .padding(.bottom, Theme.Space.s)

            Group {
                QuickToggle(symbol: "rectangle.portrait.lefthalf.inset.filled", title: "Edge Controls", isOn: $prefs.flags.edgeControls)
                ForEach(GestureFamily.allCases, id: \.self) { family in
                    QuickToggle(symbol: Theme.symbol(for: family), title: Theme.title(for: family), isOn: Binding(
                        get: { prefs.flags.isEnabled(family) }, set: { prefs.flags.setEnabled(family, $0) }))
                }
                QuickToggle(symbol: "square.stack.3d.up.fill", title: "App Profiles", isOn: $prefs.flags.appProfiles)
            }
            .disabled(!prefs.flags.masterEnabled)
        }
        .padding(.horizontal, Theme.Space.edge)
        .padding(.top, Theme.Space.s)
        .padding(.bottom, Theme.Space.xs)
        .frame(width: Theme.quickMenuWidth)
        .tint(Theme.accent)
    }
}

private struct QuickToggle: View {
    let symbol: String
    let title: String
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: symbol)
                .foregroundStyle(!isEnabled ? Theme.disabled : isOn ? Theme.ink : Theme.secondary)
                .frame(width: Theme.Size.appIcon)
                .accessibilityHidden(true)
            RowTitle(title)
            Spacer()
            SwitchToggle(title, isOn: $isOn)
        }
        .frame(height: Theme.Size.quickRow)
        .contentShape(Rectangle())
        .onTapGesture { if isEnabled { isOn.toggle() } }
    }
}
