#!/bin/bash
# Installs the OpenCode Touch Bar widgets into MTMR and parks the native app.
set -euo pipefail
cd "$(dirname "$0")"

RUNTIME="$HOME/.local/share/opencode-touchbar"
CACHE="$HOME/.cache/opencode-touchbar"
ITEMS="$HOME/Library/Application Support/MTMR/items.json"
PLUGIN="$HOME/.config/opencode/plugins/opencode-touchbar.ts"
AGENT="$HOME/Library/LaunchAgents/com.opencode.touchbar.plist"
OPENCODE="$(command -v opencode || true)"
[ -n "$OPENCODE" ] || { echo "opencode not on PATH"; exit 1; }

command -v brew >/dev/null || { echo "Homebrew required"; exit 1; }
brew list --cask mtmr >/dev/null 2>&1 || brew install --cask mtmr

mkdir -p "$RUNTIME" "$CACHE" "$(dirname "$ITEMS")"
sed "s|__OPENCODE__|$OPENCODE|" scripts/limits.sh >"$RUNTIME/limits.sh"
sed "s|__OPENCODE__|$OPENCODE|" scripts/reply.sh >"$RUNTIME/reply.sh"
cp scripts/merge.sh scripts/pick.sh scripts/state.sh scripts/project.sh scripts/rows.sh scripts/select.sh scripts/perm.sh "$RUNTIME/"
chmod +x "$RUNTIME"/*.sh
cp opencode-touchbar.ts "$PLUGIN"

# left over from the single-writer version
rm -f "$CACHE"/{state.txt,project.txt,projects.txt,pending,allow.txt,deny.txt}

[ -f "$ITEMS" ] && cp "$ITEMS" "$ITEMS.bak"

node - "$ITEMS" "$RUNTIME" <<'JS'
const fs = require("node:fs")
const [, , itemsPath, runtime] = process.argv

const sh = (script, refresh, extra = {}, args = []) => ({
  type: "shellScriptTitledButton",
  refreshInterval: refresh,
  bordered: false,
  align: "right",
  source: { inline: [`/bin/bash "${runtime}/${script}"`, ...args].join(" ") },
  ...extra,
})
const tap = (trigger, args) => ({
  trigger,
  action: "shellScript",
  executablePath: "/bin/bash",
  shellArguments: args,
})
const rows = Array.from({ length: 6 }, (_, i) =>
  sh("rows.sh", 2, {
    bordered: true,
    width: 130,
    actions: [tap("singleTap", [`${runtime}/select.sh`, String(i)])],
  }, [String(i)]),
)

const items = [
  sh("state.sh", 0.5), // activity: one verb + seconds, coloured
  sh("project.sh", 1), // which folder the bar is showing
  sh("limits.sh", 60, {
    bordered: true,
    actions: [tap("singleTap", [`${runtime}/limits.sh`, "open"])],
  }),
  {
    type: "group",
    title: "📁",
    bordered: true,
    align: "right",
    items: [...rows, { type: "close", width: 60 }],
  },
  {
    ...sh("perm.sh", 0.5, {}, ["allow"]),
    actions: [tap("singleTap", [`${runtime}/reply.sh`, "allow"]), tap("longTap", [`${runtime}/reply.sh`, "always"])],
  },
  {
    ...sh("perm.sh", 0.5, {}, ["deny"]),
    actions: [tap("singleTap", [`${runtime}/reply.sh`, "reject"])],
  },
  { type: "timeButton", formatTemplate: "HH:mm", align: "right", width: 70 },
]

fs.writeFileSync(itemsPath, JSON.stringify(items, null, 2) + "\n")
console.log(`wrote ${itemsPath}`)
JS

launchctl bootout "gui/$(id -u)" "$HOME/Library/LaunchAgents/dev.opencodebar.plist" 2>/dev/null || true
mv "$HOME/Library/LaunchAgents/dev.opencodebar.plist" "$HOME/Library/LaunchAgents/dev.opencodebar.plist.disabled" 2>/dev/null || true
pkill -x OpenCodeBar 2>/dev/null || true

cat >"$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.opencode.touchbar</string>
  <key>ProgramArguments</key><array><string>/usr/bin/open</string><string>-a</string><string>MTMR</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST
launchctl bootout "gui/$(id -u)" "$AGENT" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$AGENT"

echo
echo "widgets  $ITEMS"
echo "scripts  $RUNTIME/*.sh"
echo "plugin   $PLUGIN"
