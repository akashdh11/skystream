// One watch party: a Durable Object that keeps its sockets while it sleeps and wakes for a message alone.
//
// After SkyStream Dev's party-worker/worker.js by Latrixz (GPL-3.0). What it says and hears stands in README.md.
//
// **What it writes.** A row written is what the free plan has least of. So whatever changes all the time (who loads, play,
// pause, the place) goes along on the sockets themselves, which keep up to 16 KB through a sleep and cost nothing. Written
// down is only what a socket can't hold (what plays, names, chat), and the rest every three minutes, for a restart of
// Cloudflare's.

import { DurableObject } from 'cloudflare:workers';
import { askHost, endsAt, heard, isSealed, join, KEEP_CHATS, leave, MAX_CHAT, MAX_WHO, newRoom, people, settleDue, take, view } from './room.js';
import { hashOf, refuse, unbase64 } from './common.js';

const SECRET = /^[A-Za-z0-9_-]{22,64}$/;
const MAX_MESSAGE = 12 * 1024;
const KEEP_EVERY_MS = 3 * 60_000;
/** Rows a room may write as it likes. From there on what it could do without is written every ten minutes. */
const SPARE_ROWS = 200;
const KEEP_LATER_MS = 10 * 60_000;
/** People that one room ever lets in, and films it ever plays. */
const MAX_PEOPLE = 40;
const MAX_FILMS = 100;
/**
 * How many messages at once, and one more after how many ms: a person, whatever connection it comes by, the chat of one, and
 * all of a room together.
 */
export const RATES = { member: [40, 10_000], chat: [5, 2_000], room: [300, 4_000] };

/** Takes one out of a bucket of [rate]. False when it is empty. */
export function draw(bucket, [most, refillMs], now) {
  bucket.left = Math.min(most, bucket.left + Math.max(0, now - bucket.at) / refillMs);
  bucket.at = now;
  if (bucket.left < 1) return false;
  bucket.left--;
  return true;
}
const full = ([most], now) => ({ left: most, at: now });

/** What a device says as it comes in, or null when that is none. */
export function helloOf(request) {
  const header = request.headers.get('x-hello');
  if (!header || header.length > 2_000) return null;
  try {
    const hello = JSON.parse(unbase64(header));
    if (!SECRET.test(hello.secret) || !isSealed(hello.who, MAX_WHO)) return null;
    if (hello.host !== undefined && !SECRET.test(hello.host)) return null;
    if (hello.make === true && hello.host === undefined) return null;
    return hello;
  } catch {
    return null;
  }
}

export class PartyRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.blockConcurrencyWhile(async () => {
      const kept = await ctx.storage.get(['room', 'chats']);
      this.room = kept.get('room') ?? null;
      this.chats = kept.get('chats') ?? [];
      const now = Date.now();
      let isWhole = false;
      // Awake again: what the sockets kept is newer.
      for (const ws of ctx.getWebSockets()) {
        const hot = ws.deserializeAttachment()?.room;
        if (!this.room || !hot || hot.seq < this.room.seq) continue;
        isWhole = true;
        const { media } = this.room;
        for (const [id, p] of Object.entries(hot.members)) p.who = this.room.members[id]?.who;
        this.room = { ...hot, media };
      }
      for (const ws of ctx.getWebSockets()) {
        const { id, rate } = ws.deserializeAttachment() ?? {};
        const me = this.room?.members[id];
        if (me && rate && !(me.rate?.at > rate.at)) me.rate = rate;
      }
      if (this.room && !isWhole) {
        // After a restart the rows are minutes old, and numbers that the apps have seen would come again: they pass over those.
        // So both go on from the room's age in ms, which is ahead of them: a room takes 300 messages at once and then one in 4 s.
        const age = now - this.room.createdAt;
        this.room.seq = Math.max(this.room.seq, age);
        this.room.chatN = this.room.chatKept = Math.max(this.room.chatN, this.chats.at(-1)?.n ?? 0, age);
      }
      // A restart cuts everybody off, and nobody says so.
      for (const [id, p] of Object.entries(this.room?.members ?? {})) {
        if (!p.online || ctx.getWebSockets(id).some((ws) => ws.deserializeAttachment()?.id)) continue;
        // The row is from before: that one may have come back since, said goodbye, or be gone for an hour.
        if (!isWhole) p.away = false;
        leave(this.room, id, now);
      }
    });
  }

  /** Whether a row may be written that the room could do without. */
  isSpare(now) {
    return this.room.rows < SPARE_ROWS || now - this.room.keptAt >= KEEP_LATER_MS;
  }

  /**
   * Writes [name] down. False when that can't be done, as when the day's rows are used up for everybody: then the party goes
   * on with what stands on the sockets. It holds back nothing that is said meanwhile.
   */
  async put(name, value) {
    try {
      await this.ctx.storage.put(name, value, { allowUnconfirmed: true });
      return true;
    } catch {
      return false;
    }
  }

  /** Keeps the room as it is: on the sockets, and [must] it be, in a row. False when it had to be and wasn't. */
  async keep(now, { must = false } = {}) {
    const isRow = must || (this.isSpare(now) && (this.room.emptyAt !== null || now - this.room.keptAt >= KEEP_EVERY_MS));
    const hasChats = isRow && this.room.chatKept < this.room.chatN;
    if (isRow) {
      this.room.rows += hasChats ? 2 : 1;
      this.room.keptAt = now;
      this.room.chatKept = this.room.chatN;
    }
    const members = Object.fromEntries(Object.entries(this.room.members).map(([id, { who, ...rest }]) => [id, rest]));
    const hot = { ...this.room, media: null, members };
    for (const ws of this.ctx.getWebSockets()) {
      const tag = ws.deserializeAttachment();
      if (tag) ws.serializeAttachment({ ...tag, room: hot });
    }
    if (hasChats) await this.put('chats', this.chats);
    return !isRow || (await this.put('room', this.room)) || !must;
  }

  async fetch(request) {
    const hello = helloOf(request);
    if (!hello) return refuse(400, 'hello');
    const now = Date.now();
    const id = (await hashOf(`member|${hello.secret}`)).slice(0, 16);
    const hostKey = hello.host === undefined ? null : await hashOf(`host|${hello.host}`);
    const isOver = this.room !== null && now >= endsAt(this.room);
    if (hello.make === true && (this.room === null || isOver)) {
      const room = { ...newRoom(hostKey, now), rows: 0, keptAt: now, people: 0, chatN: 0, chatKept: 0, rate: full(RATES.room, now) };
      try {
        await this.end();
        await this.ctx.storage.setAlarm(endsAt({ ...room, emptyAt: null }));
      } catch {
        // Without the alarm it would never end.
        return refuse(503, 'closed');
      }
      this.room = room;
    } else if (this.room === null || isOver) {
      return refuse(404, 'unknown');
    } else if (hello.make === true && hostKey !== this.room.hostKey) {
      return refuse(409, 'taken');
    }
    // A new name counts as a new one: each is a row.
    const isNew = this.room.members[id]?.who !== hello.who;
    if (isNew && this.room.people >= MAX_PEOPLE) return refuse(403, 'full');
    if (!join(this.room, id, { who: hello.who, isMaker: hostKey === this.room.hostKey }, now)) return refuse(403, 'full');
    if (isNew) this.room.people++;
    this.room.members[id].rate ??= full(RATES.member, now);
    // The same person, back before the old connection was seen to break.
    for (const ws of this.ctx.getWebSockets(id)) {
      ws.serializeAttachment(null);
      ws.close(4002, 'replaced');
    }
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server, [id]);
    server.serializeAttachment({ id, chat: full(RATES.chat, now) });
    settleDue(this.room, now);
    await this.keep(now, { must: isNew });
    this.say(server, { ...people(this.room, now), pass: request.headers.get('x-pass') });
    if (this.room.media !== null) this.say(server, this.media());
    this.say(server, { t: 'chats', list: this.chats });
    this.tell([people(this.room, now)], server);
    this.tell([]);
    return new Response(null, { status: 101, webSocket: client });
  }

  media() {
    return { t: 'media', m: this.room.m, media: this.room.media };
  }

  say(ws, msg) {
    try {
      ws.send(JSON.stringify(msg));
    } catch {
      // It is closing: webSocketClose comes.
    }
  }

  /** [first], then the room, to everybody but [but]. With [but] the room itself is left out. */
  tell(first, but) {
    const now = Date.now();
    const room = view(this.room, now);
    for (const ws of this.ctx.getWebSockets()) {
      const id = ws.deserializeAttachment()?.id;
      if (!id || ws === but) continue;
      for (const msg of first) this.say(ws, msg);
      if (!but) this.say(ws, { ...room, you: id });
    }
  }

  async webSocketMessage(ws, data) {
    const tag = ws.deserializeAttachment();
    if (!this.room || !tag?.id) return;
    const now = Date.now();
    const me = this.room.members[tag.id];
    if (!me) return;
    if (!draw(me.rate, RATES.member, now)) {
      // Nobody needs so many: a broken or a hostile app. It doesn't come back by itself, so it isn't shown as away either.
      me.away = false;
      ws.serializeAttachment(null);
      ws.close(4005, 'fast');
      return this.gone(tag.id, now);
    }
    // Kept through a sleep, whether the room changes or not.
    ws.serializeAttachment({ ...tag, rate: me.rate });
    if (typeof data !== 'string' || data.length > MAX_MESSAGE) return this.say(ws, { t: 'error', code: 'big' });
    let msg = null;
    try {
      msg = JSON.parse(data);
    } catch {
      // Nonsense shows as well that somebody is there.
    }
    // Answered first, and before anything else: its time is what is measured.
    if (msg?.t === 'time') this.say(ws, { t: 'time', c: msg.c, s: now });
    // Whoever speaks is there, and may leave, however much the others say.
    let isNews = heard(this.room, tag.id, now);
    if (settleDue(this.room, now)) isNews = true;
    if (msg?.t === 'bye') {
      ws.serializeAttachment(null);
      ws.close(1000, 'bye');
      return this.gone(tag.id, now, { forGood: true });
    }
    const isFast = !draw(this.room.rate, RATES.room, now);
    if (isFast) this.say(ws, { t: 'error', code: 'fast' });
    if (isFast || typeof msg !== 'object' || msg === null) {
      if (!isNews) return;
      await this.keep(now);
      return this.tell([]);
    }
    if (msg.t === 'chat') {
      if (!isSealed(msg.x, MAX_CHAT)) {
        this.say(ws, { t: 'error', code: 'big' });
      } else if (!draw(tag.chat, RATES.chat, now)) {
        this.say(ws, { t: 'error', code: 'fast' });
      } else {
        ws.serializeAttachment({ ...tag, rate: me.rate });
        const chat = { n: ++this.room.chatN, from: tag.id, at: now, x: msg.x };
        this.chats = [...this.chats, chat].slice(-KEEP_CHATS);
        if (this.room.rows < SPARE_ROWS) {
          this.room.rows++;
          this.room.chatKept = chat.n;
          await this.put('chats', this.chats);
        }
        await this.keep(now);
        for (const other of this.ctx.getWebSockets()) if (other.deserializeAttachment()?.id) this.say(other, { t: 'chat', ...chat });
      }
    }
    if (msg.t === 'media' && this.room.m >= MAX_FILMS) return this.say(ws, { t: 'error', code: 'fast' });
    const before = msg.t === 'media' ? structuredClone(this.room) : null;
    const done = take(this.room, tag.id, msg, now);
    if (done.ask && askHost(this.room, tag.id, now)) isNews = true;
    if (this.room.askedAt === now) {
      for (const host of this.ctx.getWebSockets(this.room.host)) this.say(host, { t: 'there' });
    }
    if (done.error) this.say(ws, { t: 'error', code: done.error });
    if (done.room || isNews) {
      if (!(await this.keep(now, { must: done.room === true && done.media === true }))) {
        // A film that isn't written down would be another one after the next sleep.
        this.room = before;
        await this.keep(now);
        this.say(ws, { t: 'error', code: 'closed' });
        return this.say(ws, { ...view(this.room, now), you: tag.id });
      }
      if (done.error && done.media) this.say(ws, this.media());
      this.tell(done.media && done.room ? [this.media()] : []);
    } else if (done.back) {
      if (done.media && this.room.media !== null) this.say(ws, this.media());
      this.say(ws, { ...view(this.room, now), you: tag.id });
    }
  }

  async gone(id, now, how) {
    leave(this.room, id, now, how);
    await this.keep(now);
    if (this.room.emptyAt !== null) {
      // One that rings too early sets itself anew: cheaper than a new one each time somebody drops out and returns.
      const rings = await this.ctx.storage.getAlarm();
      if (rings === null || rings > endsAt(this.room)) {
        // Else the one from the beginning rings, after twelve hours.
        await this.ctx.storage.setAlarm(endsAt(this.room)).catch(() => {});
      }
    }
    this.tell([]);
  }

  async webSocketClose(ws) {
    try {
      // The other half of the goodbye: without it the device waits for it.
      ws.close(1000);
    } catch {
      // Gone already.
    }
    const id = ws.deserializeAttachment()?.id;
    if (id && this.room) await this.gone(id, Date.now());
  }

  webSocketError(ws) {
    return this.webSocketClose(ws);
  }

  /** The room is over, or somebody came back meanwhile. */
  async alarm() {
    if (this.room === null) return;
    if (Date.now() >= endsAt(this.room)) return this.end();
    await this.ctx.storage.setAlarm(endsAt(this.room));
  }

  /** Nothing of a room is kept. */
  async end() {
    if (this.room === null) return;
    // First of all: if that fails the alarm rings again, and finds the room still there.
    await this.ctx.storage.deleteAll();
    for (const ws of this.ctx.getWebSockets()) {
      ws.serializeAttachment(null);
      ws.close(4003, 'over');
    }
    this.room = null;
    this.chats = [];
  }
}
