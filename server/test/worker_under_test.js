// The worker as it is, with a clock that a test can turn forward: nobody waits ten minutes for a room to end.
import worker, { PartyRoom as Room } from '../src/worker.js';

const real = Date.now.bind(Date);
let skipped = 0;
Date.now = () => real() + skipped;

/** What has been used up since the last look. */
const used = { d1Read: 0, d1Written: 0, roomWritten: 0, roomAsked: 0, messages: 0 };
const add = ({ meta }) => {
  used.d1Read += meta.rows_read;
  used.d1Written += meta.rows_written;
};

/** The database, with every row counted that Cloudflare would count. */
const counted = (db) => {
  const statement = (inner) => ({
    inner,
    bind: (...values) => statement(inner.bind(...values)),
    all: async () => {
      const result = await inner.all();
      add(result);
      return result;
    },
    run() {
      return this.all();
    },
    first: async () => {
      const result = await inner.all();
      add(result);
      return result.results[0] ?? null;
    },
  });
  return {
    prepare: (sql) => statement(db.prepare(sql)),
    batch: async (all) => {
      const results = await db.batch(all.map((one) => one.inner));
      results.forEach(add);
      return results;
    },
  };
};

/** Whether nothing can be written down in a room, as when the day's rows are used up. */
let isBroken = false;

export class PartyRoom extends Room {
  constructor(ctx, env) {
    super(ctx, env);
    for (const name of ['put', 'setAlarm', 'deleteAll']) {
      const inner = ctx.storage[name].bind(ctx.storage);
      ctx.storage[name] = async (...values) => {
        if (isBroken) throw new Error('no rows left');
        if (name !== 'deleteAll') used.roomWritten++;
        return inner(...values);
      };
    }
  }

  webSocketMessage(ws, data) {
    used.messages++;
    return super.webSocketMessage(ws, data);
  }

  async fetch(request) {
    const { pathname } = new URL(request.url);
    if (pathname === '/test/alarm') {
      await this.alarm().catch(() => {});
      return Response.json({ isOver: this.room === null, kept: (await this.ctx.storage.list()).size });
    }
    if (pathname === '/test/room') return Response.json({ rows: this.room?.rows, rate: this.room?.rate, kept: (await this.ctx.storage.list()).size });
    used.roomAsked++;
    return super.fetch(request);
  }
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (url.pathname === '/test/skip') {
      skipped += Number(url.searchParams.get('ms'));
      return Response.json({ now: Date.now() });
    }
    if (url.pathname === '/test/broken') {
      isBroken = url.searchParams.get('on') === '1';
      return Response.json({ isBroken });
    }
    if (url.pathname === '/test/tidy') {
      await worker.scheduled({}, env, ctx);
      return Response.json({});
    }
    if (url.pathname === '/test/used') {
      const was = { ...used };
      for (const key of Object.keys(used)) used[key] = 0;
      return Response.json(was);
    }
    const room = url.searchParams.get('room');
    if (url.pathname.startsWith('/test/')) return env.ROOMS.getByName(room).fetch(request);
    return worker.fetch(request, { ...env, DB: counted(env.DB) }, ctx);
  },
};
