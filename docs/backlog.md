# Backlog

Work the owner asked for but not yet to be started. Take an item off when it ships.

## Redesign the menu bar panel (asked 2026-12-31)

The owner: Padlet is used mostly through its menu bar, so that has to look good. Both pages they showed are in `Sources/Padlet/UI/PanelView.swift`:
the main page and the Settings page behind the gear.

- What it is today: about ten rows of the same weight on the main page, nearly each with a round icon, a title, an explanation under it and a control
  (switch, pop-up or slider); the levels card on top; more below the fold.
- The explanations under the titles go against the hub's "No explanations on screen" (`.claude/rules/design.md`, 2026-12-28).
- The panel's Settings page repeats much of the Settings window (`UI/SettingsWindow.swift`). To decide in the design: what is worth having one click
  away, and what stays only in the window.
- The right-click menu (`UI/QuickMenuView.swift`) belongs to the same look.
- `DESIGN.md` → Known gaps lists what to settle at the same time: literals instead of tokens, the accent as text at 2.6:1 in dark.
- Three directions, main and Settings page, light and dark, are on the canvas https://claude.ai/artifact/DdyQ7dRNXHXNsNh1E8258n, page Padlet (proposed: A, the
  trackpad is the menu). Build the one the owner picks and update `DESIGN.md` with it.
