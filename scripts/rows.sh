#!/bin/bash
# One project row in the group; empty output hides the row.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
C="$HOME/.cache/opencode-touchbar"
DIR="$(cd "$(dirname "$0")" && pwd)"
line=$(bash "$DIR/merge.sh" | sed -n "$(( ${1:-0} + 1 ))p")
[ -z "$line" ] && exit 0
name=$(printf '%s' "$line" | cut -f1)
busy=$(printf '%s' "$line" | cut -f2)
sel=$(cat "$C/selected" 2>/dev/null)
[ "$sel" = "$name" ] && name="✓ $name"
if [ "$busy" = "1" ]; then
  printf '\033[36m● %s\033[0m' "$name"
else
  printf '\033[37m%s\033[0m' "$name"
fi
exit 0
