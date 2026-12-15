// The manager's hooks in OpenCode (S-275): what the Claude Code launch did with hooks, as an OpenCode plugin.
//   at a session's start: graphboard's memory overview, once, in the system prompt
//   on each message of yours: graphboard keeps your words as a note (so memory can cite them) and Cascode lists its
//   skills and their recent decisions; what they print is added to your message, hidden from the screen (synthetic)
// The hooks are the parts' own commands, given the Claude Code hook's JSON on stdin; a hook that fails adds nothing.
// From the environment (compose's agent): SUBSTRATE_GRAPHBOARD, AGENT_ROOT, CASCODE_BIN.
import { spawnSync } from "node:child_process"
import { randomBytes } from "node:crypto"

const env = process.env
const memory = `${env.AGENT_ROOT}/memory`
const graphboard = `${env.SUBSTRATE_GRAPHBOARD}/graphboard.py`

function run(cmd, args, input) {
  const r = spawnSync(cmd, args, { input, encoding: "utf8", timeout: 15000, env: { ...env, UV_OFFLINE: "1" } })
  if (r.status !== 0 || !r.stdout) return ""
  const out = r.stdout.trim()
  try {   // Claude Code's hook JSON (Cascode's): its additionalContext; plain text (graphboard's) as it is
    return JSON.parse(out)?.hookSpecificOutput?.additionalContext ?? out
  } catch {
    return out
  }
}

// OpenCode's part ids: prt_ + 6 bytes of time (ms * 4096 + a counter) in hex + 14 base62 characters; ascending, so
// the added part sorts after the message's own
let last = 0, counter = 0
function partID() {
  const now = Date.now()
  counter = now === last ? counter + 1 : 1
  last = now
  const hex = (BigInt(now) * 4096n + BigInt(counter)).toString(16).padStart(12, "0").slice(-12)
  const chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
  return "prt_" + hex + [...randomBytes(14)].map((b) => chars[b % 62]).join("")
}

export const SubstrateManager = async () => {
  const started = new Map()   // sessionID -> the session's opening context, fixed so the system prompt stays the same
  return {
    "experimental.chat.system.transform": async (input, output) => {
      if (!input.sessionID) return
      if (!started.has(input.sessionID))
        started.set(input.sessionID, run(graphboard, ["hook", "session", memory], ""))
      const text = started.get(input.sessionID)
      if (text) output.system.push(text)
    },
    "chat.message": async (input, output) => {
      const said = output.parts.filter((p) => p.type === "text" && !p.synthetic).map((p) => p.text).join("\n").trim()
      if (!said) return
      const event = JSON.stringify({ prompt: said, cwd: process.cwd(), hook_event_name: "UserPromptSubmit" })
      const added = [run(graphboard, ["hook", "prompt", memory], event),
                     env.CASCODE_BIN ? run(env.CASCODE_BIN, ["hook"], event) : ""].filter(Boolean).join("\n\n")
      if (added)
        output.parts.push({ id: partID(), sessionID: input.sessionID, messageID: output.message.id, type: "text",
                            text: added, synthetic: true })
    },
  }
}
