// Sync: a space is one sealed log. A device hangs on what it has to tell and gets what came since it last asked. Nothing is
// merged here, and nothing can be read here. What is said stands in README.md.

import { answer, hashOf, refuse } from './common.js';
import { allowed, dayOf, guess, guessedOut, guessesOf, hasRoom, limited, mayGuess, PER_ADDRESS, rowsOf } from './limits.js';

/** Letters of one bundle, and of one part of a full copy. */
export const MAX_ADD = 48_000;
export const MAX_PART = 250_000;
export const MAX_PARTS = 3;
/** The log is full from here on, and gets long from there. */
export const TAIL_FULL = 96_000;
const TAIL_LONG = 48_000;
/** Rows that one space may write on a day. */
export const SPACE_ROWS = 300;
/** Days without use until a space goes; less for one that was never used for long; and until one goes that has one device. */
const UNUSED_DAYS = 180;
const SHORT_DAYS = 30;
const LONG_USE = 14;
const LONELY_DAYS = 7;
/** Days after which a device that only reads leaves a trace: well before SHORT_DAYS. */
const TRACE_DAYS = 10;
export const PAIR_MS = 10 * 60_000;
const MAX_PAIR = 400;

/** Sealed pieces, one or several with a dot between them. */
const isSealed = (s, most) => typeof s === 'string' && s.length > 0 && s.length <= most && /^[A-Za-z0-9_.-]+$/.test(s);
const isNumber = (n) => Number.isInteger(n) && n >= 0;

async function bodyOf(request, most) {
  if (Number(request.headers.get('content-length') ?? 0) > most) return null;
  const text = await request.text();
  if (text.length > most) return null;
  try {
    const body = JSON.parse(text);
    return typeof body === 'object' && body !== null ? body : {};
  } catch {
    return {};
  }
}

const tokenOf = async (request) => {
  const token = /^Bearer ([A-Za-z0-9_-]{32,64})$/.exec(request.headers.get('authorization') ?? '')?.[1];
  return token === undefined ? null : hashOf(`token|${token}`);
};

// How an entry of the log begins. A number that is bound comes as a real one, which SQLite would write as "2.0".
const head = (n) => `'|' || CAST(${n} AS INTEGER) || ':'`;
// The log behind ?after: all of it for who knows less than the full copy.
const NEWS = `CASE WHEN ?3 >= n THEN '' WHEN ?3 <= upto THEN tail
  ELSE substr(tail, instr(tail, ${head('?3 + 1')})) END AS news`;
const SEEN = `n, upto, copy, parts, shared, used, length(tail) AS size, ${NEWS}`;

/** Whether the address [who] may still write on that day. */
const HAS_ROWS = (day, who, most) => `coalesce((SELECT counts.n FROM counts WHERE day = ${day} AND who = ${who}), 0) < ${most}`;

const bundlesOf = (news) =>
  news.split('|').slice(1).map((entry) => {
    const [n, at, body] = entry.split(':');
    return { n: Number(n), at: Number(at), body };
  });

/** The answer to a device that knows all up to [after], from its [row]; [own] is the number of what it just told. */
async function told(env, id, row, after, own) {
  const out = { n: row.n, new: bundlesOf(row.news).filter((bundle) => bundle.n !== own) };
  if (row.shared === 0) out.alone = true;
  if (row.size >= TAIL_LONG) out.pack = true;
  if (after < row.upto && row.parts > 0) {
    const { results } = await env.DB.prepare('SELECT body FROM parts WHERE space = ? AND copy = ? ORDER BY k').bind(id, row.copy).all();
    // Another device has written a newer one in this very moment: ask again.
    if (results.length !== row.parts) return null;
    out.full = { upto: row.upto, parts: results.map((part) => part.body) };
  }
  return out;
}

const read = (env, id, token, after) =>
  env.DB.prepare(`SELECT ${SEEN} FROM spaces WHERE id = ?1 AND token = ?2`).bind(id, token, after).first();

export async function sync(request, env, id, now) {
  const token = await tokenOf(request);
  if (token === null) return refuse(401, 'token');
  if (request.method === 'DELETE') return forget(env, id, token);
  if (request.method !== 'POST') return refuse(405, 'method');
  const body = await bodyOf(request, MAX_PARTS * (MAX_PART + 10) + 1_000);
  if (body === null) return refuse(413, 'big');
  const { after, add, full } = body;
  if (!isNumber(after) || (add !== undefined && full !== undefined)) return refuse(400, 'form');
  if (add !== undefined && !isSealed(add, MAX_ADD)) return refuse(413, 'big');
  const day = dayOf(now);
  const address = await rowsOf(env, request, now);
  if (body.make === true) {
    const refused = await make(request, env, id, token, now);
    if (refused) return refused;
  }
  let own;
  let row;
  let isKept = false;
  if (full !== undefined) {
    if (!isNumber(full?.upto) || !Array.isArray(full.parts) || full.parts.length === 0) return refuse(400, 'form');
    if (full.parts.length > MAX_PARTS || !full.parts.every((part) => isSealed(part, MAX_PART))) return refuse(413, 'big');
    isKept = await copied(env, id, token, full, address.who, day);
    if (isKept) await address.wrote(1 + full.parts.length);
  } else if (add !== undefined) {
    row = await env.DB.prepare(`UPDATE spaces SET tail = tail || ${head('n + 1')} || CAST(?4 AS INTEGER) || ':' || ?5, n = n + 1,
        writes = CASE WHEN used = ?6 THEN writes + 1 ELSE 1 END, used = ?6
      WHERE id = ?1 AND token = ?2 AND length(tail) < ?7 AND (used < ?6 OR writes < ?8)
        AND ${HAS_ROWS('?6', '?9', '?10')}
      RETURNING ${SEEN}`)
      .bind(id, token, after, now, add, day, TAIL_FULL, SPACE_ROWS, address.who, PER_ADDRESS.row).first();
    own = row?.n;
    if (row) await address.wrote(1);
  }
  for (let i = 0; i < 3; i++) {
    row ??= await read(env, id, token, after);
    if (row === null) return refuse(404, 'gone');
    // Who has just left a full copy knows that one, and not a newer one that came right behind it.
    const out = await told(env, id, row, isKept ? Math.max(after, full.upto, 1) : after, own);
    if (out !== null) {
      if (isKept) out.kept = true;
      if (add !== undefined && own === undefined) return row.size >= TAIL_FULL ? refuse(409, 'pack', out) : limited(now, out);
      // Without `kept` one as new is there already, and stays.
      if (full !== undefined && !isKept && (row.parts === 0 || row.upto < full.upto)) {
        if (row.n < full.upto) return refuse(400, 'form', out);
        // Somebody has told something meanwhile that this one doesn't know.
        if (row.parts === 0 && full.upto < row.n) return refuse(409, 'pack', out);
        return row.shared === 0 && full.parts.length > 1 ? refuse(413, 'alone', out) : limited(now, out);
      }
      if (own === undefined && day - row.used >= TRACE_DAYS) {
        await env.DB.prepare('UPDATE spaces SET used = ?, writes = 1 WHERE id = ?').bind(day, id).run();
      }
      return answer(out);
    }
    row = null;
  }
  return refuse(503, 'busy');
}

/** Makes the space, or says why not. The same device asking twice has made it once. */
async function make(request, env, id, token, now) {
  const there = await env.DB.prepare('SELECT token FROM spaces WHERE id = ?').bind(id).first();
  if (there) return there.token === token ? null : refuse(409, 'taken');
  if (!(await hasRoom(env, now))) return refuse(507, 'full');
  if (!(await allowed(env, request, 'space', now))) return limited(now);
  const day = dayOf(now);
  await env.DB.prepare(`INSERT INTO spaces (id, token, made, used, writes, shared, n, upto, copy, parts, tail)
      VALUES (?1, ?2, ?3, ?3, 1, 0, 0, 0, '', 0, '') ON CONFLICT (id) DO NOTHING`).bind(id, token, day).run();
  return null;
}

/**
 * Puts a full copy in the place of the last one and cuts what it knows out of the log, all in one step. It takes a number
 * of its own when the log holds nothing yet. An older copy than the one there changes nothing. A space that no second
 * device has joined holds one part.
 */
async function copied(env, id, token, { upto, parts }, who, day) {
  const copy = crypto.randomUUID();
  const own = "EXISTS (SELECT 1 FROM spaces WHERE id = ?1 AND copy = ?3)";
  const [space] = await env.DB.batch([
    env.DB.prepare(`UPDATE spaces SET
        tail = CASE WHEN n > ?3 THEN substr(tail, instr(tail, ${head('?3 + 1')})) ELSE '' END,
        n = max(n, 1), upto = max(?3, 1), copy = ?4, parts = ?5,
        writes = CASE WHEN used = ?6 THEN writes + 1 + ?5 ELSE 1 + ?5 END, used = ?6
      WHERE id = ?1 AND token = ?2 AND n >= ?3 AND (upto < ?3 OR n = 0) AND (shared = 1 OR ?5 = 1) AND (used < ?6 OR writes < ?7)
        AND ${HAS_ROWS('?6', '?8', '?9')}
      RETURNING n`).bind(id, token, upto, copy, parts.length, day, SPACE_ROWS, who, PER_ADDRESS.row),
    ...parts.map((part, k) =>
      env.DB.prepare(`INSERT INTO parts (space, k, copy, body) SELECT ?1, ?2, ?3, ?4 WHERE ${own}
        ON CONFLICT (space, k) DO UPDATE SET copy = excluded.copy, body = excluded.body`).bind(id, k, copy, part)),
    env.DB.prepare(`DELETE FROM parts WHERE space = ?1 AND k >= ?2 AND ${own}`).bind(id, parts.length, copy),
  ]);
  return space.results.length > 0;
}

/** "Stop syncing" and "New code": all of it goes at once. */
async function forget(env, id, token) {
  const [gone] = await env.DB.batch([
    env.DB.prepare('DELETE FROM spaces WHERE id = ? AND token = ? RETURNING id').bind(id, token),
    env.DB.prepare('DELETE FROM parts WHERE space = ?1 AND NOT EXISTS (SELECT 1 FROM spaces WHERE id = ?1)').bind(id),
  ]);
  return gone.results.length === 0 ? refuse(404, 'gone') : answer({});
}

/** The short code: a device of the space leaves the sealed secret, another takes it, once. */
export async function pair(request, env, id, isTaking, now) {
  if (request.method !== 'POST') return refuse(405, 'method');
  const guesses = await guessesOf(env, request, now);
  const { day, who } = guesses;
  if (isTaking) {
    const { isOver, results: [taken] } = await guess(env, guesses, 'NOT EXISTS (SELECT 1 FROM pairs WHERE id = ?3 AND until > ?4)', [id, now],
      env.DB.prepare(`DELETE FROM pairs WHERE id = ?1 AND until > ?2 AND ${mayGuess('?3', '?4')} RETURNING space, body`).bind(id, now, day, who));
    if (taken.length === 0) return isOver ? guessedOut() : refuse(404, 'unknown');
    await env.DB.prepare('UPDATE spaces SET shared = 1 WHERE id = ? AND shared = 0').bind(taken[0].space).run();
    return answer({ body: taken[0].body });
  }
  const token = await tokenOf(request);
  if (token === null) return refuse(401, 'token');
  const body = await bodyOf(request, MAX_PAIR + 200);
  if (!isSealed(body?.body, MAX_PAIR) || typeof body.space !== 'string') return refuse(400, 'form');
  const until = now + PAIR_MS;
  const address = await rowsOf(env, request, now);
  const mayWrite = `(used < ?1 OR writes < ?2) AND ${HAS_ROWS('?1', '?3', '?4')}`;
  const limits = [day, SPACE_ROWS, address.who, PER_ADDRESS.row];
  const mine = `EXISTS (SELECT 1 FROM spaces WHERE id = ?4 AND token = ?5 AND (used < ?1 OR writes < ?6) AND ${HAS_ROWS('?1', '?7', '?8')})`;
  // Counted as three rows: leaving it, taking it, and this count. Whatever isn't left is a guess: no answer tells for nothing
  // whether a code is there.
  const { isOver, results: [left] } = await guess(env, guesses, `(EXISTS (SELECT 1 FROM pairs WHERE id = ?3) OR NOT ${mine})`,
    [id, body.space, token, SPACE_ROWS, address.who, PER_ADDRESS.row],
    env.DB.prepare(`INSERT INTO pairs (id, space, until, body)
        SELECT ?5, id, ?6, ?7 FROM spaces WHERE id = ?8 AND token = ?9 AND ${mayWrite} AND ${mayGuess('?1', '?10')}
        ON CONFLICT (id) DO NOTHING RETURNING until`).bind(...limits, id, until, body.body, body.space, token, who),
    env.DB.prepare(`UPDATE spaces SET writes = CASE WHEN used = ?1 THEN writes + 3 ELSE 3 END, used = ?1
        WHERE id = ?5 AND token = ?6 AND ${mayWrite} AND EXISTS (SELECT 1 FROM pairs WHERE id = ?7 AND space = ?5 AND until = ?8)`)
      .bind(...limits, body.space, token, id, until));
  if (left.length > 0) {
    await address.wrote(3);
    return answer({ until });
  }
  if (isOver) return guessedOut();
  if ((await read(env, body.space, token, 0)) === null) return refuse(404, 'gone');
  return (await env.DB.prepare('SELECT 1 FROM pairs WHERE id = ?').bind(id).first()) ? refuse(409, 'taken') : limited(now);
}

/** Once a day: what is over goes. */
export async function tidy(env, now) {
  const day = dayOf(now);
  const old = `used < CASE WHEN used - made >= ${LONG_USE} THEN ?1 ELSE ?3 END OR (shared = 0 AND made < ?2)`;
  const days = [UNUSED_DAYS, LONELY_DAYS, SHORT_DAYS].map((n) => day - n);
  await env.DB.batch([
    env.DB.prepare('DELETE FROM pairs WHERE until < ?').bind(now),
    env.DB.prepare('DELETE FROM rooms WHERE until < ?').bind(now),
    env.DB.prepare('DELETE FROM counts WHERE day < ?').bind(day),
    env.DB.prepare(`DELETE FROM parts WHERE space IN (SELECT id FROM spaces WHERE ${old})`).bind(...days),
    env.DB.prepare(`DELETE FROM spaces WHERE ${old}`).bind(...days),
  ]);
}
