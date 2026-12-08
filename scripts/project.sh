#!/bin/bash
# The project widget: which folder the bar is showing, plus how many others.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
all=$(bash "$DIR/merge.sh")
pick=$(bash "$DIR/pick.sh")
[ -z "$pick" ] && exit 0
n=$(printf '%s\n' "$all" | grep -c .)
name=$(printf '%s' "$pick" | cut -f1)
if [ "$n" -gt 1 ]; then printf '📁 %s +%s' "$name" "$((n - 1))"; else printf '📁 %s' "$name"; fi
exit 0
