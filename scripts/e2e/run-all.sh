#!/usr/bin/env bash
# Runs every e2e script against one build. Leave the pointer on one display while it runs.
#   scripts/e2e/run-all.sh /absolute/path/to/ordino.app
cd "$(dirname "$0")" || exit 2
status=0
for t in rule-background-window display-change-after-restart workspace-display-titles; do
    echo "== $t"; ./$t.sh "$@" || status=1
done
exit $status
