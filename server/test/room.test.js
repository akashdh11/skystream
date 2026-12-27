import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import {
  askHost, ASK_MS, AWAY_MS, EMPTY_MS, endsAt, heard, HEARD_MS, HOLD_MS, HOLDS_WITHIN_MS, HOST_GONE_MS, join, leave, LIFE_MS, MAX_MEMBERS,
  newRoom, nextDue, people, positionAt, settleDue, take, view,
} from '../src/room.js';

const T = 1_000_000;
/** A room of [ids], the first of them its host. */
function roomOf(...ids) {
  const room = newRoom('key', T);
  ids.forEach((id, i) => assert.ok(join(room, id, { who: `who${i}`, isMaker: i === 0 }, T + i)));
  return room;
}
const say = (room, id, t, more, now = T + 100) => take(room, id, { t, m: room.m, ...more }, now);
const member = (room, id, now = T) => view(room, now).members.find((p) => p.id === id);
/** One where a film runs, and all have it loaded. */
function running(...ids) {
  const room = roomOf(...ids);
  say(room, ids[0], 'media', { after: 0, media: 'film', pos: 10, playing: true });
  for (const id of ids) say(room, id, 'ready');
  return room;
}

describe('coming and going', () => {
  test('the one who made it is the host, and ten fit in', () => {
    const room = roomOf(...Array.from({ length: MAX_MEMBERS }, (_, i) => `p${i}`));
    assert.equal(room.host, 'p0');
    assert.equal(join(room, 'late', { who: 'x', isMaker: false }, T), false);
    leave(room, 'p3', T, { forGood: true });
    assert.equal(join(room, 'late', { who: 'x', isMaker: false }, T), true);
    assert.equal(people(room, T).who.late, 'x');
  });

  test('a host back within a minute is still the host; after it somebody else is, and stays it', () => {
    const room = roomOf('a', 'b', 'c');
    leave(room, 'a', T + 1000);
    assert.equal(view(room, T).hostIdle, true);
    assert.equal(nextDue(room), T + 1000 + HOST_GONE_MS);
    join(room, 'a', { who: 'who0', isMaker: true }, T + 2000);
    assert.equal(room.host, 'a');
    assert.equal(nextDue(room), null);
    leave(room, 'a', T + 3000);
    assert.equal(settleDue(room, T + 3000 + HOST_GONE_MS - 1), false);
    assert.equal(settleDue(room, T + 3000 + HOST_GONE_MS), true);
    assert.equal(room.host, 'b');
    join(room, 'a', { who: 'who0', isMaker: true }, T + 90_000);
    assert.equal(room.host, 'b');
  });

  test('a host that says goodbye hands over at once', () => {
    const room = roomOf('a', 'b');
    leave(room, 'a', T, { forGood: true });
    assert.equal(room.host, 'b');
  });

  test('it ends ten minutes after the last one left, and after twelve hours in any case', () => {
    const room = roomOf('a');
    assert.equal(endsAt(room), T + LIFE_MS);
    leave(room, 'a', T + 5000);
    assert.equal(endsAt(room), T + 5000 + EMPTY_MS);
    join(room, 'a', { who: 'who0', isMaker: true }, T + 6000);
    assert.equal(endsAt(room), T + LIFE_MS);
  });
});

describe('one who was away as the connection broke', () => {
  /** b has said that it is away, and its phone has cut it off since. */
  function cutOff(...ids) {
    const room = running(...ids);
    say(room, 'b', 'away', { on: true }, T + 1000);
    leave(room, 'b', T + 2000);
    return room;
  }
  const ids = (room, now) => view(room, now).members.map((p) => p.id);

  test('stays in the list as away, with its name, for ten minutes', () => {
    const room = cutOff('a', 'b');
    assert.deepEqual(member(room, 'b', T + 3000), { id: 'b', found: false, ready: false, none: false, waiting: false, away: true, slow: false });
    assert.equal(people(room, T + 3000).who.b, 'who1');
    assert.deepEqual(ids(room, T + 2000 + AWAY_MS - 1), ['a', 'b']);
    assert.deepEqual(ids(room, T + 2000 + AWAY_MS), ['a']);
    assert.deepEqual(Object.keys(people(room, T + 2000 + AWAY_MS).who), ['a']);
  });

  test('is there again when it comes back, and gone at once with a goodbye or if it wasn\'t away', () => {
    const room = cutOff('a', 'b', 'c');
    join(room, 'b', { who: 'who1', isMaker: false }, T + 5000);
    assert.equal(member(room, 'b', T + 5000).away, false);
    leave(room, 'b', T + 6000);
    assert.deepEqual(ids(room, T + 6000), ['a', 'c']);
    say(room, 'c', 'away', { on: true }, T + 7000);
    leave(room, 'c', T + 8000, { forGood: true });
    assert.deepEqual(ids(room, T + 8000), ['a']);
  });

  test('takes none of the ten places, and finds the party full like anybody else', () => {
    const all = Array.from({ length: MAX_MEMBERS - 2 }, (_, i) => `p${i}`);
    const room = cutOff('a', 'b', ...all);
    assert.equal(join(room, 'late', { who: 'x', isMaker: false }, T + 3000), true);
    assert.equal(ids(room, T + 3000).length, MAX_MEMBERS + 1);
    assert.equal(join(room, 'later', { who: 'y', isMaker: false }, T + 3000), false);
    assert.equal(join(room, 'b', { who: 'who1', isMaker: false }, T + 3000), false);
    assert.equal(member(room, 'b', T + 4000).away, true);
  });

  test('holds nobody up, and says nothing about the next film', () => {
    const room = running('a', 'b');
    say(room, 'b', 'none');
    say(room, 'b', 'away', { on: true });
    leave(room, 'b', T + 2000);
    say(room, 'a', 'media', { after: 1, media: 'two', playing: true }, T + 3000);
    assert.deepEqual(Object.keys(room.waiting), ['a']);
    assert.equal(member(room, 'b', T + 3000).none, false);
  });

  test('hands the party on after the same minute as every host that is gone, and is never given it', () => {
    const [away, gone] = [running('a', 'b', 'c'), running('a', 'b', 'c')];
    say(away, 'a', 'away', { on: true }, T + 1000);
    for (const room of [away, gone]) {
      leave(room, 'a', T + 2000);
      assert.equal(view(room, T + 2000).hostIdle, true);
      assert.equal(nextDue(room), T + 2000 + HOST_GONE_MS);
      assert.equal(settleDue(room, T + 2000 + HOST_GONE_MS - 1), false);
      assert.equal(settleDue(room, T + 2000 + HOST_GONE_MS), true);
      assert.equal(room.host, 'b');
    }
    assert.equal(member(away, 'a', T + 90_000).away, true);
    // The only one left besides the host is one like that: nobody takes over, and nothing is due.
    const room = cutOff('a', 'b');
    leave(room, 'a', T + 3000);
    assert.equal(nextDue(room), null);
    assert.equal(settleDue(room, T + 3000 + HOST_GONE_MS), false);
    assert.equal(room.host, 'a');
  });

  test('makes nothing due, and keeps no room alive', () => {
    const room = cutOff('a', 'b');
    assert.equal(nextDue(room), null);
    const { seq } = room;
    assert.equal(settleDue(room, T + 2000 + AWAY_MS), false);
    assert.equal(room.seq, seq);
    leave(room, 'a', T + 5000);
    assert.equal(endsAt(room), T + 5000 + EMPTY_MS);
  });
});

describe('what plays', () => {
  test('a film chosen before the start holds nobody; the first start waits for whoever has not loaded it', () => {
    const room = roomOf('a', 'b', 'c', 'd');
    assert.deepEqual(say(room, 'a', 'media', { after: 0, media: 'film', playing: false }), { media: true, room: true });
    assert.equal(nextDue(room), null);
    say(room, 'b', 'found');
    say(room, 'c', 'none');
    say(room, 'd', 'ready');
    assert.deepEqual([member(room, 'b').found, member(room, 'c').none, member(room, 'd').ready], [true, true, true]);
    say(room, 'a', 'state', { playing: true, pos: 5 }, T + 200);
    assert.deepEqual(Object.keys(room.waiting).sort(), ['a', 'b']);
    assert.equal(positionAt(room, T + 9000), 5);
    say(room, 'a', 'ready', {}, T + 3000);
    say(room, 'b', 'ready', {}, T + 4000);
    assert.equal(positionAt(room, T + 6000), 7);
    // Paused and gone on: that isn't a first start.
    say(room, 'a', 'state', { playing: false }, T + 6000);
    join(room, 'e', { who: 'e', isMaker: false }, T + 6100);
    say(room, 'a', 'state', { playing: true }, T + 7000);
    assert.equal(positionAt(room, T + 8000), 8);
  });

  test('only one of several "next" counts, and a late word about the last film does nothing', () => {
    const room = running('a', 'b');
    assert.equal(say(room, 'a', 'media', { after: 1, media: 'next', playing: true }).room, true);
    assert.equal(room.m, 2);
    assert.equal(say(room, 'a', 'media', { after: 1, media: 'next' }).error, 'late');
    assert.equal(take(room, 'a', { t: 'state', m: 1, playing: false }, T).error, 'late');
    assert.deepEqual(take(room, 'b', { t: 'ready', m: 1 }, T), {});
    assert.equal(room.m, 2);
  });

  test('a source found by hand takes "none" back, and so does being set aside', () => {
    const room = running('a', 'b');
    say(room, 'b', 'none');
    say(room, 'b', 'ready');
    assert.deepEqual([member(room, 'b').none, member(room, 'b').ready], [false, true]);
    say(room, 'a', 'media', { after: 1, media: 'next', playing: true }, T);
    settleDue(room, T + HOLD_MS);
    assert.equal(member(room, 'b').ready, false);
    say(room, 'b', 'ready', {}, T + HOLD_MS + 1);
    assert.equal(member(room, 'b').ready, true);
  });

  test('nonsense about the place is not taken', () => {
    const room = running('a');
    for (const pos of [-1, NaN, Infinity, '3', 1e9]) {
      const before = positionAt(room, T + 100);
      say(room, 'a', 'state', { pos });
      assert.equal(positionAt(room, T + 100), before);
    }
    assert.equal(say(room, 'a', 'media', { after: 1, media: 'not sealed!' }).error, 'big');
    assert.equal(say(room, 'a', 'media', { after: 1, media: 'x'.repeat(8001) }).error, 'big');
  });
});

describe('who may do what', () => {
  test('the others pause and go on, at the room\'s own place, and never jump or pick', () => {
    const room = running('a', 'b');
    assert.equal(say(room, 'b', 'state', { playing: false, pos: 999 }, T + 1100).room, true);
    assert.equal(positionAt(room, T + 5000), 11);
    assert.equal(say(room, 'b', 'state', { pos: 999 }).error, 'rights');
    assert.equal(say(room, 'b', 'media', { after: 1, media: 'x' }).error, 'rights');
    assert.equal(say(room, 'b', 'everyone', { on: false }).error, 'rights');
  });

  test('the host can take pausing from them', () => {
    const room = running('a', 'b');
    say(room, 'a', 'everyone', { on: false });
    assert.equal(say(room, 'b', 'state', { playing: false }).error, 'rights');
    assert.equal(say(room, 'a', 'state', { playing: false }).room, true);
  });

  test('while the host is away everybody may', () => {
    const room = running('a', 'b');
    say(room, 'a', 'away', { on: true });
    assert.equal(say(room, 'b', 'state', { pos: 50 }).room, true);
    say(room, 'a', 'away', { on: false });
    assert.equal(say(room, 'b', 'state', { pos: 60 }).error, 'rights');
  });

  test('a host that does not answer is idle after ten seconds, and one that does is not', () => {
    const room = running('a', 'b');
    assert.equal(say(room, 'b', 'host').ask, true);
    assert.equal(askHost(room, 'b', T + 1000), true);
    assert.equal(askHost(room, 'b', T + 1001), false, 'asked once');
    assert.equal(nextDue(room), T + 1000 + ASK_MS);
    assert.equal(heard(room, 'a', T + 2000), true, 'kept and told');
    assert.equal(nextDue(room), null);
    assert.equal(askHost(room, 'b', T + 2000 + HEARD_MS - 1), false, 'heard just now');
    assert.equal(askHost(room, 'b', T + 2000 + HEARD_MS), true);
    settleDue(room, T + 2000 + HEARD_MS + ASK_MS);
    assert.equal(view(room, T).hostIdle, true);
    assert.equal(heard(room, 'a', T + 50_000), true);
    assert.equal(view(room, T).hostIdle, false);
    assert.equal(room.hostGoneAt, null);
  });
});

describe('waiting', () => {
  test('all stand while one loads, for thirty seconds at most', () => {
    const room = running('a', 'b');
    say(room, 'b', 'wait', {}, T + 1100);
    assert.equal(positionAt(room, T + 9000), 11);
    assert.equal(nextDue(room), T + 1100 + HOLD_MS);
    settleDue(room, T + 1100 + HOLD_MS);
    assert.equal(positionAt(room, T + 1100 + HOLD_MS + 2000), 13);
  });

  test('the fourth time within five minutes that one catches up alone, until it has', () => {
    const room = running('a', 'b');
    for (let i = 0; i < 3; i++) {
      say(room, 'b', 'wait', {}, T + 1000 * i);
      assert.ok('b' in room.waiting, `${i}`);
      say(room, 'b', 'ready', {}, T + 1000 * i + 500);
    }
    say(room, 'b', 'wait', {}, T + 4000);
    assert.deepEqual([Object.keys(room.waiting).length, member(room, 'b').slow], [0, true]);
    say(room, 'b', 'ready', {}, T + 5000);
    assert.equal(member(room, 'b').slow, false);
    say(room, 'b', 'wait', {}, T + HOLDS_WITHIN_MS + 3000);
    assert.ok('b' in room.waiting, 'long ago counts no more');
  });

  test('who says nothing for thirty seconds isn\'t waited for the next time, until heard; the host is asked first', () => {
    const room = running('a', 'b', 'c');
    say(room, 'a', 'media', { after: 1, media: 'two', playing: true }, T);
    say(room, 'c', 'ready', {}, T);
    settleDue(room, T + HOLD_MS);
    assert.equal(room.askedAt, T + HOLD_MS, 'the host was loading for long: is it there?');
    assert.equal(view(room, T).hostIdle, false);
    heard(room, 'a', T + HOLD_MS + 1);
    say(room, 'a', 'media', { after: 2, media: 'three', playing: true }, T + HOLD_MS + 2);
    assert.deepEqual(Object.keys(room.waiting).sort(), ['a', 'c']);
    heard(room, 'b', T + HOLD_MS + 3);
    say(room, 'a', 'media', { after: 3, media: 'four', playing: true }, T + HOLD_MS + 4);
    assert.deepEqual(Object.keys(room.waiting).sort(), ['a', 'b', 'c']);
  });

  test('nobody waits for one without a source, in the background or gone', () => {
    const room = running('a', 'b', 'c', 'd');
    say(room, 'a', 'media', { after: 1, media: 'two', playing: true }, T);
    say(room, 'a', 'ready', {}, T);
    say(room, 'b', 'none', {}, T);
    say(room, 'c', 'away', { on: true }, T);
    leave(room, 'd', T);
    assert.deepEqual(room.waiting, {});
    assert.equal(positionAt(room, T + 1000), 1);
  });
});

test('each change has a number of its own, and the view says nothing that proves anybody', () => {
  const room = running('a', 'b');
  const before = room.seq;
  say(room, 'b', 'wait');
  assert.equal(room.seq, before + 1);
  assert.equal(JSON.stringify(view(room, T)).includes('key'), false);
  assert.equal(JSON.stringify(view(room, T)).includes('film'), false);
});
