# Padlet — notes for Claude

Padlet is a macOS menu bar app (Swift Package, no Xcode project) that turns trackpad edges
into controls and adds gestures. Repo `vuhpquang/padlet` (formerly `mac-shortcuts`; GitHub
redirects the old name). Work on `develop`, which is also the release branch.
Bundle ID `com.vuhpquang.padlet`, macOS 13+, universal binary.

## Commands

```bash
swift build                       # debug build
swift test                        # unit tests: recognizers, actions, window geometry, settings, usage ids, motion, welcome guide, the panel's trackpad
./build.sh                        # release .app + styled DMG in build/
scripts/release.sh X.Y.Z [notes.md]   # full release (see below)
DRY_RUN=1 scripts/release.sh X.Y.Z    # build + verify only, reverts the version bump
PADLET_SNAPSHOT=/tmp/shots .build/debug/Padlet   # render every screen (light+dark) to PNG
                                  # (+ PADLET_REDUCE_MOTION=1|0 forces Reduce Motion on/off, DEBUG only)
                                  # (+ PADLET_SNAPSHOT_ONLY=panel-left: only the pictures with that in their name)
                                  # (+ PADLET_SNAPSHOT_SCALE=2: as on a Retina screen, for the portfolio)
PADLET_PANEL_DEMO=/tmp/shots .build/debug/Padlet     # the panel in a real popover at its own size, a few seconds on screen
PADLET_SWITCHER_DEMO=/tmp/shots .build/debug/Padlet  # show the live glass app switcher, capture it
PADLET_WELCOME_FILM=/tmp/shots .build/debug/Padlet   # the welcome guide's steps 1–4 in the real window, off screen, a PNG every 0.1 s
PADLET_UPDATE_DRYRUN=1 APPSHELL_PRETEND_VERSION=0.0.1 .build/debug/Padlet  # check → download → verify, no install
log stream --predicate 'subsystem == "com.vuhpquang.padlet"'
```

Check UI changes with `PADLET_SNAPSHOT`, not by launching the app. The user's own copy
runs from `/Applications/Padlet.app`. Don't launch, quit or replace it unless asked.

## Layout

`Sources/Padlet/`: `App/` (entry, AppDelegate, menu bar, permissions), `Input/` (private
MultitouchSupport bridge), `Recognizers/` (pure: frames in, events out — keep them free of
AppKit/side effects so they stay testable), `Engine/` (GestureCoordinator), `Actions/`,
`System/` (volume, brightness, media keys, OSD, haptics), `Settings/`, `UI/`.
Self-update, About, What's New and the Settings window shell come from **app-shell**
(`Vendor/app-shell`, a git submodule pinned by commit; `.package(path:)`). Padlet's values for it live
in `App/AppShell+Padlet.swift` (`AppIdentity.padlet`, `Updater.shared`, `WhatsNewTracker.shared`, an
adapter over `Preferences.general` so the update keys stay, `Telemetry.configurePadlet()`). Usage analytics
(TelemetryKit → Pulse, source `padlet`, hub rule `.claude/rules/pulse.md`): `App/Usage.swift` sends
`feature_opened` with ids like `gesture_<slot>`, `edge_<function>`, `edge_app_switcher`, `settings_window`,
`menu_bar_panel`, `onboarding`, throttled to one per id per 10 min; props never carry user content (keys,
apps, URLs, text, commands). Switch: Settings → Updates → Privacy. DEBUG sends nothing
(`APPSHELL_TELEMETRY_LOG=1` prints). Fresh clone: `git submodule update --init`
(build.sh / release.sh do it). Change shared code in `vuhpquang/app-shell`, then
`git -C Vendor/app-shell pull` here and commit the pointer (hub rule `.claude/rules/app-shell.md`).
`scripts/`: icon, DMG background, dmgbuild settings, release. `packaging/`: DMG art,
Homebrew cask source.

## UI surfaces

Asked for but not started: `docs/backlog.md`.
Design system: `DESIGN.md` (look, tokens, components, render recipe, known gaps). Read it before UI work.
Animate only through `UI/Motion.swift` (follows Reduce Motion); `MotionTests` fails on anything else.

- Menu bar panel (`UI/PanelView.swift`, left click): **a drawn trackpad is the menu**. `UI/TrackpadZones.swift` (pure, tested)
  says what each zone does now, which gesture families are set in it and where it lies; `UI/TrackpadMap.swift` draws it;
  `UI/ZoneControls.swift` has the picked zone's controls; `UI/PanelPages.swift` the Settings and App Profiles pages;
  `UI/PanelControls.swift` the rows and cards; `UI/PanelState.swift` the page, the picked zone (remembered) and the live values.
  Where things are: Slides, swap, haptics, sensitivity, width and the switch for all edge controls → left / right; app switcher
  and top edge swipe → top; media strip, its directions, double-tap → bottom; mute and corner force click → corners; three to five
  finger taps and two / three-finger edge swipes → fingers, by number of fingers. Welcome Guide, Settings window, Accessibility
  Settings, What's New, About → "…". Levels are published apart (`EdgeLevels`): don't observe them from the whole panel.
- Settings window (`UI/SettingsWindow.swift`, `AppWindows`): app-shell's `SettingsShell` with Padlet's
  pages (General, Edge Controls, Gestures, App Profiles) as stock grouped forms in `UI/SettingsPages.swift`
  — they edit the same `Preferences` fields as the panel, so a new setting goes in both —
  then the shared Updates and About panes. "About Padlet" everywhere opens the About pane; "Check for
  Updates…" checks and opens Updates; "What's New in X" shows in the menus once after an update. While the window is open the app is `.regular`
  (Dock icon + `AppMenu`: About / Check for Updates / Settings ⌘,), then goes back to
  `.accessory`.
- Onboarding (`UI/OnboardingView.swift`, first launch or "Welcome Guide…" in the menus): six pages, one press of
  Next each, nothing moves on by itself: 1–4) one trackpad (welcome, volume, brightness, all edges), each with
  Replay, 5) Accessibility, 6) try it. `UI/WelcomeFilm.swift` has it all as pure, tested values: `WelcomeGuide` (the
  pages), `Playback` (what Next, Back and Replay do to the picture on screen), `Movement` (a step per second).
  `UI/WelcomeStage.swift` has the Core Animation layers and `Motion.play` hands each movement to the window server.
  Don't draw it in a `TimelineView`/`Canvas` again: that runs in the app, at most 120 times a second, and stutters on a
  144 Hz display (DESIGN.md §8). Its words state the **defaults**: change a default in `EdgeSettings` and
  `WelcomeFilmTests` says which word to change. Snapshots have no title bar; `PADLET_WELCOME_FILM` shows the real window.
- Right-click quick menu (`App/MenuBarController.swift` + `UI/QuickMenuView.swift`).

## Top-edge app switcher

The switcher is an Edge Controls setting (`EdgeSettings.topAppSwitcher`, panel: the top zone),
independent of the Top Edge Swipe family flag (`EdgeRecognizerConfig.appSwitcher` = edgeControls && setting).
Sideways travel of `switcherCommit` on the top strip emits `switcherBegan` at once (pins the
pointer, snapshots apps, nothing shown). The first `switcherMoved(offset)` shows the strip: right
away when Top Edge Swipe is off, after `topSwipeMaxDuration` when it is on, so a quick flick can
still fire the mapped slot on lift (`switcherEnded(commit: false)` + `topSwipe`). One app per `switcherStep`.
`UI/AppSwitcher.swift` shows the panel; its background is a setting
(`EdgeSettings.switcherBackground`: Liquid Glass, the default, or Blur = `.regularMaterial`; glass
falls back to blur before macOS 26 or with Reduce Transparency; "Background" under App switcher) with apps from
`FrontmostAppTracker.switcherApps()` (frontmost, then MRU, then other Dock apps); offset wraps.
It appears on one display only: the one under the pointer (nearest one if the pointer is off every
display; `AppSwitcher.targetIndex`). The panel is thrown away on
`didChangeScreenParametersNotification` (and rebuilt once if it fails to show), because a panel
reused across plugging/unplugging monitors could stop appearing.
Switcher off = old behaviour (flick fires mid-gesture, slow moves are pointer moves).
Glass doesn't render offscreen, so `PADLET_SNAPSHOT` uses the material fallback; check glass
with `PADLET_SWITCHER_DEMO`.

## Actions

`GestureAction` = `.none | .builtin(BuiltinAction) | .keystroke | .openApp | .runShortcut |
.openURL | .pasteText | .runCommand`.
`BuiltinAction` raw values are persisted (and match v1/v2.0 type names), so never rename
one. Add a case → give it a group, a title and a branch in `ActionExecutor.perform`.
Window actions live in `System/WindowManager.swift` (AX API). Keystrokes post real key
codes via `System/KeyCodes.swift` (layout-aware), and fall back to a Unicode event.
Do Not Disturb has no public API: `System/DoNotDisturb.swift` runs the user's
"Toggle Do Not Disturb" shortcut and shows setup help if it fails. The on/off hotkey is a
Carbon hotkey (`System/GlobalHotKey.swift`, `GeneralSettings.toggleHotKey`), and it is
paused while a recorder listens.

## Gotchas

- Uses private frameworks (MultitouchSupport, DisplayServices, OSDUIHelper) via dlopen —
  every symbol is optional; keep fallbacks.
- `Preferences.swift` still references `com.mac-shortcuts.app` / "Mac Shortcuts" on purpose:
  that is the one-time settings migration from the old app. Don't rename those.
- GitNexus can't parse Swift. Don't run `npx gitnexus analyze` in this repo (it writes
  AGENTS.md/CLAUDE.md/.claude here). Assess blast radius with grep.
- Accessibility permission is keyed to the code signature. A build with a different signer
  (ad-hoc, another cert) loses the grant and can't auto-update installed copies.
  The old entry stays in the list, shown as on, but it doesn't match. tccd logs
  "Failed to match existing code requirement", and the UI often won't remove it. Fix:
  `tccutil reset Accessibility com.vuhpquang.padlet` (the app has a "Reset & Ask Again"
  button in Settings → General for this), then relaunch and grant again.
- Replacing `/Applications/Padlet.app` doesn't change the process that is already running.
  If that process was granted access, the grant belongs to its signature. Quit it before
  swapping builds that are signed differently.
- Cursor freeze (`Actions/CursorFreezer.swift`), macOS 27: a `CGWarpMouseCursorPosition` from inside the
  HID tap callback changes the *reported* position (`CGEvent(source:nil).location`) but not the visible
  pointer — the HID system keeps accumulating trackpad deltas (watch `event.location` in the tap, not
  the polled position). `CGAssociateMouseAndMouseCursorPosition` does nothing; `IOHIDSetMouseLocation`
  holds but jitters. What works on a Magic Trackpad: swallow the move, warp, and post a synthetic
  `mouseMoved` at the anchor (tagged in `eventSourceUserData` so the tap lets it through). The tap runs
  on its own thread. `CGGetEventTapList` shows Padlet's taps.
- In this shell `log` is overridden by a zsh function. Use `/usr/bin/log show …` to read
  tccd and app logs.

## Signing

Releases are signed with the self-signed keychain identity **"Padlet Self-Signed"**
(certificate SHA-1 `3e9ca590…86a9`). It gives a stable designated requirement
(`certificate root = H"…"`), so Accessibility survives updates. `build.sh` uses it when it is
in the keychain and falls back to ad-hoc otherwise.

- Backup: `~/.config/padlet-signing/padlet-signing.p12` + `p12-password.txt` (never commit).
  Import on another Mac: `security import padlet-signing.p12 -k ~/Library/Keychains/login.keychain-db -T /usr/bin/codesign`.
- If the key is lost, installed copies can never auto-update again; users must reinstall.
- It is not notarized: first launch needs System Settings → Privacy & Security → Open Anyway.
  `TEAM_ID="Developer ID Application: …" NOTARIZE=1 ./build.sh` is ready for a real
  Apple certificate, but switching signer breaks auto-update for existing installs once.

## Auto-update

app-shell's `Updater` (`Vendor/app-shell/Sources/UpdaterKit`) polls
`api.github.com/repos/vuhpquang/padlet/releases/latest` 10 s after launch and every 6 h. It compares the `vX.Y.Z` tag with `CFBundleShortVersionString`
and downloads the first `.dmg` asset. Before installing, it mounts the DMG and checks the
bundle ID, `codesign --verify`, and that the new app satisfies the running app's designated
requirement (same signer). A detached shell script then swaps the bundle and relaunches.
It only replaces a bundle whose path ends in `.app`.
So a release must be: tag `vX.Y.Z`, marked Latest, with `Padlet.dmg` attached, signed by
the release certificate.

## Releasing

Always use `scripts/release.sh X.Y.Z [notes.md]` from a clean `develop` synced with origin.
It:
1. Bumps `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`.
2. Runs the tests.
3. Runs `./build.sh` (universal binary, signed, DMG built with dmgbuild in `.build/dmgbuild-venv`).
4. Refuses to continue unless the app is signed by the release certificate.
5. Updates `packaging/homebrew/padlet.rb` (version + sha256).
6. Commits `release: vX.Y.Z`, tags it and pushes.
7. Runs `gh release create` with the DMG.
8. Regenerates `Casks/padlet.rb` in `vuhpquang/homebrew-tap` and pushes it.
9. Deletes `build/` and `.build/` (keeps `.build/dmgbuild-venv`): the release is on GitHub, the next build starts
   clean. Skipped with `PUBLISH=0`.

Where to release depends on the network:
- At home: the normal release above (push + GitHub release + tap), plus `INSTALL=1` to replace
  `/Applications/Padlet.app` right away.
- At the office (GitHub push is blocked): `PUBLISH=0 INSTALL=1 scripts/release.sh X.Y.Z` skips the
  origin sync check, gh, push, GitHub release and tap; it still bumps, tests, builds, verifies the
  signer, commits `release: vX.Y.Z`, tags locally and installs. The next normal release pushes develop
  with `--follow-tags`, so the local tags go up too, and the installed copy updates to that version.

Without a notes file it uses GitHub's generated notes. Write a notes file for user-facing
releases.
After releasing from the parent `software-team` repo, bump the submodule pointer with
`git add projects/padlet` and commit `chore: bump padlet submodule (Padlet X.Y.Z)`.

## Homebrew

Tap repo `vuhpquang/homebrew-tap`. The cask source of truth is
`packaging/homebrew/padlet.rb`, and the tap copy is generated by the release script, so
don't edit it by hand.
Install: `brew install --cask vuhpquang/tap/padlet`. Since Homebrew 6, third-party taps are
untrusted until the user trusts them (tap code is Ruby that runs on load). Installing by fully
qualified name trusts just that cask, so no separate `brew trust` is needed. Commands that
only *load* the cask (`brew info`, `fetch`, `audit`) still need `brew trust vuhpquang/tap`
first. The full name also avoids the unrelated `padlet` cask in homebrew/cask. The cask declares `auto_updates true`, so `brew upgrade` leaves updating to
the app. The official homebrew/cask is out of reach for now: it needs notarization and a
popular repo.

## DMG

Background drawn by `scripts/make-dmg-background.swift` → `packaging/dmg-background{,@2x}.png`
(920×400 pt — Finder won't make the window narrower). Layout in `scripts/dmg-settings.py`.
Icon positions must match between the two files.
