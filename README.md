# OpenTouchBar

Live OpenCode activity on the MacBook Pro Touch Bar.

```
📁 dsh +2 · ◌ thinking 7s · 5H 3% W 3% M 9% · 📁 · 19:24
```

![OpenTouchBar on a MacBook Pro Touch Bar, mid-session](docs/images/touchbar-in-action.jpg)

The bar is built from [MTMR](https://github.com/Toxblh/MTMR) widgets: a small
[OpenCode plugin](opencode-touchbar.ts) publishes what every session is doing to a handful of files,
and MTMR widgets render those files. Nothing polls the OpenCode server and nothing is sent off the
machine.

## Features

- **Activity, in one word** — `thinking`, `writing`, `running`, `editing`, `reading`, `searching`,
  `listing`, `browsing`, `agent`, `planning`, `skill`, `asking`, `working`, plus elapsed seconds.
  Coloured per state (cyan thinking, green writing, yellow tool work, green "done", red "failed").
- **Per-project** — every session is tracked separately; the widget shows the project you selected or
  the busiest one, with `📁 name +N` when other projects are open.
- **Project list in a group** — one row per folder, `●` busy, `✓` selected; tap a row to switch the
  bar to that project, `close` returns.
- **Real plan limits** — `5H 3% W 3% M 9%` from OpenCode's own
  `GET /api/experimental/usage/limits`, red when a window reports `limited`; tap opens the console
  activity page.
- **"Agent needs you"** — a blinking red alert that overrides the bar whenever OpenCode asks for a
  permission or the model asks a question, no matter which app you are in.
- **Allow / Deny from the bar** — two buttons that only appear while a permission prompt is open;
  tap to allow once, long-press to always allow, tap Deny to reject.
- **No Escape button** — 2016–2020 Touch Bar models with a physical Esc key don't need one.

## Requirements

- A MacBook Pro with a Touch Bar (macOS 12 or later)
- [MTMR](https://github.com/Toxblh/MTMR) 0.28+ (`brew install --cask mtmr`)
- [OpenCode](https://opencode.ai) with the plugin API (2.x), installed and on `PATH`
- Homebrew, and Accessibility permission for MTMR (needed for any MTMR widget to draw)

## Install

```sh
git clone https://github.com/shad0wbitt/OpenTouchBar
cd OpenTouchBar
bash install-mtmr.sh
```

The installer:

1. installs MTMR if it is missing,
2. deploys the helper scripts to `~/.local/share/opencode-touchbar/`,
3. installs the OpenCode plugin to `~/.config/opencode/plugins/opencode-touchbar.ts`,
4. writes the widget layout to `~/Library/Application Support/MTMR/items.json`
   (the previous file is kept as `items.json.bak`),
5. registers a LaunchAgent (`com.opencode.touchbar`) that starts MTMR at login.

OpenCode loads the plugin from its global config directory, so it applies to every project, and the
bar appears as soon as an OpenCode server is running — terminal TUI or desktop app.

## Widgets

| Slot | Script | Refresh | What it shows |
|---|---|---|---|
| activity | `scripts/state.sh` | 0.5 s | selected/busiest project: verb + seconds, or the alert |
| project | `scripts/project.sh` | 1 s | `📁 name +N` |
| limits | `scripts/limits.sh` | 60 s | `5H x% W y% M z%`, tap opens the console page |
| group `📁` | `scripts/rows.sh N` | 2 s | one row per project, tap → `scripts/select.sh N` |
| allow / deny | `scripts/perm.sh allow\|deny` | 0.5 s | hidden until a permission prompt exists; tap → `scripts/reply.sh` |
| clock | — | — | MTMR's `timeButton` |

Three helpers do the bookkeeping:

- `scripts/merge.sh` builds the project list from two sources: live plugin instances
  (`~/.cache/opencode-touchbar/inst.<pid>.*.txt`, 20 s freshness) and the session database
  (`session_v2`, last 3 hours, 30 s cache). That is why an idle-but-open project still appears.
- `scripts/pick.sh` returns the row for the selected project (file `selected`), else the best one:
  busy first, then most recently active.
- `scripts/state.sh` decides what the activity widget says, including the permission/alert override.

## How it works

```
OpenCode server
  └─ plugin (opencode-touchbar.ts)              one instance per server
       ├─ tool.execute.before/after            → the verb ("running", "editing", …)
       ├─ session.* events                     → thinking / writing / busy / done / failed
       ├─ permission.asked, form.created        → "Agent needs you" + pending prompt
       └─ writes ~/.cache/opencode-touchbar/
            inst.<pid>.*.txt                   project rows
            perm.<pid>.txt                     pending permission (session, request, action)
            alert.<pid>.txt                    "needs you"
MTMR widgets
  └─ scripts/*.sh read those files every refresh and print one line
```

State files live in `~/.cache/opencode-touchbar/`:

| File | Written by | Read by |
|---|---|---|
| `inst.<pid>.*.txt` | plugin | `merge.sh` |
| `perm.<pid>.txt`, `alert.<pid>.txt` | plugin | `state.sh`, `perm.sh`, `reply.sh` |
| `selected` | `select.sh` (on a row tap) | `pick.sh` |
| `db-projects.cache`, `merged.cache` | `merge.sh` | all widgets |

## How MTMR runs these widgets

Useful if you want to change the layout (`~/Library/Application Support/MTMR/items.json`) or write
your own widget:

- A `shellScriptTitledButton` runs its `source.inline` string through `$SHELL -c` and renders
  **stdout** as its title. Arguments must be outside the quotes:
  `/bin/bash "…/rows.sh" 0`, not `/bin/bash "…/rows.sh 0"`.
- `refreshInterval` is in seconds (fractions allowed) and **also a kill timer**: a script that runs
  longer than its interval is terminated, and if it printed nothing while failing, MTMR renders the
  literal text `error`. These scripts therefore always end with `exit 0` and export a `PATH` of
  `/usr/bin:/bin:/usr/sbin:/sbin` (MTMR is started by `launchd`, so it does not inherit your shell
  environment).
- Empty output **collapses the widget** (`hidesEmptyOutput`), which is how the allow/deny buttons and
  unused project rows disappear without touching the preset.
- ANSI SGR codes in the output are parsed: `\033[36m` colours the text, `\033[30;41m` paints the
  button background and makes the text black. Only the 16 basic colours are supported.
- `actions` are per item: `{"trigger": "singleTap", "action": "shellScript", "executablePath":
  "/bin/bash", "shellArguments": ["…/select.sh", "0"]}`. `longTap` is used for "always allow".
- A `group` opens a sub-bar with its own `items`; `{"type": "close"}` inside it is an explicit way
  back, since closing by tapping empty space is easy to miss.
- MTMR's **Customize Touch Bar…** editor rewrites the preset with its own serializer and drops
  action buttons and the clock. Use *Edit Preset File…* (or edit `items.json` directly) and re-run
  `install-mtmr.sh` if something is lost.

## Screenshots

| Layout in MTMR | A widget's script | Close up |
|---|---|---|
| ![MTMR layout editor showing the installed preset](docs/images/mtmr-layout.png) | ![Shell script button running state.sh](docs/images/mtmr-shell-button.png) | ![Touch Bar close up](docs/images/touchbar-closeup.jpg) |

## Editing / customising

| Change | Where |
|---|---|
| Layout, order, widths, adding widgets | `~/Library/Application Support/MTMR/items.json` |
| Regenerate the default layout | `install-mtmr.sh` |
| Verbs, colours, spinner, alert text | `scripts/state.sh` |
| What counts as a project | `scripts/merge.sh` |
| Limits endpoint or colours | `scripts/limits.sh` |
| Session → state mapping | `opencode-touchbar.ts` (`VERB`, event switch) |

## Privacy

- The plugin reads OpenCode's own event stream and session records; it writes only the plain-text
  files listed above, on your machine.
- No prompts, responses, file contents or credentials are copied — only project folder names, a
  verb, a duration, token totals and the pending action's name.
- No network access, except `limits.sh` calling OpenCode's **local** API for your plan percentages
  and `open` opening the console URL when you tap the limits widget.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| A widget shows the word `error` | script printed nothing and exited non-zero — run it by hand: `bash ~/.local/share/opencode-touchbar/state.sh` |
| Widgets stuck on a placeholder | MTMR lost Accessibility, or the script path is wrong: check `items.json` |
| Nothing on the bar at all | MTMR is not running (`open -a MTMR`) or the OpenCode plugin is not loaded (`ls ~/.cache/opencode-touchbar`) |
| A project is missing from the list | it has had no session activity in the last 3 hours (`merge.sh` window) |
| Layout lost after using the customizer | re-run `install-mtmr.sh` |
| Alert never clears | the prompt was answered elsewhere; stale files expire after 10 minutes |

## Contributing

Issues and pull requests are welcome. The whole surface is small on purpose: one OpenCode plugin that
publishes state, and shell scripts that render it for MTMR.

### Repo layout

| Path | What it is |
|---|---|
| `opencode-touchbar.ts` | OpenCode plugin: tracks sessions, writes `inst.*` / `perm.*` / `alert.*` |
| `scripts/merge.sh` | build one project list (live instances + session DB, cached) |
| `scripts/pick.sh` | selected project, else the busiest one |
| `scripts/state.sh` | activity widget and the "Agent needs you" alert |
| `scripts/project.sh`, `rows.sh`, `select.sh` | project widget and the group |
| `scripts/perm.sh`, `reply.sh` | permission buttons and the API call behind them |
| `scripts/limits.sh` | plan limits widget |
| `install-mtmr.sh` | deploys scripts, plugin, preset and the login agent |

### Develop and test without committing

1. Clone the repo and run the installer once: `bash install-mtmr.sh`.
2. Edit scripts in the repo, then copy just the one you are testing:
   `cp scripts/state.sh ~/.local/share/opencode-touchbar/` — MTMR picks it up at the next refresh.
3. Run any widget by hand; it is just stdout:

   ```sh
   bash scripts/state.sh | cat -v      # shows the ANSI colour codes
   bash scripts/merge.sh               # the merged project list, tab separated
   bash scripts/rows.sh 0              # one group row
   ```

   Test them the way MTMR runs them, with a minimal environment:

   ```sh
   env -i HOME="$HOME" PATH=/usr/bin:/bin /bin/bash scripts/state.sh
   ```
4. Plugin changes: copy `opencode-touchbar.ts` to `~/.config/opencode/plugins/` — OpenCode reloads it.
   Errors show up in `~/.local/share/opencode/log/*.log` as `failed to load plugin`.
5. Preset changes: edit `~/Library/Application Support/MTMR/items.json` and MTMR reloads on save.

There is no test framework: a widget "test" is running the script and checking the line it prints —
with no sessions, with one busy session, and with a pending permission.

### Adding a widget

1. Write a script under `scripts/` that prints exactly one line (or nothing).
2. Follow the script contract, or MTMR will render the word `error`:
   - `export PATH="/usr/bin:/bin:/usr/sbin:/sbin"` at the top — MTMR is started by `launchd`;
   - print to stdout, never to stderr;
   - `exit 0` on every path, and print nothing to hide the widget;
   - finish well inside the `refreshInterval` you choose (MTMR kills slow scripts).
3. Add the item to the `items` array in `install-mtmr.sh`, then re-run it.
4. Document the widget in the table above and in the README section on MTMR behaviour if it uses a
   new trick (colours, `actions`, `group`, `close`).

### Adding a verb or a state

- New tool → one word: add it to `VERB` (and `ICON`) in `opencode-touchbar.ts`, and to the `case` in
  `scripts/state.sh` (that file whitelists verbs so raw command text can never reach the bar).
- New session phase → handle the event in the plugin's switch, then add the mode to `state.sh`.
- Another client (not OpenCode) → emit the same file format from anything: `name`, `busy`, `mode`,
  `label`, `since`, `duration`, `seen`, tab separated. `merge.sh` does not care who wrote it.

### Conventions

- Bash: portable macOS tools only, no `jq`/Python dependency, quote everything, keep files under
  ~60 lines; the scripts run every second, so avoid launching heavy processes.
- TypeScript: no npm dependencies, `node:` builtins only, keep the no-secret/no-path rule.
- Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`). One logical change per commit.
- Never commit machine-specific data: absolute paths, hostnames, usernames, tokens, `items.json`
  backups, logs or anything from `~/.cache/opencode-touchbar/`.

### Pull requests

1. Fork, branch from `main` (`feat/limits-reset-time`), keep the diff small.
2. Say what you verified and how — a widget change needs the three states above (idle, busy,
   permission), because the Touch Bar itself cannot be unit-tested.
3. If you touched `items.json` output, include the old/new item JSON that changes.
4. Screenshots are welcome but redact project names and anything else you consider private.
5. Do not bump versions or reformat unrelated files.

### Reporting an issue

Include: macOS version, MTMR version (`brew list --cask mtmr`), OpenCode version, which widget is
wrong, and the raw output of that script:

```sh
bash ~/.local/share/opencode-touchbar/state.sh | cat -v
ls -la ~/.cache/opencode-touchbar
```

Redact paths, project names and anything from your sessions before pasting.

### Conduct

Be decent and specific. Bug reports about "it doesn't work" are fine; the output above makes them
actionable. No harassment, no publishing other people's data.

## Uninstall

```sh
launchctl bootout "gui/$(id -u)" ~/Library/LaunchAgents/com.opencode.touchbar.plist
rm ~/Library/LaunchAgents/com.opencode.touchbar.plist
rm ~/.config/opencode/plugins/opencode-touchbar.ts
rm -rf ~/.local/share/opencode-touchbar ~/.cache/opencode-touchbar
rm "$HOME/Library/Application Support/MTMR/items.json"   # or restore items.json.bak
```

## License

MIT — see [LICENSE](LICENSE).
