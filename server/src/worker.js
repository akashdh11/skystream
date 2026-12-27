// The server for sync between devices and for watch parties. It sees sealed text, sizes and times: no title, no name, no
// address of a repository, and no code. README.md says what is spoken, what it costs and how it is put online.

import { answer, keyedHashOf, refuse } from './common.js';
import { allowed, guess, guessedOut, guessesOf, limited } from './limits.js';
import { helloOf, PartyRoom } from './party.js';
import { LIFE_MS } from './room.js';
import { pair, sync, tidy } from './sync.js';

export { PartyRoom };

/** Goes up when the app needs something of a server that this one can't do yet. */
const VERSION = 1;

const PATH = /^\/v1\/(sync|pair|party)\/([0-9a-f]{32})(\/take)?$/;

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    // Two switches that need no new app: OFF = "sync", "party" or both.
    const isOn = (part) => !`${env.OFF ?? ''}`.split(/[\s,]+/).includes(part);
    if (pathname === '/v1/server' && request.method === 'GET') return about(env, isOn);
    const [, what, id, take] = PATH.exec(pathname) ?? [];
    if (what === undefined || (take && what !== 'pair')) return refuse(404, 'path');
    if (!isOn(what === 'party' ? 'party' : 'sync') || !env.SALT) return refuse(503, 'closed');
    const now = Date.now();
    if (what === 'sync') return sync(request, env, id, now);
    if (what === 'pair') return pair(request, env, id, take !== undefined, now);
    return party(request, env, id, now);
  },

  scheduled(_, env) {
    return tidy(env, Date.now());
  },
};

/** What an app asks before it keeps an address that somebody typed: is this a server for it, and is it set up to the end? */
async function about(env, isOn) {
  const isSetUp = Boolean(env.SALT) && (await env.DB.prepare('SELECT 1 FROM spaces LIMIT 1').all().then(() => true, () => false));
  if (!isSetUp) return refuse(503, 'closed');
  return answer({ server: 'sync-and-party', version: VERSION, sync: isOn('sync'), party: isOn('party') });
}

/**
 * A room is waked, or made, only for a code that is right. Whoever has guessed too often hears the same about each code, a
 * right one too; and to ask for a new room under a code that somebody else has is a guess like any other. Whoever has been
 * in a room has a pass for it, and comes back however much their neighbours guess.
 */
async function party(request, env, id, now) {
  if (request.headers.get('upgrade')?.toLowerCase() !== 'websocket') return refuse(426, 'websocket');
  const hello = helloOf(request);
  if (hello === null) return refuse(400, 'hello');
  const pass = (await keyedHashOf(env.SALT, `pass|${id}`)).slice(0, 22);
  const isThere = env.DB.prepare('SELECT 1 FROM rooms WHERE id = ? AND until > ?').bind(id, now);
  let there;
  if (hello.make !== true && hello.pass === pass) {
    there = (await isThere.all()).results;
  } else {
    // To make one is a guess each time: nobody has to make many, and the answer tells whether the code is there.
    const isWrong = hello.make === true ? '?3 = ?3 AND ?4 = ?4' : 'NOT EXISTS (SELECT 1 FROM rooms WHERE id = ?3 AND until > ?4)';
    const guessed = await guess(env, await guessesOf(env, request, now), isWrong, [id, now], isThere);
    if (guessed.isOver) return guessedOut();
    [there] = guessed.results;
  }
  if (hello.make === true) {
    // Each time, whether the room is there or not: under the same code a new one follows each that is over.
    if (!(await allowed(env, request, 'room', now))) return limited(now);
    await env.DB.prepare('INSERT INTO rooms (id, until) VALUES (?1, ?2) ON CONFLICT (id) DO UPDATE SET until = ?2').bind(id, now + LIFE_MS).run();
  } else if (there.length === 0) {
    return refuse(404, 'unknown');
  }
  const headers = new Headers(request.headers);
  headers.set('x-pass', pass);
  return env.ROOMS.getByName(id).fetch(new Request(request, { headers }));
}
