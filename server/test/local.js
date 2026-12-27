// The server on this machine, in Cloudflare's own runtime: nothing is put online and nobody signs in.
import { randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { convertV4MiniflareOptions, Miniflare } from 'miniflare';

const at = (path) => fileURLToPath(new URL(path, import.meta.url));
const DAY = 86_400_000;
const SOURCES = ['worker', 'common', 'limits', 'party', 'room', 'sync'];

export async function startServer({ bindings, isTest = true, ...more } = {}) {
  const paths = [...(isTest ? ['../test/worker_under_test.js'] : []), ...SOURCES.map((name) => `../src/${name}.js`)];
  const mf = new Miniflare(convertV4MiniflareOptions({
    cf: false,
    modulesRoot: at('..'),
    modules: paths.map((path) => ({ type: 'ESModule', path: at(path) })),
    compatibilityDate: '2026-12-01',
    d1Databases: ['DB'],
    durableObjects: { ROOMS: { className: 'PartyRoom', useSQLite: true } },
    bindings: { SALT: randomBytes(32).toString('hex'), ...bindings },
    ...more,
  }));
  await mf.ready;
  const db = await mf.getD1Database('DB');
  const schema = (await readFile(at('../schema.sql'), 'utf8')).replace(/--.*$/gm, '');
  await db.batch(schema.split(';').map((one) => one.trim()).filter(Boolean).map((one) => db.prepare(one)));
  return new Local(mf, db);
}

export const newId = () => randomBytes(16).toString('hex');
export const newToken = () => randomBytes(32).toString('base64url');
export const sealed = (letters = 40) => randomBytes(Math.ceil(letters * 0.75)).toString('base64url').slice(0, letters);

export class Local {
  constructor(mf, db) {
    this.mf = mf;
    this.db = db;
    this.ip = '192.0.2.1';
  }

  /** Turns the server's clock forward. */
  skip = (ms) => this.test(`skip?ms=${ms}`);
  /** Turns it to the next midnight, for a test that takes hours: what an address may do on a day begins anew there. */
  toMidnight = async () => this.skip(DAY - ((await this.skip(0)).now % DAY));
  test = async (path) => (await this.mf.dispatchFetch(`http://server/test/${path}`)).json();

  fetch(path, { ip = this.ip, headers, ...init } = {}) {
    return this.mf.dispatchFetch(`http://server${path}`, { ...init, headers: { 'cf-connecting-ip': ip, ...headers } });
  }

  async ask(path, { token, body, method = 'POST', ip } = {}) {
    const response = await this.fetch(path, {
      method, ip, headers: token === undefined ? {} : { authorization: `Bearer ${token}` },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: response.status, ...(await response.json()) };
  }

  space(id = newId(), token = newToken()) {
    const say = (body, more) => this.ask(`/v1/sync/${id}`, { token, body: { after: 0, ...body }, ...more });
    return { id, token, say, forget: (more) => this.ask(`/v1/sync/${id}`, { token, method: 'DELETE', ...more }) };
  }

  /** Comes into a room. What it hears is in `heard`; `next(t)` waits for the next of that kind. */
  async enter(id, hello, { ip } = {}) {
    const response = await this.fetch(`/v1/party/${id}`, {
      ip, headers: { upgrade: 'websocket', 'x-hello': Buffer.from(JSON.stringify(hello)).toString('base64url') },
    });
    if (response.status !== 101) return { status: response.status, ...(await response.json()) };
    return new Guest(response.webSocket);
  }

  stop = () => this.mf.dispose();
}

export class Guest {
  constructor(ws) {
    this.status = 101;
    this.ws = ws;
    this.heard = [];
    this.waiting = [];
    this.closed = new Promise((resolve) => ws.addEventListener('close', (e) => resolve(e.code)));
    ws.addEventListener('message', ({ data }) => {
      const msg = JSON.parse(data);
      this.heard.push(msg);
      this.waiting = this.waiting.filter((one) => !one(msg));
    });
    ws.accept();
  }

  say = (msg) => this.ws.send(typeof msg === 'string' ? msg : JSON.stringify(msg));

  /** The next message of kind [t] that [is] so, from the ones not looked at yet. */
  next(t, is = () => true) {
    const found = this.heard.findIndex((msg) => msg.t === t && is(msg));
    if (found >= 0) return Promise.resolve(this.heard.splice(0, found + 1).at(-1));
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error(`no "${t}" came; heard: ${this.heard.map((m) => m.t)}`)), 5_000);
      this.waiting.push((msg) => {
        if (msg.t !== t || !is(msg)) return false;
        clearTimeout(timer);
        this.heard = this.heard.slice(this.heard.indexOf(msg) + 1);
        resolve(msg);
        return true;
      });
    });
  }

  leave() {
    this.ws.close(1000);
  }
}
