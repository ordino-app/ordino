# Shared helpers for the e2e scripts. Sourced, not run.
#
# Every script drives a real ordino build against TextEdit windows, then puts everything back: ordino's
# settings (from a backup taken first), the Dock, TextEdit and the ordino that was running before.
# Never uses System Events: an Accessibility prompt left open by it makes every AX call fail.
set -uo pipefail

APP="${1:?usage: $0 /absolute/path/to/ordino.app}"
case "$APP" in /*) ;; *) APP="$PWD/$APP" ;; esac
[ -d "$APP" ] || { echo "No app at $APP" >&2; exit 2; }
DOMAIN=io.github.xsugra.ordino
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
FAILURES=0

# --- Setup and cleanup -------------------------------------------------------------------------------

BEFORE_APP="$(pgrep -fl 'MacOS/ordino$' | awk '{print $2}' | head -1 | sed 's|/Contents/MacOS/ordino||')"
DOCK_AUTOHIDE="$(defaults read com.apple.dock autohide 2>/dev/null || echo 0)"
defaults export "$DOMAIN" "$WORK/settings.plist" 2>/dev/null || true

cleanup() {
    osascript -e 'tell application "TextEdit" to close every document saving no' \
        -e 'tell application "TextEdit" to quit' >/dev/null 2>&1
    pkill -x ordino; sleep 1
    for key in appRules excludedBundleIDs workspaces lastLayoutPerDisplay arrangeTarget; do
        defaults delete "$DOMAIN" "$key" >/dev/null 2>&1
    done
    [ -f "$WORK/settings.plist" ] && defaults import "$DOMAIN" "$WORK/settings.plist"
    if [ "$(defaults read com.apple.dock autohide 2>/dev/null || echo 0)" != "$DOCK_AUTOHIDE" ]; then
        defaults write com.apple.dock autohide -bool "$([ "$DOCK_AUTOHIDE" = 1 ] && echo true || echo false)"
        killall Dock
    fi
    [ -n "$BEFORE_APP" ] && open -g "$BEFORE_APP"
    rm -rf "$WORK"
}
trap cleanup EXIT

# --- ordino --------------------------------------------------------------------------------------------

# Restarts the ordino under test (settings are read at launch).
restart_ordino() { pkill -x ordino; sleep 1; open -g "$APP"; sleep 3; }

# Sends an ordino:// link to the build under test. A plain `open` would go to whichever copy of
# ordino LaunchServices prefers.
link() { open -g -a "$APP" "ordino://$1"; }

# ordino touches nothing but TextEdit.
ignore_all_but_textedit() {
    local others
    others=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); var a=$.NSWorkspace.sharedWorkspace.runningApplications, o=[];
        for (var i=0;i<a.count;i++){var b=a.objectAtIndex(i).bundleIdentifier; if(b && b.js!="com.apple.TextEdit") o.push(b.js)}; o.join(" ")')
    # shellcheck disable=SC2086
    defaults write "$DOMAIN" excludedBundleIDs -array $others
}

# --- Displays ------------------------------------------------------------------------------------------

swiftc -O -o "$WORK/displays" "$HERE/displays.swift" 2>/dev/null || { echo "Can't build displays helper" >&2; exit 2; }
displays() { "$WORK/displays"; }
# Fields of the display under the pointer / of another display: UUID X Y W H
pointer_display() { displays | awk '$6 == "pointer" {print $1, $2, $3, $4, $5; exit}'; }
other_display() { displays | awk '$6 != "pointer" {print $1, $2, $3, $4, $5; exit}'; }

# --- TextEdit ------------------------------------------------------------------------------------------

# Fresh TextEdit in the background with no documents.
fresh_textedit() {
    osascript -e 'tell application "TextEdit" to quit' >/dev/null 2>&1; sleep 1
    open -g -a TextEdit; sleep 2
    osascript -e 'tell application "TextEdit" to close every document saving no' >/dev/null 2>&1
}
frontmost_app() {
    osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSWorkspace.sharedWorkspace.frontmostApplication.localizedName.js'
}
new_document() { osascript -e 'tell application "TextEdit" to get name of (make new document)'; }
# Bounds of a window by name: "left, top, right, bottom".
bounds() { osascript -e "tell application \"TextEdit\" to get bounds of window \"$1\""; }
set_bounds() { osascript -e "tell application \"TextEdit\" to set bounds of window \"$1\" to {$2}"; }

# --- Assertions ----------------------------------------------------------------------------------------

pass() { printf '  PASS  %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; FAILURES=$((FAILURES + 1)); }

# matches "l, t, r, b" "l, t, r, b" [x tolerance] [y tolerance]: left/right edges within the x tolerance
# (default 24 pt, for gaps), top/bottom within the y tolerance (default 60 pt: macOS keeps windows below
# a display's menu bar even where it auto-hides and counts as visible).
matches() {
    awk -v g="$1" -v w="$2" -v tx="${3:-24}" -v ty="${4:-60}" 'BEGIN {
        n = split(g, a, /, */); split(w, b, /, */); if (n != 4) exit 1
        for (i = 1; i <= 4; i++) { d = a[i] - b[i]; if (d < 0) d = -d; if (d > (i % 2 ? tx : ty)) exit 1 } }'
}

# near "label" GOT WANT [x tolerance] [y tolerance]
near() {
    local label="$1" got="$2" want="$3"
    if matches "$got" "$want" "${4:-24}" "${5:-60}"; then
        pass "$label ($got)"
    else
        fail "$label: got $got, want about $want"
    fi
}

finish() {
    if [ "$FAILURES" -eq 0 ]; then echo "OK"; else echo "$FAILURES check(s) failed"; fi
    exit $((FAILURES > 0))
}
