// Sync against Cloudflare's own runtime on this machine.
import assert from 'node:assert/strict';
import { after, before, describe, test } from 'node:test';
import { DAY_MS, MISSES, networkOf, PER_ADDRESS, SPACES_A_MONTH } from '../src/limits.js';
import { MAX_ADD, MAX_PART, MAX_PARTS, PAIR_MS, SPACE_ROWS, sync } from '../src/sync.js';
import { newId, newToken, sealed, startServer } from './local.js';

let server;
let nth = 0;
before(async () => {
  server = await startServer();
});
after(() => server.stop());

/** A new space, from an address of its own so that no test uses up another's day. */
async function made() {
  server.ip = `198.51.100.${++nth}`;
  const space = server.space();
  assert.equal((await space.say({ make: true })).status, 200);
  return space;
}

/** A space that a second device has joined. */
async function shared() {
  const space = await made();
  const code = newId();
  await server.ask(`/v1/pair/${code}`, { token: space.token, body: { space: space.id, body: sealed() } });
  assert.equal((await server.ask(`/v1/pair/${code}/take`)).status, 200);
  return space;
}

const bodies = (answer) => answer.new.map((bundle) => bundle.body);

describe('a space', () => {
  test('gives each device what the others told since it last asked', async () => {
    const space = await made();
    const [a, b, c] = [sealed(), sealed(), sealed()];
    const first = await space.say({ add: a });
    assert.equal(first.n, 1);
    assert.deepEqual(first.new, []);
    const second = await space.say({ add: b });
    assert.equal(second.n, 2);
    assert.deepEqual(bodies(second), [a]);
    assert.ok(Math.abs(second.new[0].at - Date.now()) < 60_000);
    const third = await space.say({ after: 1, add: c });
    assert.deepEqual(bodies(third), [b]);
    assert.deepEqual(bodies(await space.say({ after: 3 })), []);
    assert.deepEqual(bodies(await space.say({ after: 0 })), [a, b, c]);
  });

  test('is made once: again by the same device, and by nobody else', async () => {
    const space = await made();
    assert.equal((await space.say({ make: true })).status, 200);
    const other = await server.space(space.id).say({ make: true });
    assert.equal(other.status, 409);
    assert.equal(other.error, 'taken');
  });

  test('shows nothing to a wrong token, and looks the same as one that is not there', async () => {
    const space = await made();
    await space.say({ add: sealed() });
    const wrong = await server.space(space.id).say({});
    const none = await server.space().say({});
    assert.deepEqual([wrong.status, wrong.error, wrong.new], [404, 'gone', undefined]);
    assert.deepEqual([none.status, none.error], [404, 'gone']);
    assert.equal((await server.ask(`/v1/sync/${space.id}`, { body: { after: 0 } })).status, 401);
    assert.equal((await server.space(space.id).forget()).status, 404);
    assert.equal((await space.say({})).n, 1);
  });

  test('numbers bundles without a gap when devices tell at the same moment', async () => {
    const space = await made();
    const all = Array.from({ length: 12 }, () => sealed());
    const answers = await Promise.all(all.map((add) => space.say({ add })));
    assert.deepEqual(answers.map((one) => one.n).sort((a, b) => a - b), all.map((_, i) => i + 1));
    assert.deepEqual(bodies(await space.say({})).sort(), [...all].sort());
  });

  test('refuses what is no bundle, and what is too big', async () => {
    const space = await made();
    for (const add of ['', 'a|2:3:b', 'ä', 7, null, sealed(MAX_ADD + 1)]) {
      const refused = await space.say({ add });
      assert.ok([400, 413].includes(refused.status), `${`${add}`.slice(0, 20)}: ${refused.status}`);
    }
    assert.equal((await space.say({ after: -1 })).status, 400);
    assert.equal((await space.say({ after: 'x' })).status, 400);
    assert.equal((await space.say({ add: sealed(MAX_ADD) })).n, 1);
    assert.equal((await server.ask(`/v1/sync/${space.id}`, { token: space.token, method: 'PUT', body: {} })).status, 405);
  });
});

describe('a full copy', () => {
  test('begins a space, and who sent it is not given it back', async () => {
    const space = await made();
    const copy = sealed(1000);
    const told = await space.say({ full: { upto: 0, parts: [copy] } });
    assert.deepEqual([told.status, told.n, told.full, told.new], [200, 1, undefined, []]);
    const fresh = await space.say({});
    assert.deepEqual(fresh.full, { upto: 1, parts: [copy] });
    assert.equal((await space.say({ after: 1 })).full, undefined);
  });

  test('takes the place of the bundles it knows, and of no other', async () => {
    const space = await shared();
    const all = Array.from({ length: 5 }, () => sealed());
    for (const add of all) await space.say({ after: 9, add });
    const parts = [sealed(MAX_PART), sealed(MAX_PART), sealed(10)];
    const told = await space.say({ after: 3, full: { upto: 3, parts } });
    assert.deepEqual([told.n, bodies(told), told.full], [5, all.slice(3), undefined]);
    const fresh = await space.say({});
    assert.deepEqual(fresh.full, { upto: 3, parts });
    assert.deepEqual(bodies(fresh), all.slice(3));
    // One that knew the third gets no copy, and one that knew the second does.
    assert.equal((await space.say({ after: 3 })).full, undefined);
    assert.equal((await space.say({ after: 2 })).full.upto, 3);
    // An older one changes nothing, and is no fault; a shorter new one leaves no part of the last behind.
    assert.equal((await space.say({ after: 5, full: { upto: 2, parts: [sealed()] } })).status, 200);
    assert.equal((await space.say({})).full.upto, 3);
    const short = sealed();
    await space.say({ after: 5, full: { upto: 5, parts: [short] } });
    assert.deepEqual((await space.say({})).full, { upto: 5, parts: [short] });
    assert.equal((await server.db.prepare('SELECT count(*) AS n FROM parts WHERE space = ?').bind(space.id).first()).n, 1);
  });

  test('is asked for when the log gets long, and is the only thing taken when it is full', async () => {
    const space = await made();
    const add = sealed(MAX_ADD);
    assert.equal((await space.say({ add })).pack, true);
    await space.say({ after: 9, add });
    const refused = await space.say({ after: 1, add });
    assert.deepEqual([refused.status, refused.error, refused.n], [409, 'pack', 2]);
    assert.equal(refused.new.length, 1);
    const told = await space.say({ after: 2, full: { upto: 2, parts: [sealed()] } });
    assert.deepEqual([told.status, told.pack], [200, undefined]);
    assert.equal((await space.say({ after: 2, add })).n, 3);
  });

  test('of two devices at once: one of them stays, whole', async () => {
    const space = await shared();
    await space.say({ add: sealed() });
    const copies = Array.from({ length: 6 }, (_, i) => Array.from({ length: 1 + (i % MAX_PARTS) }, () => sealed(100)));
    const answers = await Promise.all(copies.map((parts) => space.say({ after: 1, full: { upto: 1, parts } })));
    assert.ok(answers.every((one) => one.status === 200));
    const { full } = await space.say({});
    assert.ok(copies.some((parts) => parts.join() === full.parts.join()));
  });

  test('of two devices, the one right behind the other: neither misses what it does not know', async () => {
    const space = await made();
    for (let i = 1; i <= 5; i++) await space.say({ after: 99, add: `b${i}` });
    const copy = (after) => ({ after, full: { upto: after, parts: [`copy${after}`] } });
    const ask = (db, body) =>
      sync(new Request('http://server/', { method: 'POST', body: JSON.stringify(body), headers: { authorization: `Bearer ${space.token}` } }),
        { DB: db, SALT: 'x' }, space.id, Date.now()).then((response) => response.json());
    // The second copy lands between the first one and the answer to it.
    let hasCome = false;
    const between = {
      prepare: (sql) => server.db.prepare(sql),
      batch: async (all) => {
        const results = await server.db.batch(all);
        if (!hasCome) {
          hasCome = true;
          assert.equal((await space.say(copy(5))).kept, true);
        }
        return results;
      },
    };
    const first = await ask(between, copy(3));
    assert.ok(hasCome);
    assert.equal(first.kept, true);
    assert.deepEqual(first.full, { upto: 5, parts: ['copy5'] });
  });

  test('that comes first, but after somebody else has told something, is asked for anew', async () => {
    const space = await made();
    await space.say({ add: 'told' });
    const refused = await space.say({ full: { upto: 0, parts: ['old'] } });
    assert.deepEqual([refused.status, refused.error, refused.n, refused.new.length], [409, 'pack', 1, 1]);
    const taken = await space.say({ after: 1, full: { upto: 1, parts: ['new'] } });
    assert.deepEqual([taken.status, taken.kept], [200, true]);
    // One as new is there: this one isn't kept, and it says so.
    const same = await space.say({ after: 1, full: { upto: 1, parts: ['other'] } });
    assert.deepEqual([same.status, same.kept], [200, undefined]);
    assert.deepEqual((await space.say({})).full, { upto: 1, parts: ['new'] });
  });

  test('that is not taken is said to be so', async () => {
    const space = await made();
    const big = { upto: 0, parts: [sealed(), sealed()] };
    const alone = await space.say({ full: big });
    assert.deepEqual([alone.status, alone.error, alone.alone], [413, 'alone', true]);
    assert.equal((await space.say({ full: { upto: 4, parts: [sealed()] } })).status, 400);
    for (const parts of [[], [''], Array(MAX_PARTS + 1).fill('a'), [sealed(MAX_PART + 1)], 'a']) {
      assert.ok([400, 413].includes((await space.say({ full: { upto: 0, parts } })).status));
    }
    assert.equal((await space.say({ full: big, add: sealed() })).status, 400);
    assert.equal((await space.say({})).n, 0);
  });
});

describe('a second device', () => {
  test('takes the secret with the short code, once', async () => {
    const space = await made();
    assert.equal((await space.say({})).alone, true);
    const [code, body] = [newId(), sealed(200)];
    const left = await server.ask(`/v1/pair/${code}`, { token: space.token, body: { space: space.id, body } });
    assert.equal(left.status, 200);
    assert.ok(Math.abs(left.until - Date.now() - PAIR_MS) < 60_000);
    const [one, two] = await Promise.all([1, 2].map(() => server.ask(`/v1/pair/${code}/take`)));
    assert.deepEqual([one.status, two.status].sort(), [200, 404]);
    assert.equal((one.status === 200 ? one : two).body, body);
    assert.equal((await space.say({})).alone, undefined);
  });

  test('is told nothing after ten minutes', async () => {
    const space = await made();
    const code = newId();
    await server.ask(`/v1/pair/${code}`, { token: space.token, body: { space: space.id, body: sealed() } });
    await server.db.prepare('UPDATE pairs SET until = until - ? WHERE id = ?').bind(PAIR_MS, code).run();
    assert.equal((await server.ask(`/v1/pair/${code}/take`)).status, 404);
  });

  test('can only be asked in by one of the space, and no code is written over', async () => {
    const [space, other] = [await made(), await made()];
    const code = newId();
    const leave = (token, body = sealed()) => server.ask(`/v1/pair/${code}`, { token, body: { space: space.id, body } });
    assert.equal((await leave(other.token)).status, 404);
    const body = sealed();
    assert.equal((await leave(space.token, body)).status, 200);
    assert.notEqual((await leave(space.token)).status, 200);
    assert.equal((await server.ask(`/v1/pair/${code}/take`)).body, body);
    assert.equal((await leave(space.token, sealed(401))).status, 400);
  });
});

describe('the end of a space', () => {
  test('takes everything with it at once', async () => {
    const space = await shared();
    await space.say({ add: sealed() });
    await space.say({ after: 1, full: { upto: 1, parts: [sealed(), sealed()] } });
    assert.equal((await space.forget()).status, 200);
    assert.equal((await space.say({})).status, 404);
    for (const table of ['spaces', 'parts']) {
      const column = table === 'parts' ? 'space' : 'id';
      assert.equal((await server.db.prepare(`SELECT count(*) AS n FROM ${table} WHERE ${column} = ?`).bind(space.id).first()).n, 0);
    }
  });

  test('comes by itself: soon for one that nobody joined or used for long, after half a year for others', async () => {
    const own = await startServer();
    try {
      const make = async (isJoined) => {
        const space = own.space();
        await space.say({ make: true });
        if (isJoined) {
          const code = newId();
          await own.ask(`/v1/pair/${code}`, { token: space.token, body: { space: space.id, body: sealed() } });
          await own.ask(`/v1/pair/${code}/take`);
        }
        await space.say({ full: { upto: 0, parts: [sealed()] } });
        return space;
      };
      const all = { lonely: await make(false), tried: await make(true), used: await make(true), read: await make(true) };
      let today = 0;
      const left = async (days) => {
        for (let i = 0; i < days; i++) {
          await own.skip(DAY_MS);
          // One that only reads, on most days of its first month.
          if (++today < 30) await all.read.say({ after: 1 });
        }
        await own.test('tidy');
        const there = await own.db.prepare('SELECT id FROM spaces').all();
        const parts = await own.db.prepare('SELECT space AS id FROM parts').all();
        assert.deepEqual(parts.results.map((one) => one.id).sort(), there.results.map((one) => one.id).sort());
        return Object.keys(all).filter((name) => there.results.some((one) => one.id === all[name].id));
      };
      assert.deepEqual(await left(7), ['lonely', 'tried', 'used', 'read']);
      assert.deepEqual(await left(1), ['tried', 'used', 'read']);
      assert.deepEqual(await left(6), ['tried', 'used', 'read']);
      await all.used.say({ after: 1, add: sealed() });
      assert.deepEqual(await left(16), ['tried', 'used', 'read']);
      assert.deepEqual(await left(2), ['used', 'read']);
      // To ask is a use as well, written down every ten days.
      assert.deepEqual(await left(149), ['used', 'read']);
      await all.used.say({ after: 2 });
      assert.deepEqual(await left(180), ['used']);
      assert.deepEqual(await left(1), []);
      assert.equal((await own.db.prepare('SELECT count(*) AS n FROM pairs').first()).n, 0);
      assert.equal((await all.used.say({ after: 2 })).status, 404);
    } finally {
      await own.stop();
    }
  });
});

describe('limits', () => {
  test('of spaces an address may make on a day', async () => {
    const ip = '203.0.113.7';
    const make = (from) => server.space().say({ make: true }, { ip: from });
    for (let i = 0; i < PER_ADDRESS.space; i++) assert.equal((await make(ip)).status, 200);
    const refused = await make(ip);
    assert.deepEqual([refused.status, refused.error], [429, 'limit']);
    assert.ok(refused.retry > 0 && refused.retry <= 86_400);
    assert.equal((await make('203.0.113.8')).status, 200);
    // One home with IPv6 is one address, and may have 256 networks.
    for (let i = 0; i < PER_ADDRESS.space; i++) assert.equal((await make(`2001:db8:1:${i + 1}::1`)).status, 200);
    assert.equal((await make('2001:db8:1:ff:ffff::1')).status, 429);
    assert.equal((await make('2001:db8:1:100::1')).status, 200);
    // An address stands nowhere.
    const { results } = await server.db.prepare('SELECT who FROM counts').all();
    assert.ok(results.length > 0 && !results.some(({ who }) => who.includes('203.0') || who.includes('2001')));
  });

  test('of spaces an address may make within thirty days', async () => {
    const own = await startServer();
    try {
      const day = Math.floor((await own.skip(0)).now / DAY_MS);
      await own.skip((30 - (day % 30)) * DAY_MS);
      const make = async () => (await own.space().say({ make: true })).status;
      let made = 0;
      for (let i = 0; i < 12; i++) {
        while ((await make()) === 200) made++;
        await own.test('tidy');
        await own.skip(DAY_MS);
      }
      assert.equal(made, SPACES_A_MONTH);
      await own.skip(19 * DAY_MS);
      await own.test('tidy');
      assert.equal(await make(), 200);
    } finally {
      await own.stop();
    }
  });

  test('of rows a space may write on a day: it still hears the others', async () => {
    const space = await made();
    await space.say({ add: sealed() });
    await server.db.prepare('UPDATE spaces SET writes = ? WHERE id = ?').bind(SPACE_ROWS, space.id).run();
    const refused = await space.say({ add: sealed() });
    assert.deepEqual([refused.status, refused.error, refused.new.length], [429, 'limit', 1]);
    assert.equal((await space.say({ after: 1, full: { upto: 1, parts: [sealed()] } })).status, 429);
    assert.equal((await space.say({})).status, 200);
    await server.db.prepare('UPDATE spaces SET used = used - 1 WHERE id = ?').bind(space.id).run();
    assert.equal((await space.say({ add: sealed() })).status, 200);
  });

  test('of rows an address may write on a day, in all its spaces together', async () => {
    const [one, two] = [await made(), await made()];
    const ip = server.ip;
    // Counted by samples: a row is written for every 25th, for 25.
    let told = 0;
    for (let i = 0; i < 40; i++) {
      const all = await Promise.all(Array.from({ length: 100 }, (_, k) => [one, two][k % 2].say({ after: 99_999, add: 'a' }, { ip })));
      const done = all.filter((each) => each.status === 200).length;
      told += done;
      if (done === 0) break;
      await server.db.prepare("UPDATE spaces SET writes = 0, tail = '' WHERE id IN (?, ?)").bind(one.id, two.id).run();
    }
    assert.ok(told > PER_ADDRESS.row * 0.4 && told < PER_ADDRESS.row * 1.8, `${told}`);
    const code = newId();
    const asked = await server.ask(`/v1/pair/${code}`, { ip, token: one.token, body: { space: one.id, body: sealed() } });
    assert.equal(asked.status, 429);
    assert.equal((await one.say({ after: 99_999, add: 'a' }, { ip: '203.0.113.99' })).status, 200);
  });

  test('of codes a space may leave on a day', async () => {
    const space = await made();
    const leave = () => server.ask(`/v1/pair/${newId()}`, { token: space.token, body: { space: space.id, body: sealed() } });
    for (let i = 0; i < SPACE_ROWS / 3; i++) assert.equal((await leave()).status, 200);
    assert.equal((await leave()).status, 429);
    assert.equal((await server.db.prepare('SELECT writes FROM spaces WHERE id = ?').bind(space.id).first()).writes <= SPACE_ROWS + 1, true);
  });

  test('of wrong codes in an hour: then not even the right one is taken from there', async () => {
    const space = await made();
    const code = newId();
    const leave = (id, more) => server.ask(`/v1/pair/${id}`, { token: space.token, body: { space: space.id, body: sealed() }, ...more });
    const take = (id, ip) => server.ask(`/v1/pair/${id}/take`, { ip });
    await leave(code);
    const statuses = (all) => all.map((one) => one.status);
    const inRow = [];
    for (let i = 0; i < MISSES; i++) inRow.push(await take(newId(), '203.0.113.9'));
    assert.deepEqual(statuses(inRow), [...Array(MISSES - 1).fill(404), 429]);
    assert.equal((await take(code, '203.0.113.9')).status, 429);
    // All at the same moment: counted like many in a row.
    const atOnce = await Promise.all(Array.from({ length: 60 }, () => take(newId(), '203.0.113.10')));
    assert.equal(statuses(atOnce).filter((status) => status === 404).length, MISSES - 1);
    assert.equal((await take(code, '203.0.113.10')).status, 429);
    // To leave one under a code that is there is a guess, too.
    const probing = await Promise.all(Array.from({ length: 40 }, () => leave(code, { ip: '203.0.113.11' })));
    assert.deepEqual([...new Set(statuses(probing))].sort(), [409, 429]);
    assert.equal(statuses(probing).filter((status) => status === 409).length, MISSES - 1);
    assert.equal((await server.db.prepare('SELECT writes FROM spaces WHERE id = ?').bind(space.id).first()).writes, 4);
    // So is one with a wrong token, whether the code is there or not.
    const other = server.space(space.id);
    const ask = (id, ip) => server.ask(`/v1/pair/${id}`, { ip, token: other.token, body: { space: other.id, body: sealed() } });
    for (const [ip, id] of [['203.0.113.13', () => code], ['203.0.113.14', newId]]) {
      const all = [];
      for (let i = 0; i < MISSES; i++) all.push(await ask(id(), ip));
      assert.deepEqual(statuses(all), [...Array(MISSES - 1).fill(404), 429]);
    }
    assert.equal((await take(code)).status, 200);
  });

  test('a space that is gone makes nobody a guesser', async () => {
    const ip = '203.0.113.12';
    for (let i = 0; i < MISSES + 5; i++) assert.equal((await server.space().say({}, { ip })).status, 404);
    assert.equal((await server.ask(`/v1/pair/${newId()}/take`, { ip })).status, 404);
  });

  test('when the server is nearly full: nobody new, and the others go on', async () => {
    const own = await startServer({ bindings: { FULL_BYTES: '200000' } });
    try {
      const space = own.space();
      assert.equal((await space.say({ make: true })).status, 200);
      for (let i = 1; i <= 8; i++) await space.say({ after: 99, full: { upto: i === 1 ? 0 : i - 1, parts: [sealed(MAX_PART)] }, }) && await space.say({ after: 99, add: sealed() });
      const refused = await own.space().say({ make: true });
      assert.deepEqual([refused.status, refused.error], [507, 'full']);
      assert.equal((await space.say({ after: 99, add: sealed() })).status, 200);
    } finally {
      await own.stop();
    }
  });

  test('networks', () => {
    assert.equal(networkOf('192.0.2.1'), '192.0.2.1');
    assert.equal(networkOf('2001:0db8:0001:0a02:0003:4:5:6'), '2001:db8:1:0a');
    assert.equal(networkOf('2001:db8:1:a02::1'), networkOf('2001:db8:1:aff::2'));
    assert.equal(networkOf('2001:DB8::1'), '2001:db8:0:00');
    assert.equal(networkOf('::1'), '0:0:0:00');
    assert.equal(networkOf(''), '');
  });
});

describe('the switches', () => {
  test('turn off the one or the other, or both', async () => {
    for (const [OFF, sync, party] of [['', 200, 426], ['sync', 503, 426], ['party', 200, 503], ['sync, party', 503, 503]]) {
      const own = await startServer({ bindings: { OFF } });
      try {
        assert.equal((await own.space().say({ make: true })).status, sync, `sync with "${OFF}"`);
        assert.equal((await own.ask(`/v1/pair/${newId()}/take`)).status, sync === 503 ? 503 : 404);
        assert.equal((await own.ask(`/v1/party/${newId()}`)).status, party, `party with "${OFF}"`);
      } finally {
        await own.stop();
      }
    }
  });

  test('without a secret of its own it does nothing', async () => {
    const own = await startServer({ bindings: { SALT: '' } });
    try {
      const refused = await own.space().say({ make: true });
      assert.deepEqual([refused.status, refused.error], [503, 'closed']);
      assert.equal((await own.ask('/v1/server', { method: 'GET' })).status, 503);
    } finally {
      await own.stop();
    }
  });

  test('are told to an app that asks whether this is a server for it', async () => {
    const own = await startServer({ bindings: { OFF: 'party' } });
    try {
      const { now, ...said } = await own.ask('/v1/server', { method: 'GET' });
      assert.deepEqual(said, { status: 200, server: 'sync-and-party', version: 1, sync: true, party: false });
      assert.ok(now > 0);
      assert.equal((await own.ask('/v1/server')).status, 404, 'only a look is answered');
      // Without its tables it would refuse every device, so it is none yet.
      await own.db.exec('DROP TABLE spaces');
      const unready = await own.ask('/v1/server', { method: 'GET' });
      assert.deepEqual([unready.status, unready.error], [503, 'closed']);
    } finally {
      await own.stop();
    }
  });

  test('no other path is one', async () => {
    for (const path of ['/', '/v1/sync/abc', `/v1/sync/${newId()}/take`, `/v2/sync/${newId()}`, `/v1/sync/${newId().toUpperCase()}x`]) {
      assert.equal((await server.ask(path, { token: newToken(), body: {} })).status, 404, path);
    }
  });
});
