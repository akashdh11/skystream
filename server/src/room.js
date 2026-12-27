// The rules of a watch party, free of Cloudflare, so that they can be tested alone.
//
// Taken over from SkyStream Dev's party-worker/room.js by Latrixz (GPL-3.0) and changed: titles, names and chat come
// sealed, nobody beats, a device can say that it has no source, and only the host jumps or picks the film.
//
// A room holds what plays and how: whether it runs, and where it was at a moment of the server's clock. Nobody streams to
// anybody: each member plays the film from a source of their own and follows this.
//
// A sleeping room does nothing by itself. [nextDue] says when time alone brings something, the apps say `due` then, and
// [settleDue] looks at the server's own clock.

export const MAX_MEMBERS = 10;
/** So long everybody waits for one who loads. */
export const HOLD_MS = 30_000;
/** So often within HOLDS_WITHIN_MS; from then on that one catches up alone. */
export const MAX_HOLDS = 3;
export const HOLDS_WITHIN_MS = 5 * 60_000;
/** So long after the host is gone somebody else becomes it. */
export const HOST_GONE_MS = 60_000;
/** So long the host has to answer `there`, and so long after it was heard it isn't asked: nobody can wear it out by asking. */
export const ASK_MS = 10_000;
export const HEARD_MS = 30_000;
/** So long one who was away as the connection broke stays in the list. */
export const AWAY_MS = 10 * 60_000;
export const EMPTY_MS = 10 * 60_000;
export const LIFE_MS = 12 * 60 * 60_000;
export const MAX_WHO = 600;
export const MAX_MEDIA = 8_000;
export const MAX_CHAT = 2_400;
export const KEEP_CHATS = 50;

const SEALED = /^[A-Za-z0-9_-]+$/;
export const isSealed = (s, most) => typeof s === 'string' && s.length > 0 && s.length <= most && SEALED.test(s);
const isPlace = (n) => typeof n === 'number' && Number.isFinite(n) && n >= 0 && n < 1_000_000;

export function newRoom(hostKey, now) {
  return {
    hostKey, // a hash of what proves the one who made it
    host: null,
    hostGoneAt: null,
    askedAt: null, // when the host was asked whether it is there
    heardAt: 0, // when it last said anything
    everyone: true, // whether the others may pause and go on
    media: null, // sealed
    m: 0, // counts what plays, so that a late word about the last one isn't taken for this one
    hasBegun: false, // whether this one has ever run: before that nobody waits for anybody
    playing: false,
    pos: 0, // seconds, at [at]
    at: now,
    seq: 0,
    members: {}, // id -> { who, online, found, ready, none, away, quiet, slow, joined, holds, awayAt }
    waiting: {}, // id -> since
    createdAt: now,
    emptyAt: now,
  };
}

const online = (room) => Object.entries(room.members).filter(([, p]) => p.online);
/**
 * Whom the others see: everybody who is connected, and for a while whoever was away as the connection broke. A phone cuts an
 * app in the background off after seconds, and that one hasn't left. They are seen and nothing else: whatever is counted,
 * waited for or handed on asks [online]. Nothing rings when their time is over. The next state that goes out leaves them
 * out; as long as none does, the apps show them on.
 */
const seen = (room, now) => Object.entries(room.members).filter(([, p]) => p.online || now - p.awayAt < AWAY_MS);
const isHolding = (room) => Object.keys(room.waiting).length > 0;

export const positionAt = (room, now) =>
  room.playing && !isHolding(room) ? room.pos + Math.max(0, now - room.at) / 1000 : room.pos;

/** Moves the room's place up to now: before anything that drives it changes. */
function settle(room, now) {
  room.pos = positionAt(room, now);
  room.at = now;
}

/** Nobody at the controls: until that changes everybody may do what the host may. */
export function hostIdle(room) {
  const host = room.members[room.host];
  return !host?.online || host.away || host.quiet;
}

const mayLead = (room, id) => room.host === id || hostIdle(room);

export function view(room, now) {
  return {
    t: 'room',
    seq: room.seq,
    host: room.host,
    hostIdle: hostIdle(room),
    everyone: room.everyone,
    m: room.m,
    playing: room.playing,
    pos: positionAt(room, now),
    at: now,
    due: nextDue(room),
    members: seen(room, now).map(([id, p]) => ({
      id, found: p.found, ready: p.ready, none: p.none, waiting: id in room.waiting, away: p.away, slow: p.slow,
    })),
  };
}

export const people = (room, now) => ({ t: 'people', who: Object.fromEntries(seen(room, now).map(([id, p]) => [id, p.who])) });

/** Lets [id] in, for the first time or again. False when the room is full. */
export function join(room, id, { who, isMaker }, now) {
  const known = room.members[id];
  if (!known?.online && online(room).length >= MAX_MEMBERS) return false;
  settle(room, now);
  delete room.waiting[id];
  room.members[id] = {
    who, online: true, found: false, ready: false, none: false, away: false, quiet: false,
    slow: false, joined: known?.joined ?? now, holds: known?.holds ?? [], rate: known?.rate,
  };
  // The one who made the room is its first host, and the same one again after a break, but takes nothing back from
  // whoever has taken over since.
  if (room.host === id || (isMaker && room.host === null)) {
    room.host = id;
    room.hostGoneAt = room.askedAt = null;
  }
  room.emptyAt = null;
  room.seq++;
  return true;
}

export function leave(room, id, now, { forGood = false } = {}) {
  const p = room.members[id];
  if (!p) return;
  settle(room, now);
  delete room.waiting[id];
  if (forGood) delete room.members[id];
  else {
    p.online = false;
    if (p.away) {
      p.awayAt = now;
      // What was true of this film isn't of the next one, and that one can't say so.
      p.found = p.ready = p.none = p.slow = false;
    }
  }
  if (room.host === id) {
    // Back within a minute, after a break, and it is still the host.
    room.hostGoneAt = forGood ? now - HOST_GONE_MS : now;
    room.askedAt = null;
  }
  if (online(room).length === 0) room.emptyAt = now;
  room.seq++;
  settleDue(room, now);
}

/** Whatever [id] says shows that it is there. Returns whether the others see a difference. */
export function heard(room, id, now) {
  const p = room.members[id];
  if (!p) return false;
  if (room.host === id) room.heardAt = now;
  // Has to be kept and told even so: a room that sleeps meanwhile would take the host for gone.
  const isAnswer = room.host === id && room.askedAt !== null;
  if (isAnswer) room.askedAt = null;
  if (!p.quiet) {
    if (isAnswer) room.seq++;
    return isAnswer;
  }
  settle(room, now);
  p.quiet = false;
  if (room.host === id) room.hostGoneAt = null;
  room.seq++;
  return true;
}

/** Asks for the host's word. True when `there` has to go out. */
export function askHost(room, id, now) {
  if (room.host === id || room.askedAt !== null || now - room.heardAt < HEARD_MS || hostIdle(room)) return false;
  room.askedAt = now;
  room.seq++;
  return true;
}

/** The film runs for the first time: everybody who is there to watch and hasn't loaded it is waited for. */
function begin(room, now) {
  room.hasBegun = true;
  for (const [id, p] of online(room)) if (!p.ready && !p.none && !p.away && !p.quiet) room.waiting[id] = now;
}

const NOTHING = {};

/**
 * Takes one message of [id]. Returns what to do: `room`: everybody gets the room; `media`: what plays as well, before it;
 * `error`: that word to the sender, and with `back` the room as it is; `ask`: whether the host is still there.
 */
export function take(room, id, msg, now) {
  const me = room.members[id];
  if (!me?.online) return NOTHING;
  const late = { error: 'late', back: true, media: true };
  const refused = { error: 'rights', back: true, ask: true };
  switch (msg.t) {
    case 'media': {
      if (!mayLead(room, id)) return refused;
      if (!isSealed(msg.media, MAX_MEDIA)) return { error: 'big' };
      // Several reach the end of an episode together, and all say what follows.
      if (msg.after !== room.m) return late;
      settle(room, now);
      room.media = msg.media;
      room.m++;
      room.pos = isPlace(msg.pos) ? msg.pos : 0;
      room.playing = msg.playing === true;
      room.waiting = {};
      room.hasBegun = false;
      for (const [, p] of online(room)) {
        p.found = p.ready = p.none = p.slow = false;
        p.holds = [];
      }
      if (room.playing) begin(room, now);
      room.seq++;
      return { media: true, room: true };
    }
    case 'state': {
      if (msg.m !== room.m) return late;
      const leads = mayLead(room, id);
      if (!leads && (!room.everyone || typeof msg.playing !== 'boolean')) return refused;
      settle(room, now);
      if (typeof msg.playing === 'boolean') room.playing = msg.playing;
      if (leads && isPlace(msg.pos)) room.pos = msg.pos;
      if (room.playing && !room.hasBegun) begin(room, now);
      room.seq++;
      return { room: true };
    }
    case 'ready': {
      if (msg.m !== room.m || (me.ready && !(id in room.waiting))) return NOTHING;
      settle(room, now);
      me.found = me.ready = true;
      me.none = me.slow = false;
      delete room.waiting[id];
      room.seq++;
      return { room: true };
    }
    case 'found': {
      // It has a source, before anything runs; whether it is loaded says `ready`.
      if (msg.m !== room.m || me.found) return NOTHING;
      me.found = true;
      me.none = false;
      room.seq++;
      return { room: true };
    }
    case 'none': {
      if (msg.m !== room.m || me.none) return NOTHING;
      settle(room, now);
      me.none = true;
      me.found = me.ready = false;
      delete room.waiting[id];
      room.seq++;
      return { room: true };
    }
    case 'wait': {
      // Only one who had it playing: whoever comes late catches up alone.
      if (msg.m !== room.m || !me.ready || me.away || id in room.waiting) return NOTHING;
      settle(room, now);
      me.holds = me.holds.filter((at) => now - at < HOLDS_WITHIN_MS);
      if (me.holds.length >= MAX_HOLDS) {
        me.ready = false;
        me.slow = true;
      } else {
        me.holds.push(now);
        room.waiting[id] = now;
      }
      room.seq++;
      return { room: true };
    }
    case 'away': {
      if (typeof msg.on !== 'boolean' || me.away === msg.on) return NOTHING;
      settle(room, now);
      me.away = msg.on;
      if (msg.on) {
        delete room.waiting[id];
        me.ready = false;
      }
      room.seq++;
      return { room: true };
    }
    case 'everyone': {
      if (room.host !== id) return refused;
      if (typeof msg.on !== 'boolean' || room.everyone === msg.on) return NOTHING;
      room.everyone = msg.on;
      room.seq++;
      return { room: true };
    }
    case 'host':
      return { ask: true };
    default:
      return NOTHING;
  }
}

/** Does what time alone brings. Returns whether anything changed; `askedAt` is [now] when the host has to be asked. */
export function settleDue(room, now) {
  let changed = false;
  for (const [id, since] of Object.entries(room.waiting)) {
    if (now - since < HOLD_MS) continue;
    settle(room, now);
    delete room.waiting[id];
    const p = room.members[id];
    // May be out of reach: not waited for again until heard. Of the host, on whom more hangs, it is asked.
    if (room.host === id) room.askedAt ??= now;
    else p.quiet = true;
    p.ready = false; // Catches up alone, and can't hold everybody again before it has.
    changed = true;
  }
  if (room.askedAt !== null && now - room.askedAt >= ASK_MS) {
    room.askedAt = null;
    const host = room.members[room.host];
    if (host?.online) {
      settle(room, now);
      delete room.waiting[room.host];
      host.quiet = true;
      host.ready = false;
      room.hostGoneAt = now;
      changed = true;
    }
  }
  if (room.hostGoneAt !== null && now - room.hostGoneAt >= HOST_GONE_MS) {
    const next = online(room).filter(([id, p]) => id !== room.host && !p.quiet)
      .sort(([, a], [, b]) => a.away - b.away || a.joined - b.joined)[0];
    if (next) {
      room.host = next[0];
      room.hostGoneAt = null;
      changed = true;
    }
  }
  if (changed) room.seq++;
  return changed;
}

/** When [settleDue] next has something to do; null when time alone brings nothing. */
export function nextDue(room) {
  const times = Object.values(room.waiting).map((since) => since + HOLD_MS);
  if (room.askedAt !== null) times.push(room.askedAt + ASK_MS);
  if (room.hostGoneAt !== null && online(room).some(([id, p]) => id !== room.host && !p.quiet)) {
    times.push(room.hostGoneAt + HOST_GONE_MS);
  }
  return times.length === 0 ? null : Math.min(...times);
}

/** When the room is finished with: it has nothing that could still say so by itself. */
export const endsAt = (room) =>
  Math.min(room.createdAt + LIFE_MS, room.emptyAt === null ? Infinity : room.emptyAt + EMPTY_MS);
