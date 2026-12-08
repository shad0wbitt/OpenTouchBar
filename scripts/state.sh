#!/bin/bash
# The activity widget: one verb and seconds, coloured per state.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
set -u
C="$HOME/.cache/opencode-touchbar"
DIR="$(cd "$(dirname "$0")" && pwd)"
now=$(date +%s)000

# Something is waiting on the human, whichever project it belongs to.
alert=$(cat "$C"/alert.*.txt 2>/dev/null | awk -F'\t' -v now="$now" 'NF>=2 && (now-$2) < 600000' | sort -t$'\t' -k2,2nr | head -1)
perm=$(cat "$C"/perm.*.txt 2>/dev/null | awk -F'\t' -v now="$now" 'NF>=4 && (now-$4) < 600000' | sort -t$'\t' -k4,4nr | head -1)
if [ -n "$alert" ] || [ -n "$perm" ]; then
  # blink once a second so it catches the eye from any other app
  if [ $(( $(date +%s) % 2 )) -eq 0 ]; then
    printf '\033[30;41m\342\235\227 Agent needs you\033[0m'
  else
    printf '\033[37;41m\342\235\227 Agent needs you\033[0m'
  fi
  exit 0
fi

pick=$(bash "$DIR/pick.sh")
if [ -z "$pick" ]; then printf '💤 idle'; exit 0; fi

mode=$(printf '%s' "$pick" | cut -f3)
label=$(printf '%s' "$pick" | cut -f4)
since=$(printf '%s' "$pick" | cut -f5)
dur=$(printf '%s' "$pick" | cut -f6)
secs=0
[ "$since" != "0" ] && secs=$(( (now - since) / 1000 ))

frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
spin=${frames[$(( ($(date +%s) * 2) % 10 ))]}

icon="⚙️"
case "$label" in
  running) icon="💻" ;;
  editing | writing) icon="✍️" ;;
  reading) icon="📖" ;;
  searching) icon="🔎" ;;
  listing) icon="📁" ;;
  browsing) icon="🌐" ;;
  agent) icon="🤖" ;;
  planning) icon="📋" ;;
  skill) icon="🧩" ;;
  asking) icon="❓" ;;
  *) icon="⚙️" ;;
esac

case "$mode" in
  thinking) printf '\033[36m%s thinking %ss\033[0m' "$spin" "$secs" ;;
  writing) printf '\033[32m%s writing %ss\033[0m' "$spin" "$secs" ;;
  busy) printf '\033[36m%s working %ss\033[0m' "$spin" "$secs" ;;
  tool)
    case "$label" in
      running | editing | writing | reading | searching | listing | browsing | agent | planning | skill | asking | working) ;;
      *) label="working" ;;
    esac
    printf '\033[33m%s %s %ss\033[0m' "$icon" "$label" "$secs"
    ;;
  retry) printf '\033[30;43m⟳ retry\033[0m' ;;
  done) printf '\033[30;42m✅ done %ss\033[0m' "$dur" ;;
  failed) printf '\033[30;41m❌ failed\033[0m' ;;
  *) printf '💤 idle' ;;
esac
exit 0
