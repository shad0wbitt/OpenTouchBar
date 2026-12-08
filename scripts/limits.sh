#!/bin/bash
# Real plan limits from OpenCode: 5H / weekly / monthly percentages.
# Cached 55s so the bar never blocks. `limits.sh open` opens the console page.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
C="$HOME/.cache/opencode-touchbar"
F="$C/limits.json"

if [ "${1:-}" = open ]; then
  url=$(sed -n 's/.*"usageURL":"\([^"]*\)".*/\1/p' "$F" 2>/dev/null)
  [ -n "$url" ] && /usr/bin/open "$url"
  exit 0
fi

mkdir -p "$C"
now=$(date +%s)
if [ ! -s "$F" ] || [ $(( now - $(stat -f %m "$F") )) -gt 55 ]; then
  __OPENCODE__ api get /api/experimental/usage/limits >"$F.tmp" 2>/dev/null && mv "$F.tmp" "$F"
fi

pct() {
  grep -o "\"$1\":{\"percent\":[0-9]*" "$F" 2>/dev/null | grep -o '[0-9]*$' | head -1
}
r=$(pct rolling)
w=$(pct weekly)
m=$(pct monthly)
[ -z "$r" ] && exit 0

if grep -q '"limited":true' "$F" 2>/dev/null; then
  printf '\033[30;41m5H %s%% W %s%% M %s%%\033[0m' "$r" "$w" "$m"
else
  printf '\033[36m5H %s%%\033[0m \033[37mW %s%% M %s%%\033[0m' "$r" "$w" "$m"
fi
exit 0
