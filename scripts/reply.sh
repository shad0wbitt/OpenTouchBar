#!/bin/bash
# Answers the pending permission prompt from the Touch Bar.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
C="$HOME/.cache/opencode-touchbar"
perm=$(cat "$C"/perm.*.txt 2>/dev/null | sort -t$'\t' -k4,4nr | head -1)
[ -z "$perm" ] && exit 0
sid=$(printf '%s' "$perm" | cut -f1)
rid=$(printf '%s' "$perm" | cut -f2)
case "${1:-}" in
  always) decision=always ;;
  reject) decision=reject ;;
  *) decision=once ;;
esac
__OPENCODE__ api post "/api/session/$sid/permission/$rid/reply" \
  --data "{\"decision\":\"$decision\"}" >/dev/null 2>&1
rm -f "$C"/perm.*.txt
exit 0
