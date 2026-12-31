// UI/Components.swift
// The app icon, the action pickers with their extra input, and app lookup. Tokens are in UI/Theme.swift,
// the panel's rows in UI/PanelControls.swift.

import AppKit
import SwiftUI

// MARK: - App icon

/// The app icon, or a drawn stand-in when running unbundled (swift run / tests).
var padletIcon: NSImage {
    if Bundle.main.bundleURL.pathExtension == "app" { return NSApp.applicationIconImage }
    let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
        let body = NSBezierPath(roundedRect: rect.insetBy(dx: 4, dy: 4), xRadius: 14, yRadius: 14)
        NSGradient(colors: [NSColor(srgbRed: 0.42, green: 0.42, blue: 1, alpha: 1),
                            NSColor(srgbRed: 0.11, green: 0.10, blue: 0.37, alpha: 1)])?.draw(in: body, angle: -90)
        MenuBarIcon.image(enabled: true).tinted(.white).draw(in: rect.insetBy(dx: 14, dy: 16))
        return true
    }
    return image
}

extension NSImage {
    func tinted(_ color: NSColor) -> NSImage {
        let copy = NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        return copy
    }
}

// MARK: - Action pickers

/// The picker's rows: None, built-ins grouped by category, then the custom actions.
struct ActionMenuItems: View {
    var body: some View {
        Text("None").tag(GestureAction.none)
        ForEach(BuiltinAction.Group.allCases, id: \.self) { group in
            Section(group.rawValue) {
                ForEach(BuiltinAction.cases(in: group), id: \.self) { builtin in
                    Text(builtin.title).tag(GestureAction.builtin(builtin))
                }
            }
        }
        Section("Custom") {
            ForEach(GestureAction.customCases, id: \.self) { Text($0.displayName).tag($0) }
        }
    }
}

/// A gesture and what it does; extra input (key / app / shortcut) appears below, in the same row.
struct ActionPickerRow: View {
    let title: String
    @Binding var action: GestureAction

    var body: some View {
        ActionRowFrame(title: title) {
            Picker(title, selection: Binding(
                get: { action.pickerValue },
                set: { action = action.replacing(withPicked: $0) })) {
                ActionMenuItems()
            }
        } detail: {
            if action.hasDetailField { ActionDetailField(action: $action) }
        }
    }
}

/// Picker that can also say "use the default" (for app profiles).
struct OverridePickerRow: View {
    let title: String
    let defaultAction: GestureAction
    @Binding var override: GestureAction?

    var body: some View {
        ActionRowFrame(title: title, quiet: override == nil) {
            Picker(title, selection: Binding<GestureAction>(
                get: { override?.pickerValue ?? Self.useDefault },
                set: { picked in
                    guard picked != Self.useDefault else { override = nil; return }
                    override = (override ?? picked).replacing(withPicked: picked)
                })) {
                Text("Default (\(defaultAction.summary))").tag(Self.useDefault)
                Divider()
                ActionMenuItems()
            }
        } detail: {
            if let override, override.hasDetailField {
                ActionDetailField(action: Binding(get: { self.override ?? .none }, set: { self.override = $0 }))
            }
        }
    }

    /// Sentinel tag for "use the default" (an empty shortcut name never reaches storage).
    private static let useDefault = GestureAction.runShortcut(name: "\u{0}default")
}

private struct ActionRowFrame<Choice: View, Detail: View>: View {
    let title: String
    var quiet = false
    @ViewBuilder let choice: () -> Choice
    @ViewBuilder let detail: () -> Detail

    var body: some View {
        VStack(alignment: .trailing, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                RowTitle(title, quiet: quiet)
                Spacer(minLength: Theme.Space.s)
                choice()
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: Theme.Size.picker)
            }
            detail()
        }
        .padding(.leading, Theme.Space.m)
        .padding(.vertical, Theme.Space.s)
        .rowFrame()
    }
}

/// The extra input for Keyboard Shortcut…, Open App… and Run Shortcut… actions.
struct ActionDetailField: View {
    @Binding var action: GestureAction

    var body: some View {
        switch action {
        case .keystroke:
            ShortcutRecorder(action: $action)
        case .openApp(let bundleID):
            AppPickerButton(action: $action, currentBundleID: bundleID).controlSize(.small)
        case .runShortcut(let name):
            ShortcutNameField(action: $action, name: name)
        case .openURL(let url):
            TextField("https://… or app:// link", text: Binding(get: { url }, set: { action = .openURL(url: $0) }))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(width: Theme.Size.field)
        case .pasteText(let text):
            TextField("Text to paste", text: Binding(get: { text }, set: { action = .pasteText(text: $0) }),
                      axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(width: Theme.Size.field)
        case .runCommand(let command):
            TextField("open -a Notes", text: Binding(get: { command }, set: { action = .runCommand(command: $0) }))
                .font(.subheadline.monospaced())
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(width: Theme.Size.field)
                .help("Runs with zsh in your home folder")
        case .builtin(.toggleDoNotDisturb):
            HStack(spacing: Theme.Space.s) {
                InfoButton(text: "Uses the “\(DoNotDisturb.shortcutName)” shortcut")
                Button("Set Up\u{2026}") { DoNotDisturb.showSetupHelp() }
                    .controlSize(.small)
            }
        default:
            EmptyView()
        }
    }
}

/// A keystroke action's recorder, plus a field to type the shortcut for combos the
/// system takes before the recorder sees them (⌘⇧4, ⌘Space…).
struct ShortcutRecorder: View {
    @Binding var action: GestureAction

    var body: some View {
        if case .keystroke(let key, let modifiers) = action {
            VStack(alignment: .trailing, spacing: 4) {
                KeyComboRecorder(combo: Binding(
                    get: { key.isEmpty ? nil : KeyCombo(key: key, modifiers: modifiers.rawValue) },
                    set: { action = .keystroke(key: $0?.key ?? "", modifiers: $0?.flags ?? []) }))
                TypedShortcutField { key, modifiers in action = .keystroke(key: key, modifiers: modifiers) }
            }
        }
    }
}

/// "Type shortcut": cmd+shift+4, ⌘⇧4, ctrl+opt+left, f5. Applied on ↩ or when the field
/// loses focus; the recorder button above then shows the result.
struct TypedShortcutField: View {
    let onParsed: (String, NSEvent.ModifierFlags) -> Void
    @State private var text = ""
    @State private var invalid = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            TextField("Type shortcut", text: $text, prompt: Text("Type shortcut, e.g. cmd+shift+4"))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(width: 190)
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: text) { _ in invalid = false }
                .onChange(of: focused) { isFocused in if !isFocused { commit() } }
                .help("Modifiers: cmd, shift, opt, ctrl (or ⌘⇧⌥⌃). Keys: a letter, F1–F20, left, space, return, esc…")
            if invalid {
                Text("Not a shortcut. Try cmd+shift+4")
                    .font(.subheadline)
                    .foregroundStyle(Theme.warning)
            }
        }
    }

    private func commit() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { invalid = false; return }
        guard let parsed = KeyCodes.parse(text) else { invalid = true; return }
        onParsed(parsed.key, parsed.modifiers)
        text = ""
    }
}

/// Click, then press a key combination. Esc cancels, ⌫ clears.
struct KeyComboRecorder: View {
    @Binding var combo: KeyCombo?
    var placeholder = "Record Shortcut"
    /// Global hotkeys must include ⌘, ⌃ or ⌥ so they don't swallow normal typing.
    var requiresModifier = false
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? "Type a shortcut\u{2026}" : combo?.display ?? placeholder)
                    .fontWeight(combo == nil || recording ? .regular : .semibold)
            }
            .controlSize(.small)
            .tint(recording ? Theme.accent : nil)
            .buttonStyle(.bordered)
            .help("Click, then press the keys. Esc cancels.")
            if combo != nil && !recording {
                Button { combo = nil } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear")
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        GlobalHotKey.shared.paused = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection([.command, .shift, .option, .control])
            if mods.isEmpty && event.keyCode == 53 { stop(); return nil }            // Esc
            if mods.isEmpty && event.keyCode == 51 { combo = nil; stop(); return nil } // ⌫
            if requiresModifier && mods.intersection([.command, .control, .option]).isEmpty {
                NSSound.beep()
                return nil
            }
            if let name = KeyCodes.name(for: event.keyCode) {
                combo = KeyCombo(key: name, modifiers: mods.rawValue)
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        GlobalHotKey.shared.paused = false
    }
}

/// A shortcut name with a menu of the shortcuts installed in the Shortcuts app.
struct ShortcutNameField: View {
    @Binding var action: GestureAction
    let name: String
    @State private var available: [String] = []

    var body: some View {
        HStack(spacing: 4) {
            TextField("Shortcut name", text: Binding(get: { name }, set: { action = .runShortcut(name: $0) }))
                .textFieldStyle(.roundedBorder)
                .frame(width: 140)
            Menu {
                if available.isEmpty { Text("No shortcuts found") }
                ForEach(available, id: \.self) { item in
                    Button(item) { action = .runShortcut(name: item) }
                }
                Divider()
                Button("Open Shortcuts") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app"))
                }
            } label: {
                Image(systemName: "list.bullet")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Choose from your shortcuts")
        }
        .controlSize(.small)
        .onAppear { ShortcutsLibrary.load { available = $0 } }
    }
}

/// Names of the user's shortcuts, read once via `shortcuts list`.
enum ShortcutsLibrary {
    private static var cache: [String]?

    static func load(_ completion: @escaping ([String]) -> Void) {
        if let cache { completion(cache); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            task.arguments = ["list"]
            let pipe = Pipe()
            task.standardOutput = pipe
            task.standardError = FileHandle.nullDevice
            var names: [String] = []
            if (try? task.run()) != nil {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                names = String(decoding: data, as: UTF8.self)
                    .split(separator: "\n").map(String.init).filter { !$0.isEmpty }.sorted()
            }
            DispatchQueue.main.async {
                cache = names
                completion(names)
            }
        }
    }
}

struct AppPickerButton: View {
    @Binding var action: GestureAction
    let currentBundleID: String

    var body: some View {
        Button { chooseApp { action = .openApp(bundleID: $0.bundleID) } } label: {
            Text(currentBundleID.isEmpty ? "Choose App\u{2026}" : AppInfo(bundleID: currentBundleID).name)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: 160)
    }
}

// MARK: - Apps

struct AppInfo {
    let bundleID: String
    let name: String
    let url: URL?

    init(bundleID: String, name: String? = nil) {
        self.bundleID = bundleID
        url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        self.name = name
            ?? url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
            ?? bundleID.components(separatedBy: ".").last
            ?? bundleID
    }

    var icon: NSImage {
        guard let url = url else { return NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil) ?? NSImage() }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

/// Shows an Open panel for an .app and returns its info.
func chooseApp(_ completion: @escaping (AppInfo) -> Void) {
    let panel = NSOpenPanel()
    panel.title = "Choose an App"
    panel.allowedContentTypes = [.applicationBundle]
    panel.allowsMultipleSelection = false
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { response in
        guard response == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        completion(AppInfo(bundleID: bundleID, name: name))
    }
}

func openAccessibilitySettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
}
