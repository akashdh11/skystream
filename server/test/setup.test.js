// `npm run setup` and `npm run remove` against a Cloudflare that this file makes up: nobody signs in, and nothing goes online.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { isName, settingsOf, Steps, Stop, withValues } from '../setup_steps.js';

const at = (path) => fileURLToPath(new URL(path, import.meta.url));
const example = readFileSync(at('../wrangler.example.jsonc'), 'utf8');
const SECRET = 'a made-up secret';
const ONE = { id: '1'.repeat(32), name: 'Of one' };
const TWO = { id: '2'.repeat(32), name: 'Of two' };

/** What wrangler would do at Cloudflare. */
class Cloud {
  accounts = [ONE];
  isSignedIn = true;
  isReached = true;
  /** Whether the person presses "Authorize", each time the page opens. */
  allows = [];
  /** Whether Cloudflare takes a sign-in no longer that wrangler still has. */
  isRefused = false;
  /** The commands that fail, by their first words. */
  failing = new Set();
  databases = new Map();
  workers = new Map();
  ran = [];

  constructor(files = new Map()) {
    this.files = files;
  }

  async quiet(args, { account, input }) {
    const said = this.run(args, account, input);
    return { out: '', err: '', isDone: true, ...said };
  }

  async shown(args, { account }) {
    const { isDone = true, targets = [] } = this.run(args, account);
    return { isDone, targets };
  }

  run(args, account, input) {
    const [first, second] = args;
    const what = ['d1', 'secret'].includes(first) ? `${first} ${second}` : first;
    this.ran.push({ what, args, account, input });
    if (this.failing.has(what)) return { isDone: false, err: `made-up trouble in /accounts/${account}/ of somebody@example.test` };
    const settings = () => this.files.get(args[args.indexOf('--config') + 1]);
    const worker = () => /"name": "([^"]*)"/.exec(settings())[1];
    if (what !== 'whoami' && what !== 'login') {
      assert.ok(this.accounts.some((one) => one.id === account), `${what} has to say for which account`);
      assert.notEqual(settings(), undefined, `${what} has to name a file that is there`);
    }
    switch (what) {
      case 'whoami':
        if (!this.isReached) return { isDone: false, err: 'Not logged in. Cloudflare could not be reached' };
        if (this.isRefused) return { isDone: false, err: 'Not logged in. Your auth token has expired and could not be refreshed' };
        return this.isSignedIn
          ? { out: `\n${JSON.stringify({ loggedIn: true, email: 'somebody', accounts: this.accounts }, null, 2)}` }
          : { isDone: false, out: '{"loggedIn":false}' };
      case 'login':
        this.isSignedIn = this.allows.shift() ?? true;
        if (this.isSignedIn) this.isRefused = false;
        return { isDone: this.isSignedIn };
      case 'd1 list':
        return { out: JSON.stringify([...this.databases].map(([name, it]) => ({ name, uuid: it.id })), null, 2) };
      case 'd1 create':
        this.databases.set(args[2], { id: `id-of-${args[2]}`, tables: ['_cf_KV'] });
        return {};
      case 'd1 execute':
        if (args.includes('--json')) {
          return { out: JSON.stringify([{ results: this.databases.get(args[2]).tables.map((name) => ({ name })), success: true }]) };
        }
        this.databases.get(args[2]).tables = ['_cf_KV', 'spaces', 'rooms'];
        return {};
      case 'd1 delete':
        assert.ok(this.databases.delete(args[2]));
        return {};
      case 'deploy':
        this.workers.set(worker(), { secrets: new Map(), version: 0, ...this.workers.get(worker()) });
        this.workers.get(worker()).version++;
        return { targets: [`https://${worker()}.somebody.workers.dev`, 'schedule: 17 3 * * *'] };
      case 'secret list':
        if (!this.workers.has(worker())) return { isDone: false, err: `Worker "${worker()}" not found.` };
        return { out: JSON.stringify([...this.workers.get(worker()).secrets.keys()].map((name) => ({ name, type: 'secret_text' }))) };
      case 'secret put':
        this.workers.get(worker()).secrets.set(args[2], input);
        return {};
      case 'delete':
        return this.workers.delete(worker()) ? {} : { isDone: false, err: 'This is not there. [code: 10090]' };
    }
    throw new Error(`nobody knows "${what}"`);
  }

  /** The commands of the last run that change something. */
  get changes() {
    return this.ran.filter((one) => !one.args.includes('--json') && one.what !== 'secret list').map((one) => one.what);
  }
}

/** Runs the steps as the terminal would. The person gives [answers], and the server answers after [silence] questions. */
async function run(cloud, { name = 'sync-and-party', isRemoval = false, answers = [], silence = 0 } = {}) {
  const path = `wrangler.${name}.jsonc`;
  const said = [];
  let asked = 0;
  cloud.ran = [];
  const steps = new Steps({
    wrangler: cloud,
    settings: {
      path,
      read: () => cloud.files.get(path) ?? '',
      write: (text) => cloud.files.set(path, text),
      remove: () => cloud.files.delete(path),
    },
    example,
    schema: 'CREATE TABLE made_up',
    newSecret: () => SECRET,
    ask: async (question) => {
      said.push(question);
      assert.notEqual(answers.length, 0, `nobody answers "${question}"`);
      return answers.shift();
    },
    say: (text) => said.push(text),
    about: async () => (asked++ < silence ? null : { server: 'sync-and-party', version: 1 }),
    wait: async () => {},
  });
  let stop;
  try {
    await (isRemoval ? steps.remove() : steps.setUp(name));
  } catch (error) {
    if (!(error instanceof Stop)) throw error;
    stop = error.message;
  }
  const text = [...said, stop ?? ''].join('\n');
  for (const secret of [SECRET, ONE.id, TWO.id, 'somebody@']) assert.ok(!text.includes(secret), 'something was shown that is nobody\'s business');
  for (const { args } of cloud.ran) assert.ok(!args.includes(SECRET), 'a secret stood on the command line, where other programs see it');
  return { text, stop, asked };
}

describe('npm run setup', () => {
  test('has the person sign in, makes all there is to make, and shows the address', async () => {
    const cloud = new Cloud();
    cloud.isSignedIn = false;
    const { text, stop } = await run(cloud);
    assert.equal(stop, undefined);
    assert.deepEqual(cloud.changes, ['login', 'd1 create', 'd1 execute', 'deploy', 'secret put']);
    const { args } = cloud.ran.find((one) => one.what === 'login');
    assert.deepEqual(args, ['login', '--scopes', 'account:read', 'user:read', 'workers:write', 'workers_scripts:write', 'd1:write']);
    assert.match(text, /\n {4}https:\/\/sync-and-party\.somebody\.workers\.dev\n/);
    assert.equal(cloud.workers.get('sync-and-party').secrets.get('SALT'), SECRET);
    const file = cloud.files.get('wrangler.sync-and-party.jsonc');
    assert.match(file, /"database_id": "id-of-sync-and-party"/);
    assert.match(file, new RegExp(`"account_id": "${ONE.id}"`));
  });

  test('run once more brings the new version, and nothing else changes', async () => {
    const cloud = new Cloud();
    await run(cloud);
    const file = cloud.files.get('wrangler.sync-and-party.jsonc');
    const { text } = await run(cloud);
    assert.deepEqual(cloud.changes, ['d1 execute', 'deploy']);
    assert.equal(cloud.workers.get('sync-and-party').version, 2);
    assert.equal(cloud.files.get('wrangler.sync-and-party.jsonc'), file);
    assert.match(text, /^Bringing the new version/);
  });

  for (const what of ['d1 create', 'd1 execute', 'deploy', 'secret put']) {
    test(`goes on where it was stopped at "${what}"`, async () => {
      const cloud = new Cloud();
      cloud.failing.add(what);
      const { stop } = await run(cloud);
      assert.match(stop, what === 'deploy' ? /did not take the server/ : new RegExp(`wrangler ${what}\n\nmade-up trouble in /accounts/…/ of …$`));
      cloud.failing.clear();
      assert.equal((await run(cloud)).stop, undefined);
      assert.equal(cloud.databases.size, 1);
      assert.equal(cloud.workers.get('sync-and-party').secrets.get('SALT'), SECRET);
    });
  }

  test('asks which account it is for, until it gets one, and remembers it', async () => {
    const cloud = new Cloud();
    cloud.accounts = [ONE, TWO];
    await run(cloud, { answers: ['', '3', 'two', '2'] });
    assert.ok(cloud.ran.filter((one) => one.what !== 'whoami').every((one) => one.account === TWO.id));
    await run(cloud);
    assert.ok(cloud.ran.filter((one) => one.what !== 'whoami').every((one) => one.account === TWO.id));
  });

  test('tells which account it is while the server is not made yet, and how to take another', async () => {
    const cloud = new Cloud();
    cloud.accounts = [ONE, TWO];
    cloud.failing.add('d1 create');
    await run(cloud, { answers: ['2'] });
    cloud.failing.clear();
    assert.match((await run(cloud)).text, /into your account "Of two"\. If that is the wrong one, stop with Ctrl\+C and delete wrangler\.sync-and-party\.jsonc/);
    assert.doesNotMatch((await run(cloud)).text, /Of two/);
  });

  test('leaves what the person has under that name', async () => {
    const cloud = new Cloud();
    cloud.databases.set('blog', { id: 'id-of-blog', tables: ['_cf_KV', 'posts'] });
    cloud.workers.set('shop', { secrets: new Map(), version: 1 });
    cloud.databases.set('shop', { id: 'id-of-shop', tables: [] });
    cloud.workers.set('site', { secrets: new Map(), version: 1 });
    for (const name of ['blog', 'shop', 'site']) {
      assert.match((await run(cloud, { name })).stop, new RegExp(`something else called "${name}" already`));
      assert.deepEqual(cloud.changes, []);
      assert.equal(cloud.files.size, 0, 'nothing stays with which a removal would find it');
    }
    // Settings of the person's own stay, and a removal by them touches nothing at Cloudflare.
    cloud.files.set('wrangler.shop.jsonc', withValues(example, { name: 'shop', database_name: 'shop' }));
    assert.match((await run(cloud, { name: 'shop' })).stop, /something else/);
    assert.equal(cloud.files.size, 1);
    await run(cloud, { name: 'shop', isRemoval: true, answers: ['shop'] });
    assert.deepEqual([cloud.changes, cloud.files.size], [[], 0]);
  });

  test('finds its server from a new folder', async () => {
    const cloud = new Cloud();
    await run(cloud);
    cloud.files.clear();
    assert.equal((await run(cloud)).stop, undefined);
    assert.deepEqual(cloud.changes, ['d1 execute', 'deploy']);
  });

  test('touches nothing of another account', async () => {
    const cloud = new Cloud();
    await run(cloud);
    cloud.accounts = [TWO];
    const { stop } = await run(cloud);
    assert.match(stop, /belongs to another Cloudflare account.*Or delete wrangler\.sync-and-party\.jsonc/);
    assert.deepEqual(cloud.changes, []);
  });

  test('opens the page again until it is allowed, also for a sign-in that is over', async () => {
    for (const state of [{ isSignedIn: false }, { isRefused: true }]) {
      const cloud = Object.assign(new Cloud(), state, { allows: [false, false, true] });
      const { text, stop } = await run(cloud, { answers: ['', ''] });
      assert.equal(stop, undefined);
      assert.match(text, /Nobody is signed in yet/);
      assert.deepEqual(cloud.changes.slice(0, 4), ['login', 'login', 'login', 'd1 create']);
    }
  });

  test('opens no page for somebody who is offline', async () => {
    const cloud = Object.assign(new Cloud(), { isReached: false });
    assert.match((await run(cloud)).stop, /could not be reached/);
    assert.deepEqual([cloud.changes, cloud.files.size], [[], 0]);
  });

  test('leaves a file that somebody made by hand as it is', async () => {
    const cloud = new Cloud();
    await run(cloud);
    const own = withValues(example, { database_id: 'id-of-sync-and-party' }).replace('"OFF": ""', '"OFF": "party"');
    cloud.files.set('wrangler.sync-and-party.jsonc', own);
    assert.equal((await run(cloud)).stop, undefined);
    assert.equal(cloud.files.get('wrangler.sync-and-party.jsonc'), own);
    // One without the number of a database gets that, and nothing else.
    cloud.files.set('wrangler.sync-and-party.jsonc', own.replace('id-of-sync-and-party', ''));
    assert.equal((await run(cloud)).stop, undefined);
    assert.equal(cloud.files.get('wrangler.sync-and-party.jsonc'), own);
  });

  test('makes no second database when the first one is gone', async () => {
    const cloud = new Cloud();
    await run(cloud);
    cloud.databases.clear();
    assert.match((await run(cloud)).stop, /isn't at Cloudflare any more/);
    assert.deepEqual(cloud.changes, []);
  });

  test('makes a second server beside the first', async () => {
    const cloud = new Cloud();
    await run(cloud);
    const first = cloud.files.get('wrangler.sync-and-party.jsonc');
    const { text } = await run(cloud, { name: 'another' });
    assert.deepEqual([...cloud.databases.keys()], ['sync-and-party', 'another']);
    assert.equal(cloud.workers.get('sync-and-party').version, 1);
    assert.equal(cloud.files.get('wrangler.sync-and-party.jsonc'), first);
    assert.match(text, /https:\/\/another\./);
  });

  test('waits for a new address, and says when it takes longer', async () => {
    const soon = await run(new Cloud(), { silence: 3 });
    assert.equal(soon.asked, 4);
    assert.doesNotMatch(soon.text, /does not answer yet/);
    const never = await run(new Cloud(), { silence: Infinity });
    assert.match(never.text, /new account[^]*does not answer yet[^]*https:\/\/sync-and-party\./);
    // One that has been there for long has no new address.
    const cloud = new Cloud();
    await run(cloud);
    const { text } = await run(cloud, { silence: Infinity });
    assert.match(text, /Waiting until it answers\.\n[^]*does not answer yet/);
    assert.doesNotMatch(text, /new account|half an hour/);
  });
});

describe('npm run remove', () => {
  test('deletes the server and its database once its name is typed', async () => {
    const cloud = new Cloud();
    await run(cloud);
    await run(cloud, { name: 'another' });
    assert.match((await run(cloud, { name: 'another', isRemoval: true, answers: ['yes'] })).stop, /Nothing was deleted/);
    assert.deepEqual(cloud.ran, []);
    assert.equal((await run(cloud, { name: 'another', isRemoval: true, answers: ['another'] })).stop, undefined);
    assert.deepEqual([[...cloud.databases.keys()], [...cloud.workers.keys()]], [['sync-and-party'], ['sync-and-party']]);
    assert.deepEqual([...cloud.files.keys()], ['wrangler.sync-and-party.jsonc']);
  });

  test('goes on where it was stopped', async () => {
    const cloud = new Cloud();
    await run(cloud);
    cloud.failing.add('d1 delete');
    const removal = () => run(cloud, { isRemoval: true, answers: ['sync-and-party'] });
    assert.match((await removal()).stop, /made-up trouble/);
    cloud.failing.clear();
    assert.equal((await removal()).stop, undefined);
    assert.deepEqual([cloud.databases.size, cloud.workers.size, cloud.files.size], [0, 0, 0]);
    assert.match((await removal()).stop, /nothing is known of a server/);
  });

  test('ends when the database is gone, but not in an account that is not its own', async () => {
    const cloud = new Cloud();
    const removal = () => run(cloud, { isRemoval: true, answers: ['sync-and-party'] });
    await run(cloud);
    cloud.databases.clear();
    // Settings by hand have no number of an account.
    const file = cloud.files.get('wrangler.sync-and-party.jsonc');
    cloud.files.set('wrangler.sync-and-party.jsonc', file.replace(/ *"account_id".*\n/, ''));
    assert.match((await removal()).stop, /isn't in the account that is signed in\. Nothing was deleted/);
    assert.deepEqual([cloud.changes, cloud.files.size], [[], 1]);
    cloud.files.set('wrangler.sync-and-party.jsonc', file);
    assert.equal((await removal()).stop, undefined);
    assert.deepEqual([cloud.workers.size, cloud.files.size], [0, 0]);
  });
});

test('the example has every field that the setup fills', () => {
  const file = settingsOf(example, 'mine', ONE.id);
  assert.match(file, /^\/\/ Written by `npm run setup`\.[^\n]*\n\{\n {2}"name": "mine",\n {2}"account_id": "1{32}",\n {2}"main"/);
  assert.match(file, /"database_name": "mine", "database_id": ""/);
  assert.match(file, /"name": "ROOMS"/);
  // From Windows the example can come with its own ends of lines, which setup.js takes out.
  assert.equal(file.includes('\r'), false);
});

test('names that Cloudflare takes', () => {
  for (const name of ['a', 'sync-and-party', 'mine2', 'a'.repeat(54)]) assert.ok(isName(name), name);
  for (const name of ['', 'example', '2', 'Mine', 'a_b', '-a', 'a-', '../a', 'a b', 'a'.repeat(55)]) assert.ok(!isName(name), name);
});

test('nothing begins where nobody can answer', () => {
  const { status, stdout, stderr } = spawnSync(process.execPath, [at('../setup.js')], { encoding: 'utf8' });
  assert.deepEqual([status, stdout], [1, '']);
  assert.match(stderr, /Run this in a terminal/);
});

test('a name without the two dashes before it, which npm keeps for itself, is not taken for none', () => {
  const run = (args, env) => spawnSync(process.execPath, [at('../setup.js'), ...args], { encoding: 'utf8', env: { ...process.env, ...env } }).stderr;
  assert.match(run([], { npm_config_name: 'another' }), /npm run setup -- --name another/);
  assert.match(run(['remove', 'another'], {}), /npm run remove -- --name another/);
});
