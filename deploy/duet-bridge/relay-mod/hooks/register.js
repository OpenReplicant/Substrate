// duet-bridge relay (S-296, a draft). Load it in the Claude Code session whose Remote Control name is
// DUET_BRIDGE_REPLY_TO. A message that holds the line "[duet-bridge reply id=db-...]" is written to
// <spool>/<id>.json and kept out of the conversation; every other message passes through unchanged.
// duet_bridge.py accepts a reply only for a job it sent itself, so a stray message with a made-up id is ignored.

const MARKER = /^\s*\[duet-bridge reply id=(db-\d{8}-\d{6}-[0-9a-f]{6})\]\s*$/m

export function parseReply(text) {
  if (typeof text !== 'string') return null
  const m = MARKER.exec(text)
  if (!m) return null
  const rest = text.slice(m.index + m[0].length).replace(/^\r?\n/, '')
  return { id: m[1], text: rest.trim() }
}

export async function spoolDir($) {
  const own = await $.env.get('DUET_BRIDGE_SPOOL')
  if (own) return own
  const state = await $.env.get('DUET_BRIDGE_STATE')
  if (state) return state + '/inbox'
  const home = await $.env.get('HOME')
  return home + '/.local/state/duet-bridge/inbox'
}

export function register(on) {
  on('session.receive', async ($, e, next) => {
    const reply = parseReply(e.text)
    if (!reply) return next(e)
    const dir = await spoolDir($)
    const record = { id: reply.id, text: reply.text, origin: e.origin?.kind ?? null, received: await $.clock.now() }
    await $.fs.write(dir + '/' + reply.id + '.json', JSON.stringify(record))
    $.ui.log('filed the Duet reply to ' + reply.id)
    return { consumed: 'duet-bridge reply ' + reply.id }
  })
}
