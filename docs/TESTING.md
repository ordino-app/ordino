# Testing ordino

## Automated, on every change

```sh
swift build
swift test
swift format lint --strict --recursive --parallel Package.swift Sources Tests
```

CI runs the same. Layout math, snapping, grids, automation links and workspace window matching are unit-tested;
everything that talks to other apps through Accessibility needs the end-to-end checks below.

## End-to-end, on this Mac

`scripts/e2e/` drives a real ordino build against TextEdit windows and prints PASS/FAIL per check:

```sh
scripts/bundle-app.sh                          # build/ordino.app, signed like the release
scripts/e2e/run-all.sh "$PWD/build/ordino.app"
```

| script | checks |
|---|---|
| `rule-background-window.sh` | a per-app rule places a window that opens while its app stays in the background |
| `display-change-after-restart.sh` | after ordino restarts, a display change still puts windows back into the last layout |
| `workspace-display-titles.sh` | workspaces use their saved display, match windows by title, old workspaces still apply |

The scripts back up ordino's settings first and restore them, the Dock and the previously running ordino when
they finish, even after a failure. ordino ignores every app but TextEdit while they run, so your other
windows are not moved. Keep the pointer on one display during a run.

Before trusting a new check, run it against the previous release too (`/Applications/ordino.app`): it should
fail there, or it doesn't test the change.

Things to know:

- Accessibility is granted per signing identity, so `scripts/bundle-app.sh` builds (signed with
  "ordino Self-Signed") keep the grant of the installed app. An ad-hoc signed build needs its own grant.
- With two copies of ordino on the Mac, `open "ordino://…"` goes to whichever one LaunchServices picks. Send
  links with `open -a /absolute/path/to/ordino.app "ordino://…"`.
- While a system "would like to control this computer" prompt is open, Accessibility calls find no windows and
  every check fails. Answer the prompt first. Don't script System Events (`tell application "System Events"`):
  that is what opens such a prompt for the terminal.
- `display-change-after-restart.sh` simulates a display change by turning Dock autohiding on (the visible frame
  changes, which posts the same notification). A real monitor is checked by hand, below.

## By hand, before a release

**Monitor unplugged and plugged back in** (Settings › General › Displays › re-arrange on, the default):

1. Arrange windows on the external display (⌥⌘A) and on the built-in one.
2. Quit and reopen ordino (the layout memory must survive a restart).
3. Unplug the external display. After about 2 s the built-in display is re-arranged and the HUD says so.
4. Plug it back in. Its windows return to it and go back into its last layout.
5. Repeat with "Displays have separate Spaces" off, and with a display arranged in portrait.

**Workspace tied to a Space**:

1. Save a workspace, then in Settings › Layouts › Workspaces turn on "Apply when switching to this Space".
2. Move its windows somewhere else, switch to another Space (or put an app into full screen) and back.
3. The windows are back in their slots; an app of the workspace that isn't running is not launched.

**Snapping by dragging** to every edge and corner, on each display, including the edge between two displays.
