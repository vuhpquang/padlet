// UI/PanelControls.swift
// The rows the menu bar panel and the quick menu are made of: cards with a hairline between rows, an icon and a title
// on the left, a system control on the right, nothing explained underneath (DESIGN.md §5).

import SwiftUI

// MARK: - Cards

struct PanelCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        // Every row draws a line at its top; the first one's falls outside the card.
        VStack(spacing: 0, content: content)
            .padding(.top, -1)
            .background(Theme.card)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.line))
    }
}

/// The small heading over a card.
struct PanelCaption: View {
    let title: String
    var note: String?

    var body: some View {
        HStack {
            Text(title).accessibilityAddTraits(.isHeader)
            Spacer()
            if let note { Text(note) }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, Theme.Space.xs)
        .padding(.top, Theme.Space.xs)
        .padding(.bottom, -Theme.Space.xs)
    }
}

// MARK: - Rows

struct PanelRow<Control: View>: View {
    var symbol: String?
    let title: String
    /// Set in, under the row that switches it.
    var indented = false
    /// One sentence behind an (i), only where the title can't say it.
    var info: String?
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            if let symbol { RowGlyph(symbol: symbol) }
            RowTitle(title)
            if let info { InfoButton(text: info) }
            Spacer(minLength: 0)
            control()
        }
        .padding(.leading, indented ? Theme.Space.m : 0)
        .rowFrame()
    }
}

/// A row's title, dimmed with its control.
struct RowTitle: View {
    let title: String
    var quiet = false
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, quiet: Bool = false) {
        self.title = title
        self.quiet = quiet
    }

    var body: some View {
        Text(title)
            .lineLimit(1)
            .foregroundStyle(!isEnabled ? Theme.disabled : quiet ? Theme.secondary : .primary)
    }
}

extension View {
    /// A row's height, side padding and the hairline above it.
    func rowFrame() -> some View {
        frame(maxWidth: .infinity, minHeight: Theme.Size.row, alignment: .leading)
            .padding(.horizontal, Theme.Space.m)
            .overlay(alignment: .top) { Theme.line.frame(height: 1).padding(.horizontal, Theme.Space.m) }
    }
}

struct RowGlyph: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .foregroundStyle(Theme.secondary)
            .frame(width: Theme.Size.glyph)
            .accessibilityHidden(true)
    }
}

struct InfoButton: View {
    let text: String

    var body: some View {
        Image(systemName: "info.circle")
            .foregroundStyle(Theme.secondary)
            .help(text)
            .accessibilityLabel(text)
    }
}

struct SwitchRow: View {
    var symbol: String?
    let title: String
    var indented = false
    var info: String?
    @Binding var isOn: Bool

    var body: some View {
        PanelRow(symbol: symbol, title: title, indented: indented, info: info) { SwitchToggle(title, isOn: $isOn) }
            .accessibilityElement(children: .contain)
    }
}

struct SwitchToggle: View {
    let title: String
    @Binding var isOn: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        Toggle(title, isOn: $isOn)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
    }
}

/// A row with a system pop-up menu as wide as its longest choice.
struct ChoiceRow<Value: Hashable, Choices: View>: View {
    var symbol: String?
    let title: String
    var indented = false
    var info: String?
    @Binding var selection: Value
    @ViewBuilder let choices: () -> Choices

    var body: some View {
        PanelRow(symbol: symbol, title: title, indented: indented, info: info) {
            Picker(title, selection: $selection, content: choices)
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()
        }
    }
}

struct SliderRow: View {
    var symbol: String?
    let title: String
    var info: String?
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String
    /// For a label that needs more room; the slider gives it up.
    var wideLabel = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        PanelRow(symbol: symbol, title: title, info: info) {
            Slider(value: $value, in: range)
                .controlSize(.small)
                .frame(width: wideLabel ? Theme.Size.shortSlider : Theme.Size.slider)
                .accessibilityLabel(title)
                .accessibilityValue(label)
            Text(label)
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(isEnabled ? Theme.secondary : Theme.disabled)
                .frame(width: wideLabel ? Theme.Size.wideLabel : Theme.Size.label, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }
}

/// Something that needs the user: a missing permission, an update.
struct PanelNotice<Action: View>: View {
    let symbol: String
    let color: Color
    let title: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        PanelCard {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: symbol)
                    .foregroundStyle(color)
                    .frame(width: Theme.Size.glyph)
                    .accessibilityHidden(true)
                Text(title).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Space.s)
                action().controlSize(.small)
            }
            .padding(.vertical, Theme.Space.xs)
            .rowFrame()
        }
    }
}

struct IconButton: View {
    let symbol: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { IconButtonFace(symbol: symbol) }
            .buttonStyle(.plain)
            .help(title)
            .accessibilityLabel(title)
    }
}

/// The face of a header or footer button: a glyph with room to hit it, lit under the pointer.
struct IconButtonFace: View {
    let symbol: String
    @State private var hovered = false

    var body: some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(Theme.secondary)
            .frame(width: Theme.Size.iconButton, height: Theme.Size.iconButton)
            .hoverWell(hovered)
            .onHover { hovered = $0 }
    }
}

extension View {
    func hoverWell(_ hovered: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
        return background(shape.fill(Theme.Paint.off.tint).opacity(hovered ? 1 : 0)).contentShape(shape)
    }
}
