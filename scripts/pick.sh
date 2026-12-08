#!/bin/bash
# Prints the merged row for the selected project, else the best one.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
C="$HOME/.cache/opencode-touchbar"
DIR="$(cd "$(dirname "$0")" && pwd)"
sel=$(cat "$C/selected" 2>/dev/null)
all=$(bash "$DIR/merge.sh")
pick=$(printf '%s\n' "$all" | awk -F'\t' -v sel="$sel" '$1==sel{print; exit}')
[ -z "$pick" ] && pick=$(printf '%s\n' "$all" | head -1)
printf '%s' "$pick"
exit 0
