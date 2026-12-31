// UI/ZoneControls.swift
// The controls of the zone picked on the panel's trackpad. Every edge and gesture setting is in exactly one zone;
// what counts for both side edges stands under its own heading in both.

import Foundation
import SwiftUI

struct ZoneControls: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var router: PanelRouter
    let levels: EdgeLevels

    private var zone: TrackpadZone { router.zone }
    private var edgesOff: Bool { !prefs.flags.edgeControls }

    var body: some View {
        title
        switch zone {
        case .left: sideEdge($prefs.edge.leftFunction)
        case .right: sideEdge($prefs.edge.rightFunction)
        case .top: top
        case .bottom: bottom
        case .corners: corners
        case .fingers: PanelCard { families }
        }
    }

    // MARK: Title

    private var title: some View {
        let face = ZoneModel(flags: prefs.flags, edge: prefs.edge, mapping: prefs.mapping).face(zone, fingers: router.fingers)
        return HStack(spacing: Theme.Space.s) {
            Group {
                if let function = face.level {
                    LevelGlyph(function: function, levels: levels)
                } else {
                    Image(systemName: zone == .bottom ? "music.note" : face.symbols[0])
                }
            }
            .foregroundStyle(face.paint.ink)
            .frame(width: Theme.Size.titleGlyph)
            .accessibilityHidden(true)
            Text(zone.title).accessibilityAddTraits(.isHeader)
            Spacer()
            if zone == .fingers {
                Picker("Number of fingers", selection: $router.fingers) {
                    ForEach(TrackpadZone.fingerCounts, id: \.self) { Text("\($0)").tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: Theme.Size.picker)
            } else if let function = face.level {
                LevelText(function: function, levels: levels, color: face.paint.ink)
            } else {
                Text(face.isOn ? "" : "Off").foregroundStyle(Theme.secondary)
            }
        }
        .font(.title3.weight(.semibold))
        .frame(height: Theme.Size.iconButton)
        .padding(.horizontal, Theme.Space.xs)
    }

    // MARK: Side edges

    @ViewBuilder
    private func sideEdge(_ function: Binding<EdgeFunction>) -> some View {
        PanelCard {
            ChoiceRow(title: "Slides", selection: function) {
                ForEach(EdgeFunction.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            PanelRow(title: "Swap left and right") {
                Button {
                    (prefs.edge.leftFunction, prefs.edge.rightFunction) = (prefs.edge.rightFunction, prefs.edge.leftFunction)
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .controlSize(.small)
                .accessibilityLabel("Swap left and right")
            }
        }
        .disabled(edgesOff)
        PanelCaption(title: "Both edges")
        PanelCard {
            Group {
                ChoiceRow(title: "Haptic ticks", selection: $prefs.general.hapticStrength) {
                    ForEach(HapticStrength.allCases) { Text($0.title).tag($0) }
                }
                SliderRow(title: "Sensitivity", value: $prefs.edge.sensitivity, range: 0.5...4,
                          label: String(format: "%.1f×", prefs.edge.sensitivity))
                SliderRow(title: "Width", value: $prefs.edge.edgeWidth, range: 0.03...0.15,
                          label: "\(Int((prefs.edge.edgeWidth * 100).rounded()))%")
            }
            .disabled(edgesOff)
            edgeControlsSwitch
        }
    }

    private var edgeControlsSwitch: some View {
        SwitchRow(title: "All edge controls", isOn: $prefs.flags.edgeControls)
    }

    /// The way back on in the zones that are about something else: only while edge controls are off.
    @ViewBuilder
    private var edgeControlsIfOff: some View {
        if edgesOff { edgeControlsSwitch }
    }

    // MARK: Top, bottom, corners

    private var top: some View {
        PanelCard {
            edgeControlsIfOff
            Group {
                SwitchRow(title: "App switcher", isOn: $prefs.edge.topAppSwitcher)
                ChoiceRow(title: "Background", indented: true, info: AppSwitcher.backgroundNote(prefs.edge.switcherBackground),
                          selection: $prefs.edge.switcherBackground) {
                    ForEach(SwitcherBackgroundStyle.allCases) { Text($0.title).tag($0) }
                }
                .disabled(!prefs.edge.topAppSwitcher)
            }
            .disabled(edgesOff)
            families
        }
    }

    private var bottom: some View {
        PanelCard {
            edgeControlsIfOff
            Group {
                SwitchRow(title: "Media strip", isOn: $prefs.edge.mediaStrip)
                Group {
                    songRow("Swipe left", next: $prefs.edge.invertMediaSwipe)
                    songRow("Swipe right", next: Binding(get: { !prefs.edge.invertMediaSwipe },
                                                         set: { prefs.edge.invertMediaSwipe = !$0 }))
                }
                .disabled(!prefs.edge.mediaStrip)
                SwitchRow(title: "Double-tap to play or pause", isOn: $prefs.edge.mediaTap)
            }
            .disabled(edgesOff)
        }
    }

    /// The two directions are one setting: the other row always says the opposite.
    private func songRow(_ title: String, next: Binding<Bool>) -> some View {
        ChoiceRow(title: title, indented: true, selection: next) {
            Text("Previous song").tag(false)
            Text("Next song").tag(true)
        }
    }

    private var corners: some View {
        PanelCard {
            edgeControlsIfOff
            SwitchRow(title: "Double-tap top right to mute", isOn: $prefs.edge.quickMute).disabled(edgesOff)
            families
        }
    }

    // MARK: Gestures

    /// Each family of the zone: its switch, then what its gestures do while it is on.
    private var families: some View {
        ForEach(zone.families(fingers: router.fingers), id: \.self) { family in
            SwitchRow(title: family.switchTitle, isOn: Binding(
                get: { prefs.flags.isEnabled(family) },
                set: { on in Motion.perform(.layout) { prefs.flags.setEnabled(family, on) } }))
            if prefs.flags.isEnabled(family) {
                ForEach(GestureSlot.slots(in: family)) { slot in
                    ActionPickerRow(title: slot.rowTitle, action: $prefs.mapping[slot])
                }
            }
        }
    }
}

private struct LevelGlyph: View {
    let function: EdgeFunction
    @ObservedObject var levels: EdgeLevels

    var body: some View {
        Image(systemName: levels.symbol(function))
    }
}

/// The picked edge's level. Follows the levels by itself, like the strips on the trackpad.
private struct LevelText: View {
    let function: EdgeFunction
    @ObservedObject var levels: EdgeLevels
    let color: Color

    var body: some View {
        if let text = levels.text(function) {
            Text(text).monospacedDigit().foregroundStyle(color)
        } else {
            HStack(spacing: Theme.Space.xs) {
                Text("Not available here")
                InfoButton(text: function == .brightness ? "This display doesn't tell Padlet its brightness"
                                                         : "This output doesn't tell Padlet its volume")
            }
            .font(.callout)
            .foregroundStyle(Theme.secondary)
        }
    }
}

// MARK: - Words in the zones

extension GestureFamily {
    /// The family's switch inside its zone, where the zone already says where and with how many fingers.
    var switchTitle: String {
        switch self {
        case .threeFinger, .fourFinger, .fiveFinger: return "Tap and click"
        case .cornerForceClick: return "Force click"
        case .topEdge: return "Swipe"
        case .twoFingerEdgeSwipe, .threeFingerEdgeSwipe: return "Swipe in from an edge"
        }
    }
}

extension GestureSlot {
    /// `shortTitle` in sentence case and without the word its heading already says: "From left".
    var rowTitle: String {
        shortTitle.prefix(1) + shortTitle.dropFirst().lowercased().replacingOccurrences(of: " edge", with: "")
    }
}
