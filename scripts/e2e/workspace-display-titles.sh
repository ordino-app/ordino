#!/usr/bin/env bash
# Workspaces: the saved display is used, windows are matched by title, old workspaces still work (#30).
# Needs two displays for the "saved display" check; with one it checks titles and compatibility only.
#   scripts/e2e/workspace-display-titles.sh /absolute/path/to/ordino.app
source "$(dirname "$0")/lib.sh"
echo "Workspace with two TextEdit slots: left = \"Untitled\", right = \"Untitled 2\" (in front)"

read -r _ px py pw ph <<<"$(pointer_display)"
read -r su sx sy sw sh <<<"$(other_display)"
[ -z "${su:-}" ] && { read -r su sx sy sw sh <<<"$(pointer_display)"; echo "  (one display: saved display = pointer display)"; }

# workspace JSON_FIELDS TITLE_A TITLE_B: stores a workspace "E2E" (empty titles = old format).
workspace() {
    python3 - "$1" "$2" "$3" <<'PY'
import json, subprocess, sys, uuid
extra, ta, tb = sys.argv[1:4]
def slot(x, t):
    s = {"bundleID": "com.apple.TextEdit", "appName": "TextEdit", "x": x, "y": 0, "w": 0.5, "h": 1}
    if t: s["title"] = t
    return s
w = {"id": str(uuid.uuid4()).upper(), "name": "E2E", "slots": [slot(0, ta), slot(0.5, tb)]}
w.update(json.loads(extra or "{}"))
subprocess.run(["defaults", "write", "io.github.xsugra.ordino", "workspaces", "-data",
                json.dumps([w]).encode().hex()], check=True)
PY
}

apply() { # FIELDS TITLE_A TITLE_B
    pkill -x ordino; sleep 1; workspace "$@"; open -g "$APP"; sleep 3
    set_bounds Untitled "$((px + 100)), $((py + 100)), $((px + 600)), $((py + 500))"
    set_bounds "Untitled 2" "$((px + 150)), $((py + 150)), $((px + 650)), $((py + 550))"
    osascript -e 'tell application "TextEdit" to set index of window "Untitled 2" to 1'
    link workspace/E2E; sleep 2
}
left() { echo "$1, $2, $(($1 + $3 / 2)), $(($2 + $4))"; }
right() { echo "$(($1 + $3 / 2)), $2, $(($1 + $3)), $(($2 + $4))"; }

fresh_textedit
new_document >/dev/null; new_document >/dev/null

apply "" "" ""
near "old format: front window left, display under the pointer" "$(bounds "Untitled 2")" "$(left $px $py $pw $ph)" 4

apply "{\"displayUUID\":\"$su\",\"displayName\":\"saved\"}" Untitled "Untitled 2"
near "saved display, by title: Untitled left" "$(bounds Untitled)" "$(left $sx $sy $sw $sh)" 4
near "saved display, by title: Untitled 2 right" "$(bounds "Untitled 2")" "$(right $sx $sy $sw $sh)" 4

apply '{"displayUUID":"00000000-0000-0000-0000-000000000000","displayName":"gone"}' Untitled "Untitled 2"
near "saved display missing: pointer display, by title" "$(bounds Untitled)" "$(left $px $py $pw $ph)" 4
finish
