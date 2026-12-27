// What the server costs: a device's day, a party's hour, and what one greedy address can take in a day. The free plan has,
// for everybody together and per day: 100,000 requests, 100,000 rows written in D1 and as many in the rooms.
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { MISSES } from '../src/limits.js';
import { MAX_ADD, MAX_PART, MAX_PARTS } from '../src/sync.js';
import { newId, newToken, sealed, startServer } from './local.js';

let server;
before(async () => {
  server = await startServer();
});
after(() => server.stop());

const HOUR = 3_600_000;
const print = (what, figures) => console.log(`${what}: ${Object.entries(figures).map(([key, n]) => `${key} ${n.toLocaleString('en')}`).join(', ')}`);
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Counts the requests that [play] makes, and what they use. */
async function costOf(play) {
  await server.test('used');
  let requests = 0;
  const { fetch } = server;
  server.fetch = (...all) => {
    requests++;
    return fetch.apply(server, all);
  };
  await play();
  await pause(50);
  delete server.fetch;
  const { d1Read, d1Written, roomWritten, roomAsked, messages } = await server.test('used');
  return { requests, 'D1 rows read': d1Read, 'D1 rows written': d1Written, 'room rows written': roomWritten, 'room requests': roomAsked + Math.ceil(messages / 20) };
}

test('a day of two devices that share a space, three hours of films on the one', async () => {
  server.ip = '192.0.2.10';
  const space = server.space();
  await space.say({ make: true });
  await space.say({ full: { upto: 0, parts: [sealed(20_000)] } });
  let [tv, phone] = [1, 1];
  const cost = await costOf(async () => {
    const tell = async () => {
      tv = (await space.say({ after: tv, add: sealed(700) })).n;
    };
    const look = async () => {
      phone = (await space.say({ after: phone })).n;
    };
    tv = (await space.say({ after: tv })).n; // the TV starts
    for (let i = 0; i < 7; i++) await tell(); // every half hour while a film runs, paused for a minute, left
    for (let i = 0; i < 2; i++) await tell(); // a bookmark, a setting
    for (let i = 0; i < 2; i++) tv = (await space.say({ after: tv })).n; // Library or Home opened, before the films and after them
    tv = (await space.say({ after: tv })).n; // the remote taken up after an hour on Home
    await look(); // the phone starts
    for (let i = 0; i < 20; i++) await look(); // and is taken up again
    for (let i = 0; i < 2; i++) await look(); // Library or Home opened there: less and less often while nothing comes
    for (let i = 0; i < 2; i++) phone = (await space.say({ after: phone, add: sealed(700) })).n; // a bookmark, a setting
  });
  print('Two devices, one day', cost);
  assert.ok(cost.requests === 38 && cost['D1 rows written'] <= 24);
});

test('an hour of a party of four', async () => {
  server.ip = '192.0.2.11';
  const id = newId();
  const cost = await costOf(async () => {
    const person = (more) => ({ secret: newToken(), who: sealed(120), ...more });
    const host = await server.enter(id, person({ host: newToken(), make: true }));
    const all = [host];
    for (let i = 0; i < 3; i++) all.push(await server.enter(id, person()));
    const each = async (msg) => {
      for (const one of all) one.say(msg);
      await pause(5);
    };
    for (let i = 0; i < 4; i++) await each({ t: 'time', c: i });
    host.say({ t: 'media', after: 0, media: sealed(1_500), playing: false });
    await host.next('media');
    await each({ t: 'found', m: 1 });
    await each({ t: 'ready', m: 1 });
    host.say({ t: 'state', m: 1, playing: true });
    for (let minute = 0; minute < 60; minute += 2) {
      await server.skip(120_000);
      const one = all[(minute / 2) % 4];
      if (minute % 10 === 0) await each({ t: 'time', c: minute });
      if (minute % 12 === 0) { // somebody pauses, and goes on
        one.say({ t: 'state', m: 1, playing: false });
        await pause(5);
        one.say({ t: 'state', m: 1, playing: true });
      }
      if (minute % 20 === 0) { // somebody's film stalls
        one.say({ t: 'wait', m: 1 });
        await pause(5);
        one.say({ t: 'ready', m: 1 });
      }
      one.say({ t: 'chat', x: sealed(120) });
      await pause(5);
    }
    await each({ t: 'bye' });
  });
  print('A party of four, one hour', cost);
  assert.ok(cost['room rows written'] < 70 && cost['room requests'] < 15);
});

test('one greedy address, one day', async () => {
  const ip = '192.0.2.66';
  const size = async () => (await server.db.prepare('SELECT 1').all()).meta.size_after;
  const before = await size();
  await server.toMidnight();
  const cost = await costOf(async () => {
    // Spaces: as many as it gets, joined by itself, filled up, and written to until nothing is taken any more.
    const spaces = [];
    for (;;) {
      const space = server.space();
      if ((await space.say({ make: true }, { ip })).status !== 200) break;
      spaces.push(space);
      const code = newId();
      await server.ask(`/v1/pair/${code}`, { ip, token: space.token, body: { space: space.id, body: sealed(400) } });
      await server.ask(`/v1/pair/${code}/take`, { ip });
      await space.say({ full: { upto: 0, parts: Array.from({ length: MAX_PARTS }, () => sealed(MAX_PART)) } }, { ip });
    }
    for (const space of spaces) {
      let n = 1;
      for (;;) {
        const { status } = await space.say({ after: 99_999, add: 'a' }, { ip });
        if (status === 429) break;
        n++;
        if (n % 40 === 0) await space.say({ after: 99_999, full: { upto: n, parts: Array.from({ length: MAX_PARTS }, () => sealed(MAX_PART)) } }, { ip });
      }
      for (let i = 0; i < 100; i++) await server.ask(`/v1/pair/${newId()}`, { ip, token: space.token, body: { space: space.id, body: sealed() } });
      for (let i = 0; i < 5; i++) await space.say({ after: 99_999, add: sealed(MAX_ADD) }, { ip });
    }
    // Rooms: as many as it gets, an hour later since it has guessed too much for this one, and in each new titles, new names, chat, and the last one gone and back.
    await server.skip(HOUR);
    for (;;) {
      const [id, secret] = [newId(), newToken()];
      let host = await server.enter(id, { secret: newToken(), who: sealed(), host: secret, make: true }, { ip });
      if (host.status !== 101) break;
      for (let i = 0; i < 110; i++) {
        if (i % 35 === 34) {
          host.leave();
          await host.closed;
          host = await server.enter(id, { secret: newToken(), who: sealed(600), host: secret }, { ip });
          if (host.status !== 101) break;
        }
        host.say({ t: 'media', after: i, media: sealed(8_000), playing: true });
        await server.skip(4_000);
      }
      host.leave();
      const same = { secret, who: sealed(600), host: secret };
      for (let i = 0; i < 12; i++) {
        host = await server.enter(id, same, { ip });
        if (host.status !== 101) break;
        for (let k = 0; k < 35; k++) {
          host.say({ t: 'chat', x: sealed(2_400) });
          await server.skip(2_000);
        }
        host.leave();
        await host.closed;
      }
      for (let i = 0; i < 60; i++) {
        host = await server.enter(id, { secret: newToken(), who: sealed(600), host: secret }, { ip });
        if (host.status !== 101) break;
        host.leave();
        await host.closed;
        await server.skip(60_000);
      }
    }
    // Wrong codes, every hour of the day.
    for (let hour = 0; hour < 24; hour++) {
      for (let i = 0; i < MISSES + 5; i++) await server.ask(`/v1/pair/${newId()}/take`, { ip });
      await server.skip(HOUR);
    }
  });
  const kept = (await size()) - before;
  print('A greedy address, one day', { ...cost, 'bytes kept': kept });
  assert.ok(cost['D1 rows written'] < 3_200, 'D1 rows written');
  assert.ok(cost['room rows written'] < 2_600, 'room rows written');
  assert.ok(kept < 5_500_000, 'bytes kept');
});
