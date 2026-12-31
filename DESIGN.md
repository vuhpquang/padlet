---
name: Padlet
platform: macos
appearance: light+dark
tokens: Sources/Padlet/UI/Theme.swift; Sources/Padlet/UI/Motion.swift; Vendor/app-shell/Sources/AppShellCore/ShellTokens.swift
dials:
  variance: 4              # the panel is a drawn trackpad; everything around it is stock macOS
  motion: 2                # short ease-out state changes (0.12–0.15 s); one choreographed piece, the welcome guide's trackpad
  density: 6               # a 340 pt menu bar panel that shows one zone's controls at a time
fonts: system
accent: "#5C59F0"
---

# Padlet design

## 1. The look

Padlet lives in the menu bar. Its face is a **340 pt panel whose menu is a trackpad**: left, right, top and bottom edge,
the corners, and the fingers in the middle. Each zone wears the colour and the icon of what it does *now*; the side edges
fill up to the live volume and brightness. Click a zone and its controls stand below: a title with the level, then one or
two cards of plain rows (title, control). Above the trackpad only the name and the master switch, and a notice when
something is wrong or an update waits. Below it App Profiles, Settings, "…" and Quit. Settings (behind the gear) and App
Profiles are pages of the same panel, in the same cards. The Settings *window* has the opposite temperament: the stock
app-shell window with grouped forms, no Padlet styling at all. The rest is small: a right-click quick menu, six onboarding
pages (four of them steps over one trackpad), and the top-edge app switcher strip on Liquid Glass.

Load-bearing ideas:

1. **The trackpad is the menu.** A control is found where the finger goes, not in a list. Nothing in the panel is a list of
   everything.
2. **Colour = function, no colour = off.** Volume blue, brightness orange, songs pink, mute red, indigo for the rest. Swap the
   edges and the colours swap; switch one off and it turns grey but keeps its icon, so it still says what would come back.
3. **Indigo accent** (`Theme.accent`) for controls and fills; as text or a glyph it is `Theme.ink`, readable in both appearances.
4. **A title and a control, no explanations.** What a title can't carry is behind a small (i).
5. **Glass only on the floating switcher**, with a material fallback.

Picked by the owner on 2026-12-31 (direction A for both pages): https://claude.ai/artifact/DdyQ7dRNXHXNsNh1E8258n, page Padlet.

## 2. Identity and references

- **macOS menu bar extras**: the panel's cards, row rhythm and mini switches. The trackpad map, the indigo, the function
  colours and the icon (indigo tile with a trackpad glyph, `scripts/make-icon.swift`) are Padlet's own.
- **BetterTouchTool / Swish-style gesture apps**: the feature set, not the look. Nothing is copied.
- App-shell (`.claude/rules/app-shell.md`) gives the family look of About, Updates, What's New and the
  Settings shell, shared with LaunchApp and ZenTask.

## 3. Tokens

The token source is `Sources/Padlet/UI/Theme.swift`, plus `Motion.swift` for movement and app-shell's `ShellTokens.swift`
for shared surfaces. Colours resolve per appearance (`NSColor.shades(light, dark)`); lines get a stronger pair under Increase
Contrast.

| Role | Value (light / dark) | Where |
|---|---|---|
| Accent | `#5C59F0` in both; `accentNS` for AppKit | `Theme.accent` |
| Accent as text or glyph | `#4744CF` / `#A9A7FF` | `Theme.ink` |
| Panel, card, line | `#F1F1F5` / `#1E1E23`, `#FFFFFF` / `#2A2A31`, `#D3D3DB` / `#3B3B44` | `Theme.panel`, `.card`, `.line` |
| Secondary text, warning | `#55565F` / `#B2B3BE`, `#8F4A00` / `#FFB454` | `Theme.secondary`, `.warning` |
| The panel's trackpad | pad `#FAFAFC` / `#26262C`, its border, fingertips | `Theme.pad…`, `.tip…` |
| What a function looks like | `fill` (a level), `ink` (text, glyph, outline), `tint` (the zone: `fill` washed over the pad, 20 / 26 %) | `Theme.Paint` |
| Fills | volume `#30A6FF`, brightness `#FF9E0A`, keyboard light `#B073FF`, scroll `#33C78C`, zoom and songs `#FF5C8C`, mute `#E6474D` | `Paint.volume`, … |
| Glyph on a level | `#1B1B20` in both: the fills are bright in both | `Theme.onLevel` |
| Spacing | 4, 8, 12, panel edge 14 | `Theme.Space` |
| Sizes | row 36, quick menu row 28, pickers, sliders, fingertip 22, outline 2 | `Theme.Size` |
| Radii | card 12, button 8, all `.continuous` | `Theme.Radius` |
| The panel's trackpad, geometry | 312 × 204, radius 20, inset 8, edges 30 wide, 4 apart, whole points | `PadLayout` |
| Panel / quick menu width | 340 / 272 pt | `Theme.panelWidth`, `.quickMenuWidth` |
| Drawn trackpad (onboarding) | fill, outline, well, fingertip as `primary` opacities; top edge = accent, bottom edge and mute corner as above | `Theme.pad…`, `.fingertip…`, `.switchApps`, `.skipSongs`, `.mute` |
| Drawn trackpad geometry (onboarding) | 336 × 220 pt at zoom 1, radius 22, bars 8 pt wide 14 pt in, fingertip 28; the close-ups are zoom 2 | `WelcomeFilm.Pad`, `.Camera` |
| Gesture symbols / titles | SF Symbol + copy per `GestureFamily` | `Theme.symbol/title(for:)` |
| Durations and curves | one per purpose: `page`, `layout`, `state`, `feedback`, `level`, `selection`, `demo`; the welcome steps' timing in one table | `Motion.Kind` (`UI/Motion.swift`), `WelcomeFilm.Timing` |

`TrackpadZoneTests.testInkIsReadable` holds every ink to 4.5:1 on its tint, on a card and on the window, in both appearances.

## 4. Typography

System font, text styles only, in the panel and the quick menu: the app's name, page titles and zone titles `.title3`
semibold, row titles `.body`, captions over a card `.subheadline` semibold in sentence case, values `.callout` with
`.monospacedDigit()`. Settings pages use the form's default text styles. Onboarding titles use large bold system type: 34 pt
headlines in the welcome guide's close-ups with a 54 pt rounded number, 24 pt titles on its trackpad, 22–26 pt on pages 5 and 6.

## 5. Components

**The trackpad menu**

- `TrackpadZone`, `ZoneModel`, `ZoneFace`, `PadLayout` (`UI/TrackpadZones.swift`) — pure and tested: which zones there are, what
  each one does now (job, icons, words, level), which gesture families are set in it, where it lies, which one an arrow key goes to.
- `TrackpadMap` — draws it. Each zone is a button with a tooltip and a VoiceOver label and value ("Left edge", "Brightness,
  44%"). The map is one Tab stop; arrow keys move between zones; the focus ring shows only for the keyboard.
- `ZoneControls` — the picked zone's title, level and cards. A gesture's slots are listed only while its switch is on.
- `PanelRouter`, `LiveStatus`, `EdgeLevels`, `PanelProblem` (`UI/PanelState.swift`) — page, zone and finger count (the last two
  survive a relaunch); live values, published only when they change; levels apart from the rest, so a moving level redraws
  its strip and its number, not the panel.

**Rows and cards** (`UI/PanelControls.swift`)

- `PanelCard` — rows with inset hairlines between them; `PanelCaption` over it when the card needs a name.
- `PanelRow` — icon (Settings page only), title, optional `InfoButton`, control. `SwitchRow`, `ChoiceRow` (pop-up),
  `SliderRow` (slider and value) are the three kinds. Disabled rows dim their title.
- `ActionPickerRow` / `OverridePickerRow` (`UI/Components.swift`) — a gesture's action, with `ActionDetailField` below for the
  key, app or shortcut; override rows say "Default (…)".
- `PanelNotice` — one line and one button, over the trackpad: a permission that is missing, an update.
- `IconButton` — a glyph in a 28 pt target, always with a tooltip and a label.
- `SettingsPage`, `ProfilesPage`, `ProfileDetailPage` (`UI/PanelPages.swift`).

**Elsewhere**

- Settings: app-shell `SettingsShell` with Padlet's pages as stock `Form`s
  (`UI/SettingsPages.swift`), then the shared Updates and About panes.
- `AppSwitcher` (`UI/AppSwitcher.swift`) — a row of app icons with a selection cell and the app name.
- Welcome guide, onboarding pages 1–4: `WelcomeFilm` (pure values: what the camera, finger, numbers and words are at
  any moment of a step) and `WelcomeStage` (the same trackpad as Core Animation layers). Everything, the app icon and the
  words included, is printed on one trackpad and seen through one camera. Bars, corners and fingertips are shapes. Words
  are pictures made at the size they have when their step rests and set on whole pixels there, so what stands still is
  sharp at 1x and 2x. The words are what Padlet does by default, whatever this Mac is set to; page 6 shows the actual settings.
- Onboarding's bottom bar: Back on the left, the dots in the middle, Replay and Next on the right. Replay (icon and title,
  a plain bordered button) is on every page with the trackpad, always there and always in the same place.
- `TrackpadIllustration` — page 6's live trackpad, the same drawing without names.
- `QuickMenuView` — right-click menu: header + one switch per family, an icon in `Theme.ink` while it is on.

## 6. Layout and density

- Panel: fixed 340 pt wide, 14 pt side padding, as tall as the picked zone needs. Header, notices, trackpad and footer always
  stand; only the controls scroll, and only when the screen is too short.
- Rows are 36 pt, cards 8–12 pt apart. The trackpad never moves when another zone is picked.
- Onboarding: 560 × 470, the page runs up under the title bar. The two close-ups mirror each other: the edge
  160 pt from the window's side with the number in that column, icon and headline on the far side.
- Settings window: 760 × 580 snapshot size, sidebar + grouped form; rows follow the system form.
- Density 6 is the panel; Settings is system density.

## 7. Depth, materials, glass

- Panel: `Theme.panel`, opaque, out to the popover's arrow; quick menu: the system menu material; no extra shadows.
- App switcher: Liquid Glass (`.glassEffect(.regular)`) by default, `.regularMaterial` as the setting's
  Blur choice and as the fallback before macOS 26 or with Reduce Transparency.
- Cards are flat `Theme.card`, never glass. A picked zone has a 2 pt outline in its ink, no shadow and no glow.

## 8. Motion

Small, functional, ease-out. Every animation goes through one switch, `Motion` (`UI/Motion.swift`), which
follows macOS's Reduce Motion live. Views name what moves, never a duration or curve:
`Motion.perform(.layout) { … }`, `.motion(.state, value:)`, `.motionPageTransition()`.

| `Motion.Kind` | Used by | Normal | Reduce Motion |
|---|---|---|---|
| `page` | onboarding pages 4 → 5 → 6 | slide + fade, 0.25 s | cross-fade in place, 0.15 s; the step dots jump |
| `layout` | another zone or page, slots under a switch | 0.15 s | instant |
| `state` | a zone switched on or off | 0.15 s colour fade | the same fade (nothing moves) |
| `feedback` | permission granted, "Nice! Volume 54%" | ease-out | 0.15 s fade |
| `level` | the side edges' levels | 0.2 s | instant |
| `selection` | app switcher highlight | 0.12 s | instant |
| `demo` | fingertips on page 6's trackpad | glide, 1.4 s, endless | still, the slide drawn as fading prints |

**The welcome guide's trackpad** (`Motion.play`) moves only when it is asked: a press of Next plays one step, which then
waits. Nothing moves on by itself, and at rest nothing ticks or redraws. Seconds from the press:

| Step | What happens | Settles |
|---|---|---|
| 1 Welcome (when the window opens) | the trackpad comes a step closer, "Welcome to Padlet" 0.2–0.6 | 0.8 |
| 2 Volume | zoom to the right edge 0–0.8, "Slide the edge. Volume follows." by 0.55, finger and number 22 → 86 % 0.6–1.7 | 1.7 |
| 3 Brightness | across to the left edge 0–0.8, "Slide the left edge. Brightness follows." by 0.55, 30 → 80 % 0.6–1.7 | 1.7 |
| 4 Every edge | zoom out 0–0.8, top, bottom and corner 0.3–0.6, title by 0.65, the names one by one 0.45–0.95 | 0.95 |

- The camera sets off at once (5 % of the way after 10 % of the time), is fastest after a third and lands softly. It
  never overshoots, and every point of the trackpad moves in a straight line. What is over leaves in 0.2 s; the words come
  while the camera still travels.
- **Next in the middle of a step** goes on from the picture on screen at the speed the camera has: no jump, no stop, no wait.
- **Back** travels to the step before in 0.5 s and finds it finished: number and names stand, no finger slides.
- **Replay** plays that step only, from its start; the picture that was there fades out over the first 0.15 s.
- **Reduce Motion:** the same steps as stills (the slides drawn as fading prints) that cross-fade in 0.35 s. Switching the
  setting stays on the step.
- The whole movement goes to the window server as keyframes. SwiftUI's `TimelineView` draws in the app, at most 120 times
  a second: on the owner's 144 Hz display every fifth picture was shown twice (21–22 % of the frames came late at every
  load measured), and a busy main thread added longer gaps. On layers it is 2–4 % on the same busy Mac, the same with the main
  thread blocked for 100 ms twice a second. Judge smoothness by late frames and the longest gap, never by the median.

The menu bar popover's own pop and resize follow the switch too (`Motion.drive`). A new animation picks a
kind or adds one with its reduced form: nothing travels, grows or loops when reduced. `MotionTests` fails on any
`withAnimation`, `.animation(`, `.transition(`, Core Animation or `NSAnimationContext` outside `Motion.swift`.
Windows opening and the system volume/brightness bezel (OSD), the feedback while sliding an edge, are macOS's own.

## 9. States

- Not available (brightness on an external display, volume on an output without one): the edge is grey and empty, its
  title says "Not available here" with an (i). The function can still be changed.
- Off: the zone is grey and keeps its icon; its title says "Off". With "All edge controls" off that switch comes first in the
  zone. With the master switch off everything is grey and the controls are disabled, but every zone can still be looked at.
- Muted: the volume edge is empty with a crossed-out speaker, its title says "Muted".
- Permission missing: "Accessibility access needed" with Allow… over the trackpad (also: a macOS without the trackpad API, no
  trackpad); onboarding page + Settings → General "Reset & Ask Again".
- Update: "Padlet X.Y.Z is available" with Update, then progress or what went wrong.
- Glass unavailable: a note under the switcher background picker says why blur is used.
- Long text: subtitles are one line with tail truncation; picker labels truncate inside 170 pt.
- No app profiles: "No app profiles yet" and the two ways to add one (the app in front, or choose).

## 10. Do's and don'ts

- Do add every new setting to **both** the panel (the zone it belongs to, or its Settings page) and the Settings window
  (same `Preferences` field). A new gesture family belongs to exactly one zone; `TrackpadZoneTests` checks it.
- Do take a zone's colour and icon from `ZoneFace`, never from its place.
- Do keep function colours stable: a user learns "blue = volume" across the panel, OSD and onboarding.
- Do leave Settings stock (`.formStyle(.grouped)`, no Padlet card style there).
- Do check glass with `PADLET_SWITCHER_DEMO`; the offscreen snapshot only shows the fallback.
- Don't put glass on the panel or on cards.
- Don't put a description under a row in the panel; fix the title, or use (i).
- Don't use `Theme.accent` or a `fill` as text; that is what `ink` is for.
- Don't rename persisted enum raw values while touching UI (`BuiltinAction`, settings keys).

**Allowed exceptions** (hub banned tells used on purpose):

- *Several accent-like colours* in the panel: the function colours are a code (one per edge
  function), not competing accents; Padlet's own accent is the indigo.

## 11. Render recipe

From `projects/padlet`:

```bash
swift build
PADLET_SNAPSHOT=<dir> .build/debug/Padlet     # every screen, light + dark, then exits
PADLET_REDUCE_MOTION=1 PADLET_SNAPSHOT=<dir> .build/debug/Padlet   # the same with Reduce Motion forced on (0 = off)
PADLET_SNAPSHOT_ONLY=panel-left PADLET_SNAPSHOT=<dir> .build/debug/Padlet   # only the pictures with that in their name
PADLET_PANEL_DEMO=<dir> .build/debug/Padlet     # the panel in a real popover at its own size (bottom left, a few seconds), and how fast it opens
PADLET_SWITCHER_DEMO=<dir> .build/debug/Padlet  # the live glass switcher (shows on screen briefly)
PADLET_WELCOME_FILM=<dir> .build/debug/Padlet   # the welcome guide's steps 1–4 in the real window, off screen: a PNG every 0.1 s
```

`PADLET_SNAPSHOT` writes `panel-*` (every zone: `left`, `right`, `top`, `bottom`, `corners`, `fingers-{2,3,4,5-off}`; every
state: `other-functions`, `edge-off`, `edges-off`, `edges-off-top`, `off`, `muted-low`, `no-brightness`, `no-access`, `unsupported`,
`no-trackpad`, `update`, `short-screen`; the pages: `settings`, `settings-update`, `settings-short-screen`, `profiles`,
`profiles-empty`, `profile`), `quickmenu`, `quickmenu-off`,
`onboarding-{1-welcome,2-volume,3-brightness,4-overview,5-permission,6-ready}` (each step at rest), `settings-{general,edges,gestures,profiles,profile,updates,about}` and
`switcher`, each `-light.png` / `-dark.png`. Glass renders as the material fallback offscreen. Never
launch or replace `/Applications/Padlet.app` to check UI.

## 12. Known gaps

- **Literals outside the panel**: the onboarding still has fixed font sizes, radii and `primary` opacities in its views. Promote
  them to `Theme` when touching it; don't add more.
- The onboarding's top-edge icon draws the accent itself, 2.6:1 on the dark window; `Theme.ink` is the colour for that.
- The panel in the snapshots is a window that only claims to be in front: a prominent button's label comes out black on indigo
  there in light mode. In a popover without the focus controls are grey (`PADLET_PANEL_DEMO`). Check both on a live build.
- Settings window: gesture families still carry a description line (hub rule "No explanations on screen").
