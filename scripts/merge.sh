#!/bin/bash
# One list of projects, shared by every widget and cached for a second.
#   1. live plugin instances  (~/.cache/opencode-touchbar/inst.*.txt)
#   2. the session DB, so an idle-but-open project still shows (30s cache)
# Columns: name  busy  mode  label  since(ms)  duration  seen(ms)
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
C="$HOME/.cache/opencode-touchbar"
DB="$HOME/.local/share/opencode/opencode.db"
DBF="$C/db-projects.cache"
OUT="$C/merged.cache"
mkdir -p "$C" 2>/dev/null
now=$(date +%s)
nowms=$(( now * 1000 ))

age() { local f="$1"; [ -s "$f" ] || { echo 999999; return; }; echo $(( now - $(stat -f %m "$f" 2>/dev/null || echo 0) )); }

# Six widgets ask at once; only the first computes, the rest read this.
if [ "$(age "$OUT")" -le 1 ]; then
  cat "$OUT" 2>/dev/null
  exit 0
fi

if [ "$(age "$DBF")" -gt 30 ]; then
  cut=$(( (now - 10800) * 1000 ))
  tmp="$DBF.$$"
  { /usr/bin/sqlite3 -separator '|' "file:$DB?mode=ro" \
      "select directory, time_updated from session_v2 where time_updated > $cut" 2>/dev/null |
      /usr/bin/awk -F'|' '{ n = $1; sub(/.*\//, "", n); print n "\t0\tidle\t\t0\t0\t" $2 }' >"$tmp" 2>/dev/null; } &&
    mv -f "$tmp" "$DBF" 2>/dev/null
  rm -f "$tmp" 2>/dev/null
fi

merged=$(
  {
    cat "$C"/inst.*.txt 2>/dev/null | /usr/bin/awk -F'\t' -v now="$nowms" 'NF>=7 && (now-$7) < 20000'
    cat "$DBF" 2>/dev/null
  } |
    /usr/bin/sort -t$'\t' -k2,2nr -k7,7nr |
    /usr/bin/awk -F'\t' '!seen[$1]++'
)

printf '%s\n' "$merged" >"$OUT.$$" 2>/dev/null && mv -f "$OUT.$$" "$OUT" 2>/dev/null
printf '%s\n' "$merged"
exit 0
