#!/usr/bin/env bash
# A per-app rule places a window that opens while its app stays in the background (#28).
#   scripts/e2e/rule-background-window.sh /absolute/path/to/ordino.app
source "$(dirname "$0")/lib.sh"
echo "Rule: TextEdit -> right half; a document opens with TextEdit in the background"

pkill -x ordino; sleep 1
defaults write "$DOMAIN" appRules -dict com.apple.TextEdit rightHalf
ignore_all_but_textedit
fresh_textedit
open -g "$APP"; sleep 3
doc="$(new_document)"; sleep 2

front="$(frontmost_app)"
[ "$front" != "TextEdit" ] && pass "TextEdit stayed in the background ($front in front)" \
    || fail "TextEdit came to the front, so this doesn't test a background window"

got="$(bounds "$doc")"
# Right half of whichever display the window is on.
best=""
while read -r _ x y w h _; do
    want="$((x + w / 2)), $y, $((x + w)), $((y + h))"
    matches "$got" "$want" && best="$want"
done < <(displays)
[ -n "$best" ] && pass "new window is on the right half of its display ($got)" \
    || fail "new window is not on the right half of any display: $got"
finish
