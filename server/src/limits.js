// What one address may use up. A family, a hostel or a mobile network can share one, so that these stop a script and not a
// person. An address is kept only as a keyed hash, which is another one each day, and for the spaces made each month.

import { keyedHashOf, refuse } from './common.js';

export const DAY_MS = 24 * 60 * 60_000;
export const dayOf = (now) => Math.floor(now / DAY_MS);

/** A day's limits for one address. */
export const PER_ADDRESS = {
  space: 5, // spaces made
  room: 6, // rooms made
  row: 1_500, // rows written by syncing
};
/** Spaces made within thirty days: each can keep its bytes for as long. */
export const SPACES_A_MONTH = 30;
const MONTH = 30;
/** Wrong codes in one hour. */
export const MISSES = 15;
/** Every so-manieth write is counted, for so many: a count that costs next to nothing and is true within a tenth. */
const SAMPLE = 25;
/** Not Infinity: D1 takes that for null. */
const NO_END = Number.MAX_SAFE_INTEGER;
/** From so many rows a day for everybody, and so many bytes kept, on, nobody gets a new space. */
export const FULL_ROWS = 80_000;
export const FULL_BYTES = 400_000_000;

/** The network an address belongs to: with IPv6 one home has 2^72 of them, 256 networks of 2^64 each. */
export function networkOf(ip) {
  if (!ip.includes(':')) return ip;
  const [head, tail] = ip.toLowerCase().split('::');
  const left = head === '' ? [] : head.split(':');
  const right = tail ? tail.split(':') : [];
  const all = tail === undefined ? left : [...left, ...Array(Math.max(0, 8 - left.length - right.length)).fill('0'), ...right];
  return all.slice(0, 4).map((group, i) => (i < 3 ? group.replace(/^0+(?=.)/, '') : group.padStart(4, '0').slice(0, 2))).join(':');
}

const whoOf = async (env, request, kind, now, period = dayOf(now)) =>
  (await keyedHashOf(env.SALT, `${kind}|${period}|${networkOf(request.headers.get('cf-connecting-ip') ?? '')}`)).slice(0, 22);

const upsert = (env, day, who, by, most) =>
  env.DB.prepare('INSERT INTO counts (day, who, n) VALUES (?1, ?2, ?3) ON CONFLICT (day, who) DO UPDATE SET n = n + ?3 WHERE n < ?4 RETURNING n')
    .bind(day, who, by, most);

/** The day is used up: again after midnight UTC. [more] is what the answer says all the same. */
export const limited = (now, more) => refuse(429, 'limit', { retry: Math.ceil((DAY_MS - (now % DAY_MS)) / 1000), ...more });

/** Counts one [kind] for this address. False when its day is used up, or for spaces its month. */
export async function allowed(env, request, kind, now) {
  const count = async (day, who, most) => (await upsert(env, day, who, 1, most).all()).results.length > 0;
  if (!(await count(dayOf(now), await whoOf(env, request, kind, now), PER_ADDRESS[kind]))) return false;
  if (kind !== 'space') return true;
  const month = Math.floor(dayOf(now) / MONTH);
  // Under the day on which that month is over, so that it is kept until then.
  return count((month + 1) * MONTH, await whoOf(env, request, 'spaces', now, `month ${month}`), SPACES_A_MONTH);
}

/** What this address has guessed wrong in this hour: [who] for a statement that asks [mayGuess]. */
export const guessesOf = async (env, request, now) => ({ day: dayOf(now), who: await whoOf(env, request, `miss ${Math.floor(now / 3_600_000)}`, now) });

/** SQL: whether `who` may try one more code on `day`. */
export const mayGuess = (day, who) => `coalesce((SELECT counts.n FROM counts WHERE day = ${day} AND who = ${who}), 0) < ${MISSES}`;

/**
 * Asks for a code, and counts it as a wrong guess where [isMiss] says so, in one step with the statements that act on it: many
 * at the same moment are counted like many in a row. [isMiss] has its [values] from ?3 on. `isOver` is true once this address
 * has guessed too often, whatever the code is.
 */
export async function guess(env, { day, who }, isMiss, values, ...statements) {
  const [, count, ...results] = await env.DB.batch([
    env.DB.prepare(`INSERT INTO counts (day, who, n) SELECT ?1, ?2, 1 WHERE ${isMiss}
        ON CONFLICT (day, who) DO UPDATE SET n = n + 1 WHERE n < ${MISSES}`).bind(day, who, ...values),
    env.DB.prepare('SELECT n FROM counts WHERE day = ? AND who = ?').bind(day, who),
    ...statements,
  ]);
  return { isOver: (count.results[0]?.n ?? 0) >= MISSES, results: results.map((one) => one.results) };
}
export const guessedOut = () => refuse(429, 'limit', { retry: 3600 });

/** The sampled count of rows that this address writes by syncing: [who] for the statement that asks for it. */
export async function rowsOf(env, request, now) {
  const who = await whoOf(env, request, 'row', now);
  return {
    who,
    /** After [rows] more were written. */
    async wrote(rows) {
      if (Math.random() * SAMPLE >= rows) return;
      const by = Math.max(SAMPLE, rows);
      await env.DB.batch([upsert(env, dayOf(now), who, by, NO_END), upsert(env, dayOf(now), 'all', by, NO_END)]);
    },
  };
}

/** Whether the server has room for one more space: by the day's rows and by the bytes kept. */
export async function hasRoom(env, now) {
  const { results, meta } = await env.DB.prepare("SELECT n FROM counts WHERE day = ? AND who = 'all'").bind(dayOf(now)).all();
  return (results[0]?.n ?? 0) < FULL_ROWS && (meta.size_after ?? 0) < Number(env.FULL_BYTES ?? FULL_BYTES);
}
