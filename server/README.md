# The server for sync and watch parties

One Cloudflare Worker: sync between a person's devices in D1, each watch party a Durable Object of its own. An app that was built without its address offers neither.

**What it can know:** that a space or a room exists, how big and when, how many are in a room, whether they are loading and at which second of the film. **What it can't:** titles, names, chat, history, addresses of repositories, and the codes. All of that comes sealed by the app.

The rules and the room of the watch party are after `party-worker` of [SkyStream Dev](https://github.com/Latrixz/skystream-dev) by Latrixz, under the GPL-3.0 like all of this.

## On this machine

```sh
npm ci --ignore-scripts
npm test       # against Cloudflare's own runtime, on this machine alone
npm start      # answers on http://127.0.0.1:8799 until it is stopped, and keeps nothing
```

The app for it: `--dart-define=SKYSTREAM_SERVER=http://127.0.0.1:8799`; on an Android emulator `http://10.0.2.2:8799`.

## Putting it online

```sh
npm run setup      # signs in, makes all it needs, and shows the address; later it brings a new version
npm run remove     # deletes the server and its database
```

[docs/own-server.md](../docs/own-server.md) is the guide to it, for people who have never used Cloudflare. A second server beside the first: `npm run setup -- --name another`, whose settings lie in a file of their own. A `wrangler.jsonc` that was made by hand stays as it is.

By hand it is the same:

```sh
npm ci --ignore-scripts
cp wrangler.example.jsonc wrangler.jsonc
npx wrangler login --scopes account:read user:read workers:write workers_scripts:write d1:write
npx wrangler d1 create sync-and-party          # its id goes into wrangler.jsonc
npx wrangler d1 execute sync-and-party --remote --file schema.sql
npx wrangler deploy
openssl rand -hex 32 | npx wrangler secret put SALT   # until then every answer is 503
```

- `wrangler.jsonc` is not for git, and no account number, id or secret belongs into any file of the repository. The app gets SkyStream's own address at build time, as `SKYSTREAM_SERVER`; a person can enter another one in its settings.
- **A domain later:** add it as a custom domain and leave `workers_dev` on. The apps that know the old address go on, in the same rooms and spaces.
- **To turn a part off:** `OFF` in `wrangler.jsonc` to `sync`, `party` or `sync, party`, and `npx wrangler deploy`.
- **To set the database back** is safe only with `UPDATE spaces SET n = n + 1000000` right after it: else a device that knew more than the old state takes the next bundles for ones it has.
- This server is for sync and watch parties alone. Updates and downloads of the app stay on GitHub.
- A new version breaks the connections of parties that run; the apps come back by themselves, and the room goes on.

## What a server says of itself

`GET /v1/server` is asked before an app keeps an address that somebody typed or scanned:

```jsonc
{"now":1798430000000,"server":"sync-and-party","version":1,"sync":true,"party":true}
```

`version` goes up when the app needs something of a server that an older one can't do. `sync` and `party` are false where `OFF` turns them off. A server without its secret or its tables answers 503 `closed`, like for everything else.

## Codes, keys and sealing

- **Letters of a code:** `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (no I, O, 0, 1). Shown in fours; typed in any case, with or without spaces and dashes. A party's code has 8 letters, a device's 12.
- **The app makes every code itself**, from the system's random numbers. The server never sees one, only an id made from it.
- **From a code to its key:** PBKDF2-HMAC-SHA256, 200,000 rounds (0.16 s on a Mac, a few seconds on a weak TV), salt `skystream party v1` or `skystream pair v1`, 32 bytes. From those by HKDF-SHA256: the `id` (16 bytes, 32 hex letters: the only thing the server gets) and the key that seals.
- **Sealed** means: base64url without padding of `1 | nonce (12, random) | ChaCha20-Poly1305(text, 0x80, zeros up to a step of 64) | tag (16)`, so that a length tells no title. What a piece belongs to is bound to it, so that the server can't pass one off as another.

**What a party's eight letters are worth:** 40 bits. Nobody finds a running room by trying: each try costs the slow hash, and an address has 14 an hour. Somebody who runs the server and records everything could compute the keys of all 2^40 codes once, which is roughly a year on one fast graphics card and days on many, and could then read the titles, names and chat of every party ever recorded, not only of one: the salt has to be the same for all, since whoever types a code knows nothing else. Ten letters would make that a thousand times as long. A device's twelve letters (60 bits) are beyond that.

## Party

### Coming in
`GET wss://<server>/v1/party/<room id>` with the header `x-hello`: base64url of this JSON:

| Field | |
|---|---|
| `secret` | 32 random bytes as base64url (22 to 64 letters are taken), new for each party, kept while it lasts. Who comes back with it is the same person; the others see a hash of it. |
| `who` | sealed: name and picture (at most 380 bytes before sealing, 600 letters sealed) |
| `make` | `true` only when the room is made; each time counts as one of the day's six |
| `pass` | on every return: what `people` said on coming in. With it a neighbour's wrong codes keep nobody out |
| `host` | 32 random bytes by whoever makes it, sent on every return too |

A refusal comes instead of the connection, with `{"now":…,"error":"…"}` and sometimes `retry` in seconds:

| | |
|---|---|
| 404 | no such room, or it has ended |
| 409 | `make`: that code is taken; make another (it practically never happens) |
| 403 | full: ten are in it, or forty have been |
| 429 | too many wrong codes in this hour, or too many rooms on this day, from this address: "try again later" |
| 503 | the server is switched off, or can't keep a new room today |
| anything else, 1027 among them | over the day's limit of all, or no network: "later" |

**Staying connected:** the protocol's own pings, every 25 s. Nothing of our own: they are free and wake nothing. After a break: again after 1, 2, 4, 8, 15, 15 … s, given up after 3 minutes.

### The room says
All JSON with `t`. On coming in, in this order: `people`, `media` (if there is one), `chats`, `room`.

```jsonc
{"t":"room","seq":12,"you":"9f3a…","host":"9f3a…",
 "hostIdle":false,        // the host is gone or away: until then everybody may do what the host may
 "everyone":true,         // the others may pause and go on
 "m":3,                   // the counter of what plays; 0 = nothing chosen yet
 "playing":true,"pos":1234.5,"at":1798430000000,   // the place in seconds at that moment of the server's clock
 "due":1798430030000,     // or null: see "due" below
 "members":[{"id":"9f3a…","found":true,"ready":true,"none":false,"waiting":false,"away":false,"slow":false}]}
{"t":"media","m":3,"media":"<sealed>"}             // what plays; on coming in and when it changes, before its `room`
{"t":"people","who":{"9f3a…":"<sealed>"},"pass":"…"}   // everybody's name and picture; on coming in, and without `pass` when somebody comes
{"t":"chats","list":[{"n":6,"from":"9f3a…","at":1798…,"x":"<sealed>"}]}   // the last 50
{"t":"chat","n":7,"from":"9f3a…","at":1798…,"x":"<sealed>"}               // also to who wrote it
{"t":"time","c":<yours>,"s":1798430000123}
{"t":"error","code":"rights|late|big|fast|closed"}  // `rights`, `late` and `closed` are followed by `room`
{"t":"there"}                                       // only to the host: answer {"t":"here"} at once
```

**Where the film is:** while `playing` and nobody has `waiting`: `pos + (server's now - at) / 1000`; else `pos`. A `room` with a smaller `seq` than the last one is old: leave it. `seq` and a chat's `n` only ever rise, but not by one each time: after a restart of the server they leave many out, and nothing is missing there.

### The app says

| Message | Who | |
|---|---|---|
| `{"t":"media","after":2,"media":"<sealed>","pos":0,"playing":false}` | host | the film or the next episode; `after` is the `m` it follows. If the room has gone on: error `late`, and `media` and `room` as they are now. At most 8,000 letters sealed. With `playing: false` nobody is waited for: people look for a source in peace. |
| `{"t":"found","m":3}` | each | has a source, before anything runs; takes `none` back |
| `{"t":"ready","m":3}` | each | loaded, can play; also after a `wait`; takes `none` back |
| `{"t":"none","m":3}` | each | no source: nobody waits for this one |
| `{"t":"wait","m":3}` | each | stalled for 4 s and longer. Counts for who was `ready`. The first three hold everybody up to 30 s; the fourth within 5 minutes sets `slow` instead: that one catches up alone, until the next `ready` |
| `{"t":"state","m":3,"playing":true,"pos":1234.5}` | host; the others only pause and go on, if `everyone` | a jump is `pos`; from the others `pos` isn't looked at: the room knows the place |
| `{"t":"everyone","on":false}` | host | |
| `{"t":"away","on":true}` | each | the app is in the background or the player was left: nobody waits for this one. Who then drops out without a `bye` stays among `members` as away until the first `room` after ten minutes, since a phone cuts an app in the background off after seconds; that one takes none of the ten places and is never made host |
| `{"t":"chat","x":"<sealed>"}` | each | 300 characters before sealing, 2,400 letters sealed; 5 at once, then one every 2 s, else `fast` |
| `{"t":"host"}` | the others | "is the host still there?": see below |
| `{"t":"here"}` | host | the answer to `there` |
| `{"t":"time","c":<any number>}` | each | the clock, see below |
| `{"t":"due"}` | each | see below |
| `{"t":"bye"}` | each | leaves for good; without it a place is kept |

**The start:** the first `playing: true` of an `m`, in `media` or in a `state`, sets everybody present to `waiting` who isn't `ready`, `none` or `away`: up to 30 s. Whoever comes later catches up alone.

**When the day's rows are used up for everybody,** a party that runs goes on, chat and pauses too. Only a new film is refused, with `closed`: it would be lost in the next sleep.

**How much:** a person may say 40 things at once, and one more every 10 s, whatever connection they come by; more closes it with 4005. A whole room has 300 at once and one more every 4 s, then `fast`. One message has at most 12 KB, a room 100 changes of what plays and 40 people in all; one who comes with another `who` counts as a new one.

**The clock:** four `time` in the first second, then one every ten minutes and one after a return from the background. Measure on a clock that only runs forward, and keep the answer with the shortest way. More often costs money and brings nothing: two clocks part by a hundredth of a second in ten minutes.

**`due`:** a room asleep does nothing by itself. When something becomes due by time alone (30 s of waiting are over; the host didn't answer; the host has been gone for 60 s and somebody else takes over), `room.due` says when. The host sends `{"t":"due"}` at that moment, the others one to two seconds later if no new `room` has come. The room looks at its own clock; a `due` too early does nothing.

**The room ends** 10 minutes after the last one left, at the latest after 12 hours: by an alarm of its own, since nobody is there to say `due`. Then all of it is deleted, the sealed chat too. Close codes: 4002 the same person came in from another place, 4003 the room is over, 4005 far too many messages. Anything else is a break: come back.

**A dead connection** (a phone out of range, a computer that was closed) stays among `members` until Cloudflare notices, and its pages put no number on that.
- Who holds everybody up for 30 s and doesn't get `ready` is set aside, and is not waited for again until heard from. The host is asked `there` first, as below.
- **The host:** nobody has to beat for this. When somebody sends what only the host may do, the room answers `rights` and, if it hasn't heard the host for 30 s, asks it `there`. Without an answer `due` comes after 10 s, then `hostIdle` is true and everybody may do it; 60 s later the one who is in longest becomes host. So send what the viewer pressed even if you know that only the host may, and show it when `room` allows it. And when the film has been over for 10 s without a new title, send `{"t":"host"}`: the same question without pressing anything.

## Sync

A **space** is one sealed log. Its secret is 32 random bytes; from it by HKDF: the space's id, a token to write with, and the key. The server has the id and a hash of the token.

**One row holds a whole space:** its last number, and the bundles since the last full copy, one behind the other in one text. A device's bundle is hung on by rewriting that row: one row written, whatever the length. A full copy lies in one to three rows of its own, which the next full copy overwrites, and the same write cuts the bundles it covers out of the text. So nothing is ever deleted in normal use, and packing costs two to four rows, about once in 30 bundles.

`POST /v1/sync/<id>`, `authorization: Bearer <token>` (32 random bytes as base64url):

```jsonc
{"after":41,                     // the last number this device knows; 0 for a newcomer
 "add":"<sealed>",               // optional: what it has to tell, packed and sealed; at most 48,000 letters
 "make":true,                    // only when the space is made
 "full":{"upto":41,"parts":["<sealed>"]}}   // optional, instead of `add`: everything, as known at 41; at most 3 parts of 250,000 letters
```
```jsonc
{"now":1798430000000,            // the server's time, for clocks that are ahead
 "n":43,                         // the last number now, its own included: the next `after`
 "new":[{"n":42,"at":1798…,"body":"<sealed>"}],     // what came after `after`, without its own
 "full":{"upto":30,"parts":["<sealed>"]},           // only for who knows less than 30: first this, then `new`
 "alone":true,                   // no second device has taken a short code yet
 "pack":true,                    // the log is getting long: send `full` when there is time
 "kept":true}                    // the `full` that was sent stands there now
```

Every answer of ours has `now`, a refusal too; one without it isn't ours. With 200 `add` is taken, and so is `full` if the answer has `kept`; without it a full copy at least as new was there already. What is sealed is letters, digits, `-` and `_`, and may be several pieces with a dot between them.

| | |
|---|---|
| 400 `form`, 401 `token` | a fault of the app |
| 404 `gone` | no such space, or it was deleted ("Stop syncing", "New code", unused for long). The same for a wrong token. |
| 409 `pack` | the log is full, or a first `full` came after somebody else's first `add`. Nothing was taken; the answer has `new` as usual: apply it, send `full`, then `add` again |
| 409 `taken` | `make` on an id that somebody else has |
| 413 `big` | too long; 413 `alone`: more than one part while the space has one device |
| 429 `limit` | with `retry` in seconds. `add` or `full` was not taken; `n` and `new` are there as usual |
| 507 `full` | no room for new spaces on the server |
| 503, or an answer that isn't ours | closed, or over the day's limit: later |

`DELETE /v1/sync/<id>` takes everything away at once. Sending the same `add` twice does no harm: the merge is on the device, and the newer change wins, record by record.

**Adding a device:** the first one makes a code of 12 letters, seals the space's secret with it and sends `POST /v1/pair/<id>` with its `Bearer` token and `{"space":"<space id>","body":"<sealed>"}` (at most 400 letters); it gets `until`. The second one types or scans the code and sends `POST /v1/pair/<id>/take`: it gets `body`, and the server deletes it in the same step. After 10 minutes it is gone too. 404 `unknown`: no such code, or not any more. 409 `taken`: make another code. The first one sees the newcomer when `alone` is gone from an answer.

**The app's rule:** any refusal and any odd answer means "later", with waits that grow. Nothing else in the app ever waits for the server.

## Limits against misuse

A family or a mobile network can share one address, so these stop a script and not a person. An address is kept only as a keyed hash, another one each day (for the spaces made: each month); with IPv6 it is the /56, since a home often has 256 networks.

| | |
|---|---|
| spaces made | 5 a day and address, 30 in thirty days |
| rooms made | 6 a day and address, one under an old code too |
| rows written by syncing | 1,500 a day and address, counted by samples of 25; 300 a day and space |
| wrong codes | 14 an hour and address, of rooms and devices together; then the right one is refused as well. To ask for a new room counts as one, and so does a short code that could not be left. Counted in the same step as the look, so that many at once are like many in a row. Who comes back into a room with its `pass` isn't asked. |
| a space with one device | one part of a full copy (250,000 letters), and gone 7 days after it was made |
| a space unused | gone after 180 days, after 30 if it was never used for longer than two weeks |
| what a room writes down | what it needs; from 200 rows on the rest (chat, the place) every ten minutes |
| everybody together | no new spaces from 80,000 rows a day or 400 MB kept on (507); those that are there go on |

A wrong or random room id wakes nothing and makes nothing: the Worker looks it up first.

**Two switches without a new app:** the variable `OFF` is `sync`, `party` or both; the answer is 503 then. Without the secret `SALT` the server does nothing at all.

## What it costs

Counted by `test/costs.test.js` against Cloudflare's own runtime; it prints these figures. A phone, a tablet and a TV ask each time the app is opened. A computer asks once a minute at most as its window is used again, so one that is switched to all day costs 60 requests an hour and no more; none is in the first row.

| | Requests | Rows written |
|---|---|---|
| Two devices that share a space, one day: three hours of films on the TV, the phone taken up twenty times, Library or Home opened there and here | 38 | 11 to 13 in D1 |
| A party of four, one hour, 30 lines of chat, a pause every 12 minutes | 4, and 9 of the room | 53 of the room, 3 in D1 |
| One greedy address that does all it is allowed to, one day | 2,714, and 384 of the rooms | 2,021 in D1, 1,428 of the rooms; 3.8 MB kept, and 22 MB in thirty days |

The free plan has, for everybody together and per day until midnight UTC: 100,000 requests, 100,000 rows written in D1, 100,000 requests and 100,000 rows written of the rooms; and 500 MB in one database. So it carries about 5,200 syncing devices a day (by requests), or about 1,800 hours of parties of four (by rows).

**What can't be limited here:** each request is counted by Cloudflare before our code sees it. A script that asks 100,000 times uses up the day for everybody, whatever it gets as an answer; the apps then say "later" until midnight UTC, and nothing is lost on the devices. Against that helps only what stands before the Worker: a domain of one's own, whose free plan has one rule that limits an address (counted and blocked for 10 s at a time), or the paid plan, whose 10 million requests a month are 330,000 a day, with a spending limit.

Why it is built like this:
- The protocol's pings are free and don't wake a sleeping room. Whether automatic answers count isn't said, so there are none.
- Incoming messages: 20 count as one request. Outgoing: free. A room that sleeps, or is about to, costs no time. An alarm is a request, and setting one is a row written. A deleted row counts as a row written.
