/**
 * OpenCode -> Touch Bar bridge for MTMR.
 * Writes the state files MTMR widgets read (see items.json / README.md):
 *   state.txt, project.txt, projects.txt, allow.txt, deny.txt, pending
 */
import { readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"

const DIR = join(homedir(), ".cache", "opencode-touchbar")
const E = "\u001b"
const BUSY = ["busy", "thinking", "writing", "tool", "retry"]

type Mode = "idle" | "busy" | "thinking" | "writing" | "tool" | "done" | "failed" | "retry"

interface Session {
  sid: string
  project: string
  model: string
  mode: Mode
  label: string
  since: number
  duration: number
  tokensIn: number
  tokensOut: number
  chars: number
  seen: number
  created: number
  hydrated: number
}

// Short verbs only: the bar is a strip, not a terminal.
const VERB: Record<string, string> = {
  shell: "running",
  edit: "editing",
  write: "writing",
  patch: "editing",
  multi_edit: "editing",
  read: "reading",
  grep: "searching",
  glob: "searching",
  list: "listing",
  webfetch: "browsing",
  websearch: "searching",
  task: "agent",
  subagent: "agent",
  todowrite: "planning",
  skill: "skill",
  question: "asking",
}

const ICON: Record<string, string> = {
  running: "💻",
  editing: "✍️",
  writing: "✍️",
  reading: "📖",
  searching: "🔎",
  listing: "📁",
  browsing: "🌐",
  agent: "🤖",
  planning: "📋",
  skill: "🧩",
  asking: "❓",
  working: "⚙️",
}

const sessions = new Map<string, Session>()
let active = ""
let api: any
let pending: { sessionID: string; requestID: string; label: string } | undefined
// Something is waiting on the human: a permission prompt or a question.
let alert: { sessionID: string; at: number } | undefined

function oneLine(v: unknown): string {
  const s = String(v ?? "").split("\n")[0].trim()
  return s.length > 30 ? `${s.slice(0, 29)}…` : s
}

function summarize(tool: string): string {
  return VERB[tool] ?? "working"
}

function session(sid: string, touch = true): Session {
  let s = sessions.get(sid)
  if (!s) {
    s = {
      sid,
      project: "",
      model: "",
      mode: "idle",
      label: "",
      since: 0,
      duration: 0,
      tokensIn: 0,
      tokensOut: 0,
      chars: 0,
      seen: 0,
      created: Date.now(),
      hydrated: 0,
    }
    sessions.set(sid, s)
  }
  if (touch) s.seen = Date.now()
  return s
}

function better(a: Session, b: Session): boolean {
  const ab = BUSY.includes(a.mode)
  const bb = BUSY.includes(b.mode)
  if (ab !== bb) return ab
  return a.seen > b.seen
}

function projectList() {
  const groups = new Map<string, { name: string; busy: boolean; best: Session }>()
  for (const s of sessions.values()) {
    if (!s.project) continue
    const g = groups.get(s.project)
    if (!g) groups.set(s.project, { name: s.project, busy: BUSY.includes(s.mode), best: s })
    else if (better(s, g.best)) {
      g.best = s
      g.busy = BUSY.includes(s.mode)
    }
  }
  return [...groups.values()]
    .sort((a, b) => (a.busy === b.busy ? b.best.seen - a.best.seen : a.busy ? -1 : 1))
    .slice(0, 12)
    .map((g) => ({
      name: g.name,
      busy: g.busy,
      mode: g.best.mode,
      label: g.best.label,
      since: g.best.since,
      duration: g.best.duration,
      seen: g.best.seen,
    }))
}

// Each OpenCode server runs its own plugin instance, so each one publishes its
// own file; the MTMR scripts merge them (see scripts/merge.sh).
const INST = join(DIR, `inst.${process.pid}.${Date.now()}.txt`)
const PERM = join(DIR, `perm.${process.pid}.txt`)
const ALERT = join(DIR, `alert.${process.pid}.txt`)

function publish() {
  const now = Date.now()
  const list = projectList()
  const body = list
    .map((p) => [p.name, p.busy ? 1 : 0, p.mode, p.label, Math.round(p.since), p.duration, Math.round(p.seen)].join("\t"))
    .join("\n")
  try {
    writeFileSync(INST, body ? body + "\n" : "")
    if (pending) {
      writeFileSync(PERM, [pending.sessionID, pending.requestID, pending.label, now].join("\t") + "\n")
    } else {
      rmSync(PERM, { force: true })
    }
    if (alert) writeFileSync(ALERT, `${alert.sessionID}\t${alert.at}\n`)
    else rmSync(ALERT, { force: true })
  } catch {}
}

function sweep() {
  try {
    for (const f of readdirSync(DIR)) {
      if (!/^inst\.\d+\.\d+\.txt$/.test(f)) continue
      const path = join(DIR, f)
      if (Date.now() - statSync(path).mtimeMs > 60_000) rmSync(path, { force: true })
    }
  } catch {}
}

// Idle-but-open sessions never emit events, so seed them from the session list.
async function seedSessions() {
  if (!api?.session?.list) return
  try {
    const page = await api.session.list({ limit: 40 })
    const list: any[] = Array.isArray(page) ? page : (page?.data ?? [])
    const cutoff = Date.now() - 3 * 60 * 60_000
    for (const info of list) {
      const sid = info?.id
      const updated = info?.time?.updated ?? 0
      if (!sid || updated < cutoff) continue
      const s = session(sid, false)
      if (s.project) continue
      const dir = info?.location?.directory
      if (typeof dir !== "string") continue
      s.project = dir.replace(/\/+$/, "").split("/").pop() ?? ""
      if (info?.model?.id) s.model = String(info.model.id)
      s.tokensIn = info?.tokens?.input ?? 0
      s.tokensOut = info?.tokens?.output ?? 0
      s.hydrated = Date.now()
      if (!s.seen) s.seen = updated
    }
  } catch {}
}

function hydrate(s: Session) {
  if (!s.sid || Date.now() - s.hydrated < 10000) return
  s.hydrated = Date.now()
  void api?.session
    ?.get({ sessionID: s.sid })
    .then((info: any) => {
      const dir = info?.location?.directory
      if (typeof dir === "string") s.project = dir.replace(/\/+$/, "").split("/").pop() ?? ""
      if (info?.model?.id) s.model = String(info.model.id)
      if (info?.tokens) {
        s.tokensIn = info.tokens.input ?? 0
        s.tokensOut = info.tokens.output ?? 0
      }
    })
    .catch(() => {})
}

const plugin = {
  id: "touchbar.status",
  async setup(ctx: any) {
    api = ctx
    void seedSessions()
    publish()

    await ctx.tool.hook("execute.before", (e: any) => {
      const s = session(e.sessionID || active)
      s.mode = "tool"
      s.label = summarize(e.tool)
      s.since = Date.now()
      s.duration = 0
    })
    await ctx.tool.hook("execute.after", () => {
      const s = session(active)
      s.mode = "busy"
      s.label = ""
      s.since = Date.now()
    })

    const controller = new AbortController()
    void (async () => {
      for await (const e of ctx.event.subscribe({ signal: controller.signal })) {
        const d = e.data ?? {}
        const sid = d.sessionID
        if (!sid) continue
        active = sid
        const s = session(sid)
        hydrate(s)

        switch (e.type) {
          case "session.status":
            if (d.status?.type === "idle") {
              s.mode = "idle"
              s.since = 0
            } else if (d.status?.type === "retry") {
              s.mode = "retry"
              s.since = Date.now()
            } else if (s.mode === "idle" || s.mode === "done" || s.mode === "failed") {
              s.mode = "busy"
              s.since = Date.now()
            }
            break
          case "session.execution.started":
            s.seen = Date.now()
            s.mode = "busy"
            s.since = Date.now()
            s.duration = 0
            break
          case "session.reasoning.started":
            s.seen = Date.now()
            s.mode = "thinking"
            s.since = Date.now()
            break
          case "session.text.started":
            s.seen = Date.now()
            s.mode = "writing"
            s.since = Date.now()
            break
          case "session.text.delta":
            s.seen = Date.now()
            s.chars += String(d.delta ?? "").length
            break
          case "session.execution.succeeded":
            s.seen = Date.now()
            s.duration = s.since ? Math.round((Date.now() - s.since) / 1000) : 0
            s.mode = "done"
            s.since = 0
            break
          case "session.execution.failed":
            s.seen = Date.now()
            s.mode = "failed"
            s.since = 0
            break
          case "session.execution.interrupted":
            s.seen = Date.now()
            s.mode = "failed"
            s.since = 0
            break
          case "permission.asked":
            s.seen = Date.now()
            alert = { sessionID: sid, at: Date.now() }
            pending = {
              sessionID: sid,
              requestID: String(d.id ?? ""),
              label: oneLine(`${d.action ?? "action"} ${(d.resources ?? [])[0] ?? ""}`),
            }
            break
          case "form.created":
            s.seen = Date.now()
            alert = { sessionID: sid, at: Date.now() }
            break
          case "form.replied":
          case "form.cancelled":
            alert = undefined
            break
          case "permission.replied":
            pending = undefined
            alert = undefined
            s.mode = "busy"
            s.since = Date.now()
            break
          case "session.usage.updated":
            if (d.tokens) {
              s.tokensIn = d.tokens.input ?? s.tokensIn
              s.tokensOut = d.tokens.output ?? s.tokensOut
            }
            break
        }
      }
    })().catch(() => {})

    let ticks = 0
    const timer = setInterval(() => {
      for (const s of sessions.values()) {
        if (!BUSY.includes(s.mode) && Date.now() - Math.max(s.seen, s.created) > 6 * 60 * 60_000) {
          sessions.delete(s.sid)
        }
      }
      publish()
      if (++ticks % 20 === 0) sweep()
      if (ticks % 120 === 0) void seedSessions()
    }, 500)

    return () => {
      clearInterval(timer)
      controller.abort()
      try {
        rmSync(INST, { force: true })
        rmSync(PERM, { force: true })
        rmSync(ALERT, { force: true })
      } catch {}
    }
  },
}

export default plugin
