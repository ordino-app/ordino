#!/usr/bin/env bash
# After ordino restarts, a display change still puts windows back into the display's last layout (#29).
# The display change is simulated by turning on Dock autohiding (it changes the visible frame); for a real
# monitor being unplugged see docs/TESTING.md.
#   scripts/e2e/display-change-after-restart.sh /absolute/path/to/ordino.app
source "$(dirname "$0")/lib.sh"
echo "Arrange, restart ordino, move a window, change the displays: the window goes back"

pkill -x ordino; sleep 1
ignore_all_but_textedit
defaults write "$DOMAIN" arrangeTarget displayWithFocusedWindow
defaults delete "$DOMAIN" lastLayoutPerDisplay >/dev/null 2>&1
open -g "$APP"; sleep 3
fresh_textedit
a="$(new_document)"; b="$(new_document)"
osascript -e 'tell application "TextEdit" to activate'; sleep 1
link arrange; sleep 2
arranged="$(bounds "$a")"

defaults read "$DOMAIN" lastLayoutPerDisplay >/dev/null 2>&1 \
    && pass "last layout saved ($(defaults read "$DOMAIN" lastLayoutPerDisplay | tr -s ' \n' ' '))" \
    || fail "no last layout saved after arranging"

restart_ordino
read -r l t _ _ <<<"$(echo "$arranged" | tr -d ',')"
set_bounds "$a" "$((l + 60)), $((t + 60)), $((l + 560)), $((t + 460))"
defaults write com.apple.dock autohide -bool "$([ "$DOCK_AUTOHIDE" = 1 ] && echo false || echo true)"
killall Dock; sleep 5
near "moved window is back in its slot" "$(bounds "$a")" "$arranged"
finish
