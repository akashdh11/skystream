// Watch parties against Cloudflare's own runtime on this machine: codes, the order of what is said, sleep, and the end.
import assert from 'node:assert/strict';
import { after, before, describe, test } from 'node:test';
import { MISSES, PER_ADDRESS } from '../src/limits.js';
import { AWAY_MS, EMPTY_MS, KEEP_CHATS, LIFE_MS, MAX_MEMBERS } from '../src/room.js';
import { newId, newToken, sealed, startServer } from './local.js';

let server;
let nth = 0;
before(async () => {
  server = await startServer();
});
after(() => server.stop());

const person = (more) => ({ secret: newToken(), who: sealed(), ...more });

/** A new room, from an address of its own, with its host in it. */
async function made(at = server) {
  at.ip = `198.51.100.${++nth}`;
  const id = newId();
  const hello = person({ host: newToken(), make: true });
  const host = await at.enter(id, hello);
  assert.equal(host.status, 101);
  await host.next('room');
  return { id, hello, host };
}

const play = async (host, m = 0, more) => {
  host.say({ t: 'media', after: m, media: sealed(500), playing: true, ...more });
  return host.next('room', (room) => room.m === m + 1);
};

const sleep = (at, id) => at.mf.unsafeEvictDurableObject('', 'PartyRoom', { name: id, webSockets: 'hibernate' });
/** A restart of Cloudflare's, which cuts every connection. */
const cut = (at, id) => at.mf.unsafeEvictDurableObject('', 'PartyRoom', { name: id, webSockets: 'close' });

describe('the way in', () => {
  test('is for who knows a room, and makes one only when asked', async () => {
    const id = newId();
    const none = await server.enter(id, person());
    assert.deepEqual([none.status, none.error], [404, 'unknown']);
    const { id: there, hello } = await made();
    const guest = await server.enter(there, person());
    assert.equal(guest.status, 101);
    const taken = await server.enter(there, person({ host: newToken(), make: true }));
    assert.deepEqual([taken.status, taken.error], [409, 'taken']);
    // The one who made it, asking a second time because the first answer was lost.
    assert.equal((await server.enter(there, hello)).status, 101);
  });

  test('is closed to what is no greeting', async () => {
    const { id } = await made();
    for (const hello of [{}, person({ who: 'a b' }), person({ secret: 'short' }), person({ make: true }), person({ who: sealed(601) })]) {
      assert.equal((await server.enter(id, hello)).status, 400, JSON.stringify(hello).slice(0, 60));
    }
    assert.equal((await server.ask(`/v1/party/${id}`)).status, 426);
  });

  test(`is closed to the ${MAX_MEMBERS + 1}th, and open to one of them who comes back`, async () => {
    const { id } = await made();
    const all = [];
    for (let i = 1; i < MAX_MEMBERS; i++) {
      const hello = person();
      all.push([hello, await server.enter(id, hello)]);
    }
    assert.ok(all.every(([, guest]) => guest.status === 101));
    const late = await server.enter(id, person());
    assert.deepEqual([late.status, late.error], [403, 'full']);
    const [hello, before] = all[0];
    assert.equal((await server.enter(id, hello)).status, 101);
    assert.equal(await before.closed, 4002);
  });

  test('is closed for an hour to who guesses, for a right code too, and to make a room is a guess as well', async () => {
    const { id } = await made();
    const statuses = async (ip, all) => (await Promise.all(all.map(([code, hello]) => server.enter(code, hello, { ip })))).map((one) => one.status);
    const wrong = () => [newId(), person()];
    const taken = () => [id, person({ host: newToken(), make: true })];
    const count = (all, status) => all.filter((one) => one === status).length;
    // All at the same moment, and counted like many in a row.
    const guessed = await statuses('203.0.113.20', Array.from({ length: 40 }, wrong));
    assert.deepEqual([count(guessed, 404), count(guessed, 429)], [MISSES - 1, 41 - MISSES]);
    assert.equal((await server.enter(id, person(), { ip: '203.0.113.20' })).status, 429);
    const probed = await statuses('203.0.113.22', Array.from({ length: 40 }, taken));
    assert.deepEqual([count(probed, 409), count(probed, 429)], [PER_ADDRESS.room, 40 - PER_ADDRESS.room]);
    // One room left to make, and many asked for at once: the answers tell which codes are there, so all of them are guesses.
    const ip = '203.0.113.23';
    for (let i = 1; i < PER_ADDRESS.room; i++) await server.enter(newId(), person({ host: newToken(), make: true }), { ip });
    const asked = await statuses(ip, Array.from({ length: 40 }, () => [newId(), person({ host: newToken(), make: true })]));
    assert.equal(count(asked, 101), 1);
    assert.equal((await server.enter(id, person(), { ip })).status, 429);
    assert.equal((await server.enter(id, person())).status, 101);
  });

  test('makes only so many rooms for one address', async () => {
    const ip = '203.0.113.21';
    const make = () => server.enter(newId(), person({ host: newToken(), make: true }), { ip });
    for (let i = 0; i < PER_ADDRESS.room; i++) assert.equal((await make()).status, 101);
    const refused = await make();
    assert.deepEqual([refused.status, refused.error], [429, 'limit']);
  });

  test('makes no more of them under one code, and each lasts as long as the first', async () => {
    const own = await startServer();
    try {
      await own.toMidnight();
      const { id, host } = await made(own);
      const again = person({ host: newToken(), make: true });
      let last = host;
      for (let i = 1; i < PER_ADDRESS.room; i++) {
        last.say({ t: 'bye' });
        await last.closed;
        await own.skip(EMPTY_MS + 60_000);
        last = await own.enter(id, again);
        assert.equal(last.status, 101);
      }
      const { results: [row] } = await own.db.prepare('SELECT until FROM rooms WHERE id = ?').bind(id).all();
      assert.ok(row.until > (await own.skip(0)).now + LIFE_MS - 60_000);
      last.say({ t: 'bye' });
      await last.closed;
      await own.skip(EMPTY_MS + 60_000);
      assert.equal((await own.enter(id, again)).status, 429);
    } finally {
      await own.stop();
    }
  });

  test('stays open to who has been in, however much their neighbours guess', async () => {
    const { id, hello, host } = await made();
    const ip = '203.0.113.24';
    const me = person();
    const guest = await server.enter(id, me, { ip });
    const { pass } = await guest.next('people');
    assert.match(pass, /^[A-Za-z0-9_-]{22}$/);
    for (let i = 0; i < MISSES; i++) await server.enter(newId(), person(), { ip });
    assert.equal((await server.enter(id, me, { ip })).status, 429);
    assert.equal((await server.enter(id, { ...me, pass: sealed(22) }, { ip })).status, 429);
    assert.equal((await server.enter(id, { ...me, pass }, { ip })).status, 101);
    // It is for this room alone, and nobody gives it to the others.
    assert.equal((await server.enter(newId(), { ...me, pass }, { ip })).status, 429);
    host.say({ t: 'chat', x: 'hello' });
    await host.next('chat');
    assert.ok(!JSON.stringify(host.heard).includes(pass));
    assert.equal((await server.enter(id, { ...hello, make: undefined })).status, 101);
  });
});

describe('a room', () => {
  test('tells who comes in first who is there, then what plays, then the chat, then how it runs', async () => {
    const { id, host } = await made();
    await play(host, 0, { pos: 12 });
    host.say({ t: 'chat', x: 'hello' });
    await host.next('chat');
    const guest = await server.enter(id, person());
    const room = await guest.next('room');
    assert.deepEqual(guest.heard, []);
    assert.equal(room.members.length, 2);
    assert.ok(room.members.some((one) => one.id === room.you));
    assert.notEqual(room.you, room.host);
    assert.ok(room.pos >= 12 || room.members.some((one) => one.waiting));
    const again = await server.enter(id, person());
    await new Promise((resolve) => setTimeout(resolve, 50));
    assert.deepEqual(again.heard.map((msg) => msg.t), ['people', 'media', 'chats', 'room']);
    assert.deepEqual(again.heard[2].list.map((chat) => chat.x), ['hello']);
    const people = await host.next('people', (msg) => Object.keys(msg.who).length === 3);
    assert.ok(people.who[room.you]);
  });

  test('waits for who loads, and goes on for everybody', async () => {
    const { id, host } = await made();
    const guest = await server.enter(id, person());
    await guest.next('room');
    const begun = await play(host);
    assert.equal(begun.members.filter((one) => one.waiting).length, 2);
    assert.ok(begun.due > begun.at);
    host.say({ t: 'ready', m: 1 });
    guest.say({ t: 'ready', m: 1 });
    const both = await guest.next('room', (room) => room.members.every((one) => one.ready));
    assert.ok(both.members.every((one) => !one.waiting));
    assert.equal(both.due, null);
    guest.say({ t: 'wait', m: 1 });
    assert.ok((await host.next('room', (room) => room.members.some((one) => one.waiting))).due);
    guest.say({ t: 'ready', m: 1 });
    await host.next('room', (room) => room.members.every((one) => !one.waiting));
    guest.say({ t: 'state', m: 1, playing: false });
    assert.equal((await host.next('room', (room) => !room.playing)).playing, false);
    // The host alone jumps.
    guest.say({ t: 'state', m: 1, playing: false, pos: 500 });
    assert.ok((await guest.next('room')).pos < 400);
    guest.say({ t: 'state', m: 1, pos: 500 });
    assert.equal((await guest.next('error')).code, 'rights');
    host.say({ t: 'state', m: 1, pos: 500 });
    assert.equal((await guest.next('room', (room) => room.pos === 500)).playing, false);
  });

  test('measures the time for a device', async () => {
    const { host } = await made();
    host.say({ t: 'time', c: 77 });
    const { c, s } = await host.next('time');
    assert.equal(c, 77);
    assert.ok(Math.abs(s - Date.now()) < 5_000);
  });

  test('keeps the last words of the chat for who comes late, and refuses a flood of them', async () => {
    const { id, host } = await made();
    host.say({ t: 'chat', x: 'no words' });
    assert.equal((await host.next('error')).code, 'big');
    for (let i = 0; i < 6; i++) host.say({ t: 'chat', x: `a${i}` });
    assert.equal((await host.next('error')).code, 'fast');
    const guest = await server.enter(id, person());
    const { list } = await guest.next('chats');
    assert.deepEqual(list.map((chat) => chat.x), ['a0', 'a1', 'a2', 'a3', 'a4']);
    assert.ok(list.length <= KEEP_CHATS && list.every((chat, i) => chat.n === i + 1 && chat.from && chat.at));
  });

  test('closes a connection that says too much, and not the others', async () => {
    const { id, host } = await made();
    const guest = await server.enter(id, person());
    await guest.next('room');
    for (let i = 0; i < 60; i++) guest.say({ t: 'time', c: i });
    assert.equal(await guest.closed, 4005);
    const left = await host.next('room', (room) => room.members.length === 1);
    assert.equal(left.members[0].id, left.you);
  });

  test('shows a phone that was locked as away, through a sleep and to who comes later, until it is back or ten minutes are over', async () => {
    const own = await startServer();
    try {
      const { id, host } = await made(own);
      const hello = person();
      const lock = async (guest) => {
        const { you } = await guest.next('room');
        guest.say({ t: 'away', on: true });
        await host.next('room', (room) => room.members.some((one) => one.away));
        guest.leave();
        await guest.closed;
        return you;
      };
      const you = await lock(await own.enter(id, hello));
      const isAway = (room) => room.members.length === 2 && room.members.some((one) => one.id === you && one.away);
      await host.next('room', isAway);
      await sleep(own, id);
      host.say({ t: 'everyone', on: false });
      await host.next('room', (room) => !room.everyone && isAway(room));
      const late = await own.enter(id, person());
      assert.equal((await late.next('people')).who[you], hello.who);
      assert.equal((await late.next('room')).members.length, 3);
      assert.equal((await host.next('people', (msg) => Object.keys(msg.who).length === 3)).who[you], hello.who);
      late.say({ t: 'bye' });
      await late.closed;
      const back = await own.enter(id, hello);
      await host.next('room', (room) => room.members.length === 2 && room.members.every((one) => !one.away));
      await lock(back);
      await host.next('room', isAway);
      await own.skip(AWAY_MS + 1_000);
      host.say({ t: 'everyone', on: true });
      assert.equal((await host.next('room', (room) => room.everyone)).members.length, 1);
    } finally {
      await own.stop();
    }
  });

  test('writes no more for one who was away than for one who wasn\'t, and ends as soon', async () => {
    const own = await startServer();
    try {
      const cost = async (on) => {
        const { id, host } = await made(own);
        const guest = await own.enter(id, person());
        await guest.next('room');
        await own.test('used');
        guest.say({ t: 'away', on });
        if (on) await host.next('room', (room) => room.members.some((one) => one.away));
        guest.leave();
        await guest.closed;
        await host.next('room', (room) => room.members.length === (on ? 2 : 1) && room.members.every((one) => one.id === room.you || one.away));
        await own.skip(4 * 60_000);
        host.say({ t: 'time', c: 1 });
        await host.next('time');
        const { roomWritten: before } = await own.test('used');
        host.leave();
        await host.closed;
        await own.skip(EMPTY_MS + 1_000);
        const { isOver } = await own.test(`alarm?room=${id}`);
        const { roomWritten: after } = await own.test('used');
        return { isOver, before, after };
      };
      const plain = await cost(false);
      assert.equal(plain.isOver, true);
      assert.deepEqual(await cost(true), plain);
    } finally {
      await own.stop();
    }
  });

  test('doesn\'t show one as away that it has thrown out', async () => {
    const { id, host } = await made();
    const guest = await server.enter(id, person());
    await guest.next('room');
    guest.say({ t: 'away', on: true });
    await host.next('room', (room) => room.members.some((one) => one.away));
    for (let i = 0; i < 60; i++) guest.say({ t: 'time', c: i });
    assert.equal(await guest.closed, 4005);
    assert.equal((await host.next('room')).members.length, 1);
  });

  test('knows who says too much whatever connection they come by, also after a sleep', async () => {
    const { id } = await made();
    const hello = person();
    let guest = await server.enter(id, hello);
    for (let i = 0; i < 39; i++) guest.say({ t: 'time', c: i });
    await guest.next('time', (time) => time.c === 38);
    await sleep(server, id);
    guest = await server.enter(id, hello);
    for (let i = 0; i < 3; i++) guest.say({ t: 'time', c: i });
    assert.equal(await guest.closed, 4005);
  });

  test('whoever leaves is let go, however much is said', async () => {
    const own = await startServer();
    try {
      const { id, host } = await made(own);
      const all = await Promise.all(Array.from({ length: 9 }, () => own.enter(id, person())));
      for (const one of all) for (let i = 0; i < 38; i++) one.say({ t: 'time', c: i });
      await all[0].next('error', (error) => error.code === 'fast');
      all[1].say({ t: 'bye' });
      assert.equal(await all[1].closed, 1000);
      await host.next('room', (room) => room.members.length === 9);
    } finally {
      await own.stop();
    }
  });

  test('a guest who keeps asking for the host takes nothing from it', async () => {
    const { id, host } = await made();
    const guest = await server.enter(id, person());
    await guest.next('room');
    for (let i = 0; i < 35; i++) guest.say({ t: 'host' });
    guest.say({ t: 'time', c: 1 });
    await guest.next('time');
    host.say({ t: 'time', c: 2 });
    await host.next('time');
    assert.equal(host.heard.filter((msg) => msg.t === 'there').length, 0);
    // Silent for longer, it is asked, once.
    await server.skip(31_000);
    for (let i = 0; i < 4; i++) guest.say({ t: 'host' });
    await host.next('there');
    host.say({ t: 'here' });
    await guest.next('room', (room) => room.due === null && !room.hostIdle);
    assert.equal(host.heard.filter((msg) => msg.t === 'there').length, 0);
  });

  test('takes nonsense for nothing', async () => {
    const { host } = await made();
    for (const msg of ['', '{', '[]', 'null', '7', '"x"', '{"t":"what"}', '{"t":["media"]}', '{"t":"media","after":0,"media":{"a":1}}',
      '{"t":"state","m":0,"pos":-1}', '{"t":"state","m":0,"pos":"9"}', '{"t":"__proto__"}']) host.say(msg);
    host.say('x'.repeat(13_000));
    assert.equal((await host.next('error', (error) => error.code === 'big')).code, 'big');
    host.say({ t: 'time', c: 1 });
    await host.next('time');
    host.say({ t: 'everyone', on: false });
    const room = await host.next('room', (one) => !one.everyone);
    assert.deepEqual([room.m, room.pos, room.playing], [0, 0, false]);
  });
});

describe('sleep and the end', () => {
  test('forty people in all, whoever leaves for good, and a sleep loses none of them', async () => {
    const own = await startServer();
    try {
      const { id, host } = await made(own);
      const enter = async () => own.enter(id, person({ who: sealed(600) }));
      for (let i = 1; i < 40; i++) {
        const one = await enter();
        assert.equal(one.status, 101, `${i}`);
        for (const msg of [{ t: 'found', m: 0 }, { t: 'ready', m: 0 }, ...Array(3).fill([{ t: 'wait', m: 0 }, { t: 'ready', m: 0 }]).flat()]) one.say(msg);
        await one.next('room', (room) => room.members.some((each) => each.id === room.you && each.ready));
        if (i % 2 === 0) one.say({ t: 'bye' });
        else one.leave();
        await one.closed;
        await own.skip(10_000);
      }
      assert.deepEqual([(await enter()).status, (await enter()).error], [403, 'full']);
      await sleep(own, id);
      host.say({ t: 'everyone', on: false });
      assert.equal((await host.next('room', (room) => !room.everyone)).members.length, 1);
    } finally {
      await own.stop();
    }
  });

  test('forty people whose phones are all locked are still there after a sleep', async () => {
    const own = await startServer();
    try {
      const { id, host } = await made(own);
      for (let i = 1; i < 40; i++) {
        const one = await own.enter(id, person({ who: sealed(600) }));
        for (const msg of [{ t: 'ready', m: 0 }, ...Array(3).fill([{ t: 'wait', m: 0 }, { t: 'ready', m: 0 }]).flat(), { t: 'away', on: true }]) one.say(msg);
        await one.next('room', (room) => room.members.some((each) => each.id === room.you && each.away));
        one.leave();
        await one.closed;
        await own.skip(10_000);
      }
      await sleep(own, id);
      host.say({ t: 'everyone', on: false });
      const { members, you } = await host.next('room', (room) => !room.everyone);
      assert.equal(members.length, 40);
      assert.ok(members.every((one) => one.away || one.id === you));
    } finally {
      await own.stop();
    }
  });

  test('nothing is lost in a sleep, and the connections go on', async () => {
    const own = await startServer();
    try {
      const { id, host } = await made(own);
      const guest = await own.enter(id, person());
      await guest.next('room');
      await play(host, 0, { pos: 100 });
      host.say({ t: 'chat', x: 'before' });
      await guest.next('chat');
      host.say({ t: 'ready', m: 1 });
      guest.say({ t: 'ready', m: 1 });
      const awake = await guest.next('room', (room) => room.members.every((one) => one.ready));
      host.say({ t: 'state', m: 1, playing: false, pos: 321 });
      const paused = await guest.next('room', (room) => room.pos === 321);
      const { rows } = await own.test(`room?room=${id}`);
      await sleep(own, id);
      guest.say({ t: 'state', m: 1, playing: true });
      const on = await host.next('room', (room) => room.playing && room.seq > paused.seq);
      assert.ok(on.pos >= 321 && on.pos < 330);
      assert.ok(paused.seq > awake.seq);
      assert.ok(on.members.every((one) => one.ready));
      const late = await own.enter(id, person());
      const { list } = await late.next('chats');
      assert.deepEqual(list.map((chat) => chat.x), ['before']);
      assert.equal(Object.keys((await host.next('people', (msg) => Object.keys(msg.who).length === 3)).who).length, 3);
      assert.ok((await own.test(`room?room=${id}`)).rows <= rows + 2);
    } finally {
      await own.stop();
    }
  });

  test('a restart that cuts everybody off leaves nobody in the room who isn\'t there', async () => {
    const own = await startServer();
    try {
      const { id, hello, host } = await made(own);
      for (let i = 1; i < MAX_MEMBERS; i++) await own.enter(id, person());
      await play(host, 0, { pos: 3_000, playing: false });
      await cut(own, id);
      const back = await own.enter(id, { ...hello, make: undefined });
      const room = await back.next('room');
      assert.deepEqual([room.members.length, room.m, room.pos, room.host], [1, 1, 3_000, room.you]);
      assert.equal((await own.enter(id, person())).status, 101);
    } finally {
      await own.stop();
    }
  });

  test('a restart brings nobody back as away who is long gone, and keeps whom the row already has as cut off', async () => {
    const own = await startServer();
    try {
      const { id, hello, host } = await made(own);
      const enter = async () => {
        const guest = await own.enter(id, person());
        return [guest, (await guest.next('room')).you];
      };
      const lock = async (guest, other) => {
        guest.say({ t: 'away', on: true });
        await other.next('room', (room) => room.members.some((one) => one.away));
        guest.leave();
        await guest.closed;
        await other.next('room');
      };
      const [gone] = await enter();
      // The row is written with the word itself, and not again as the phone is cut off.
      await own.skip(4 * 60_000);
      await lock(gone, host);
      await own.skip(60 * 60_000);
      await cut(own, id);
      const back = await own.enter(id, { ...hello, make: undefined });
      assert.deepEqual((await back.next('room')).members.map((one) => one.away), [false]);
      // This time a row comes after it.
      const [locked, you] = await enter();
      await lock(locked, back);
      await own.skip(4 * 60_000);
      back.say({ t: 'everyone', on: false });
      await back.next('room', (room) => !room.everyone);
      await cut(own, id);
      const again = await own.enter(id, { ...hello, make: undefined });
      assert.deepEqual((await again.next('room')).members.filter((one) => one.away).map((one) => one.id), [you]);
      await own.skip(AWAY_MS - 4 * 60_000);
      again.say({ t: 'everyone', on: true });
      assert.equal((await again.next('room', (room) => room.everyone)).members.length, 1);
    } finally {
      await own.stop();
    }
  });

  test('no number comes a second time after a restart that cuts everybody off', async () => {
    const own = await startServer();
    try {
      const { id, hello, host } = await made(own);
      await play(host);
      let last = 0;
      for (const x of ['one', 'two']) {
        host.say({ t: 'chat', x });
        last = (await host.next('chat')).n;
      }
      let seq = 0;
      for (let i = 1; i <= 8; i++) {
        host.say({ t: 'state', m: 1, playing: i % 2 === 0, pos: 50 * i });
        ({ seq } = await host.next('room', (room) => room.pos >= 50 * i));
      }
      await cut(own, id);
      const back = await own.enter(id, { ...hello, make: undefined });
      assert.deepEqual((await back.next('chats')).list.map((chat) => chat.x), ['one', 'two']);
      assert.ok((await back.next('room')).seq > seq);
      back.say({ t: 'chat', x: 'three' });
      assert.ok((await back.next('chat')).n > last);
    } finally {
      await own.stop();
    }
  });

  test('the chat of a long evening is still there after a sleep, but for the last minutes', async () => {
    const own = await startServer();
    try {
      const { id, host } = await made(own);
      const guest = await own.enter(id, person());
      await guest.next('room');
      for (let i = 1; i <= 260; i++) {
        (i % 2 ? host : guest).say({ t: 'chat', x: `n${i}` });
        await own.skip(20_000);
        await host.next('chat', (chat) => chat.n === i);
      }
      const { rows } = await own.test(`room?room=${id}`);
      assert.ok(rows > 200 && rows < 215, `${rows}`);
      await sleep(own, id);
      const late = await own.enter(id, person());
      const { list } = await late.next('chats');
      assert.ok(list.at(-1).n >= 260 - 31, `${list.at(-1).n}`);
      // What is said now isn't written down any more: a restart loses it, but gives its number to nothing else.
      host.say({ t: 'chat', x: 'lost' });
      const { n } = await late.next('chat');
      await cut(own, id);
      const back = await own.enter(id, person());
      assert.ok((await back.next('chats')).list.every((chat) => chat.x !== 'lost'));
      back.say({ t: 'chat', x: 'new' });
      assert.ok((await back.next('chat')).n > n);
    } finally {
      await own.stop();
    }
  });

  test('goes on when nothing can be written down any more, and says so for a new film', async () => {
    const own = await startServer();
    try {
      const { id, hello, host } = await made(own);
      const guest = await own.enter(id, person());
      await guest.next('room');
      await play(host);
      await guest.next('media');
      await own.test('broken?on=1');
      host.say({ t: 'chat', x: 'hello' });
      assert.equal((await guest.next('chat')).x, 'hello');
      await own.skip(4 * 60_000);
      host.say({ t: 'state', m: 1, playing: false, pos: 40 });
      assert.equal((await guest.next('room', (room) => !room.playing)).pos, 40);
      host.say({ t: 'media', after: 1, media: 'next' });
      assert.equal((await host.next('error')).code, 'closed');
      assert.deepEqual(await host.next('room').then((room) => [room.m, room.pos]), [1, 40]);
      await sleep(own, id);
      const back = await own.enter(id, { ...hello, make: undefined });
      assert.equal(back.status, 101);
      assert.equal((await back.next('media')).m, 1);
      assert.equal((await back.next('room')).pos, 40);
      const none = await own.enter(newId(), person({ host: newToken(), make: true }));
      assert.deepEqual([none.status, none.error], [503, 'closed']);
      await own.test('broken?on=0');
      host.leave();
    } finally {
      await own.stop();
    }
  });

  test('a room that couldn\'t be deleted is deleted later', async () => {
    const own = await startServer();
    try {
      const { id, host } = await made(own);
      host.leave();
      await host.closed;
      await own.skip(EMPTY_MS + 1_000);
      await own.test('broken?on=1');
      assert.equal((await own.test(`alarm?room=${id}`)).isOver, false);
      await own.test('broken?on=0');
      assert.deepEqual(await own.test(`alarm?room=${id}`), { isOver: true, kept: 0 });
    } finally {
      await own.stop();
    }
  });

  test('a room ends ten minutes after the last one left, and nothing of it is kept', async () => {
    const own = await startServer();
    try {
      const { id, hello, host } = await made(own);
      await play(host);
      host.leave();
      await host.closed;
      await own.skip(EMPTY_MS - 60_000);
      assert.equal((await own.test(`alarm?room=${id}`)).isOver, false);
      const back = await own.enter(id, { ...hello, make: undefined });
      assert.equal(back.status, 101);
      assert.equal((await back.next('media')).m, 1);
      back.leave();
      await back.closed;
      await own.skip(EMPTY_MS + 1_000);
      const over = await own.test(`alarm?room=${id}`);
      assert.deepEqual([over.isOver, over.kept], [true, 0]);
      assert.equal((await own.enter(id, person())).status, 404);
    } finally {
      await own.stop();
    }
  });

  test('a room ends after twelve hours whoever is in it, and its code makes a new one', async () => {
    const own = await startServer();
    try {
      const { id, host } = await made(own);
      await own.skip(LIFE_MS + 1_000);
      const over = await own.test(`alarm?room=${id}`);
      assert.deepEqual([over.isOver, over.kept], [true, 0]);
      assert.equal(await host.closed, 4003);
      const next = await own.enter(id, person({ host: newToken(), make: true }));
      assert.equal((await next.next('room')).m, 0);
    } finally {
      await own.stop();
    }
  });
});
