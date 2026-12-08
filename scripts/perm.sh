#!/bin/bash
# Allow / deny button titles; empty when nothing is pending (row hides itself).
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
C="$HOME/.cache/opencode-touchbar"
now=$(date +%s)000
perm=$(cat "$C"/perm.*.txt 2>/dev/null | awk -F'\t' -v now="$now" 'NF>=4 && (now-$4) < 30000' | sort -t$'\t' -k4,4nr | head -1)
[ -z "$perm" ] && exit 0
case "${1:-allow}" in
  deny) printf '\033[30;41m✗ deny\033[0m' ;;
  *) printf '\033[30;42m✓ allow\033[0m' ;;
esac
exit 0
