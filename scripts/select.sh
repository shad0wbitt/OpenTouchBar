#!/bin/bash
# Tapping a row points the bar at that project.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
line=$(bash "$DIR/merge.sh" | sed -n "$(( ${1:-0} + 1 ))p")
[ -z "$line" ] && exit 0
mkdir -p "$HOME/.cache/opencode-touchbar"
printf '%s' "$(printf '%s' "$line" | cut -f1)" >"$HOME/.cache/opencode-touchbar/selected"
exit 0
