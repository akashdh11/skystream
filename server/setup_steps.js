// What `npm run setup` and `npm run remove` do, one step after the other. `setup.js` gives them the real tools; the tests give
// them a Cloudflare of their own. Nothing here prints a secret, an account's number or what wrangler knows of a person; while the
// terminal is wrangler's own, to sign in and to put the server online, it says what it wants.

/** What stops a run, in words for the person. */
export class Stop extends Error {}

/** Something else in the person's account has the name. */
class Taken extends Stop {}

/** A name that a Worker, its address and a database can have. */
const NAME = /^[a-z]([a-z0-9-]{0,52}[a-z0-9])?$/;

/** Whether a server can be called [name]. The settings of one called "example" would be the template's file. */
export const isName = (name) => NAME.test(name) && name !== 'example';

/** What wrangler may do for this: Workers and their databases. Without these it would ask for all that it can. */
const SCOPES = ['account:read', 'user:read', 'workers:write', 'workers_scripts:write', 'd1:write'];

/** How Cloudflare says that there is no Worker of a name, by its numbers or in wrangler's words. */
const NO_WORKER = /\b(10007|10090)\b|Worker "[^"]*" not found|does not exist/i;

const field = (name) => new RegExp(`^([^/\\n]*"${name}"\\s*:\\s*")([^"]*)(")`, 'm');

/** The value of the field [name] in the text of a `wrangler.jsonc`: the first one of that name. */
const valueOf = (text, name) => field(name).exec(text)?.[2] ?? '';

/** [text], a `wrangler.jsonc`, with [values] in its fields. All else in it stays, and so do its comments. */
export function withValues(text, values) {
  return Object.entries(values).reduce((text, [name, value]) => {
    if (!field(name).test(text)) throw new Error(`There is no "${name}" in the settings of the server`);
    return text.replace(field(name), (_, before, __, after) => before + value + after);
  }, text);
}

/** The settings of a new server called [name], from the text of the example. */
export const settingsOf = (example, name, account) =>
  withValues(
    example
      .replace(/^(\/\/.*\n)+/, '// Written by `npm run setup`. It has the number of your account, so it is not for git.\n')
      .replace(/^( *)"name":.*\n/m, (line, space) => `${line}${space}"account_id": "",\n`),
    { name, account_id: account, database_name: name },
  );

/**
 * [wrangler] runs a command: `quiet` gives what it said, `shown` leaves the terminal to it. [settings] is the file for this
 * server: `path`, `read`, `write` and `remove`. [ask] asks the person, [say] tells them, and [about] asks a server what it is.
 */
export class Steps {
  constructor({ wrangler, settings, example, schema, newSecret, ask, say, about, wait }) {
    Object.assign(this, { wrangler, settings, example, schema, newSecret, ask, say, about, wait });
  }

  /** Puts the server online, or brings a new version to the one that is. */
  async setUp(name) {
    const before = this.settings.read();
    const isNew = valueOf(before, 'database_id') === '';
    this.say(isNew ? 'Setting up your server. This takes a few minutes.' : 'Bringing the new version to your server.');

    const account = await this.signIn(valueOf(before, 'account_id'), { isNew });
    // First of all, so that no other file beside it says for which account a command is.
    if (before === '') this.settings.write(settingsOf(this.example, name, account));
    const database = await this.database(account).catch((error) => {
      if (error instanceof Taken && before === '') this.settings.remove();
      throw error;
    });
    if (isNew) this.settings.write(withValues(this.settings.read(), { database_id: database.id }));

    this.say('Making the tables …');
    await this.quiet(['d1', 'execute', database.name, '--remote', '--yes', '--command', this.schema], { account });
    this.say('Putting it online …');
    const { isDone, targets } = await this.wrangler.shown(['deploy', '--config', this.settings.path], { account });
    if (!isDone) throw new Stop('Cloudflare did not take the server. What it said stands above. Run this again once that is mended.');
    await this.secret(account);

    const address = targets.find((one) => /^https:\/\/[^\s/]+$/.test(one));
    if (address === undefined) return this.say('It is online. Its address stands above.');
    await this.untilItAnswers(address, { isNew });
    this.say(`\nYour server is online:\n\n    ${address}\n\nEnter this address in SkyStream on each of your devices: Settings › Backup & sync › Server.`);
  }

  /** Deletes the server and all that lies on it. */
  async remove() {
    const before = this.settings.read();
    if (before === '') throw new Stop(`There is no ${this.settings.path} here, so nothing is known of a server. It is in the folder from which you set it up.`);
    const name = valueOf(before, 'name');
    this.say(`This deletes the server "${name}" with everything on it. Your devices stop syncing over it and keep what they have.`);
    if ((await this.ask(`To delete it, type its name (${name}): `)) !== name) throw new Stop('Nothing was deleted.');
    const account = await this.signIn(valueOf(before, 'account_id'));
    const id = valueOf(before, 'database_id');
    // Without a database nothing of it is online yet, and what has its name there is something else.
    if (id !== '') {
      const isThere = (await this.databases(account)).some((one) => one.uuid === id);
      // Settings that somebody made by hand don't say for which account they are.
      if (!isThere && valueOf(before, 'account_id') === '') {
        throw new Stop("The database of this server isn't in the account that is signed in. Nothing was deleted.");
      }
      await this.quiet(['delete'], { account, unless: NO_WORKER });
      if (isThere) await this.quiet(['d1', 'delete', valueOf(before, 'database_name'), '-y'], { account });
    }
    this.settings.remove();
    this.say('It is deleted.');
  }

  /** Has the person sign in where nobody is, and says for which account: the one of [known], the only one, or the one they choose. */
  async signIn(known, { isNew = false } = {}) {
    let accounts = await this.accounts();
    if (accounts === null) {
      this.say("Cloudflare's page opens in your browser now. Sign in there or make a free account, and then press \"Authorize\": it lets wrangler, Cloudflare's own tool, put your server there.");
    }
    while (accounts === null) {
      await this.wrangler.shown(['login', '--scopes', ...SCOPES], {});
      accounts = await this.accounts();
      // Wrangler waits two minutes for the page, which is too short to make an account.
      if (accounts === null) await this.ask('Nobody is signed in yet. Press Enter to open the page again, and then press "Authorize" there. ');
    }
    if (known !== '') {
      const own = accounts.find((one) => one.id === known);
      const others = `delete ${this.settings.path} to set one up in ${own === undefined ? 'this' : 'another'} account`;
      if (own === undefined) {
        throw new Stop(`This server belongs to another Cloudflare account than the one that is signed in. Run \`npx wrangler logout\`, then this again. Or ${others}.`);
      }
      if (isNew && accounts.length > 1) this.say(`It goes into your account "${own.name}". If that is the wrong one, stop with Ctrl+C and ${others}.`);
      return known;
    }
    if (accounts.length === 0) throw new Stop('This sign-in has no account at Cloudflare. Look at https://dash.cloudflare.com, then run this again.');
    if (accounts.length === 1) return accounts[0].id;
    this.say('You have more than one account at Cloudflare:');
    accounts.forEach((one, i) => this.say(`  ${i + 1}  ${one.name}`));
    for (;;) {
      const chosen = accounts[Number(await this.ask(`Which one is it for? (1 to ${accounts.length}) `)) - 1];
      if (chosen !== undefined) return chosen.id;
    }
  }

  /** The accounts of who is signed in, or null for nobody. */
  async accounts() {
    const said = await this.wrangler.quiet(['whoami', '--json'], {});
    const who = jsonIn(said.out);
    // A sign-in that Cloudflare no longer takes is told only in words, and so is a Cloudflare out of reach.
    if (who === null && /not logged in/i.test(said.err) && !/could not be reached/i.test(said.err)) return null;
    if (who === null) throw failed('whoami', said);
    return who.loggedIn === true ? who.accounts ?? [] : null;
  }

  async databases(account) {
    return jsonIn(await this.quiet(['d1', 'list', '--json'], { account })) ?? [];
  }

  /** The name and the number of the server's database, which is made where there is none. */
  async database(account) {
    const settings = this.settings.read();
    const name = valueOf(settings, 'database_name');
    const known = valueOf(settings, 'database_id');
    const there = await this.databases(account);
    if (known !== '') {
      if (there.some((one) => one.uuid === known)) return { name, id: known };
      throw new Stop(`The database of this server isn't at Cloudflare any more. To begin anew, delete ${this.settings.path} and run this again.`);
    }
    let own = there.find((one) => one.name === name);
    // One that is there can be of a run that was stopped or of an older folder. Or it is something else of the person's.
    if (!(await this.isFree(own, name, account))) {
      throw new Taken(`Your account has something else called "${name}" already, which stays as it is. Take another name: npm run setup -- --name another`);
    }
    if (own === undefined) {
      this.say('Making the database …');
      await this.quiet(['d1', 'create', name], { account });
      own = (await this.databases(account)).find((one) => one.name === name);
    }
    if (own === undefined) throw new Stop('Cloudflare made no database. Run this again in some minutes.');
    return { name, id: own.uuid };
  }

  /** Whether a server can be called [name]: its [database] is there and ours, or there is nothing of that name. */
  async isFree(database, name, account) {
    if (database !== undefined) {
      const said = jsonIn(await this.quiet(['d1', 'execute', name, '--remote', '--yes', '--json', '--command', "SELECT name FROM sqlite_master WHERE type = 'table'"], { account }));
      const tables = said?.[0]?.results?.map((one) => one.name);
      if (tables === undefined) throw new Stop('Cloudflare did not say what is in the database. Run this again in some minutes.');
      if (tables.includes('spaces')) return true;
      if (tables.some((one) => !/^(sqlite_|_cf_)/.test(one))) return false;
    }
    // The Worker comes after the tables: one without them isn't of a run that was stopped.
    return (await this.quiet(['secret', 'list'], { account, unless: NO_WORKER, otherwise: null })) === null;
  }

  /** Gives the server its secret, once: with another one, nobody would come back into a party that runs. */
  async secret(account) {
    const there = jsonIn(await this.quiet(['secret', 'list'], { account })) ?? [];
    if (there.some((one) => one.name === 'SALT')) return;
    this.say('Giving it a secret of its own …');
    await this.quiet(['secret', 'put', 'SALT'], { account, input: this.newSecret() });
  }

  /** A new address is known everywhere only after some minutes. */
  async untilItAnswers(address, { isNew }) {
    for (let i = 0; i < 60; i++) {
      const answer = await this.about(address);
      if (answer?.server === 'sync-and-party') return;
      if (i === 0) this.say(`Waiting until it answers.${isNew ? ' With a new account this can take some minutes …' : ''}`);
      await this.wait(5_000);
    }
    this.say(`It does not answer yet.${isNew ? ' A new address can take up to half an hour: go on then, and check it in the app.' : ' Look at it in the app in some minutes.'}`);
  }

  /** What wrangler says to [args]. A failure stops the run, but for one that says [unless]: that gives [otherwise]. */
  async quiet(args, { account, input, unless, otherwise }) {
    const said = await this.wrangler.quiet([...args, '--config', this.settings.path], { account, input });
    if (said.isDone) return said.out;
    if (unless?.test(`${said.out}\n${said.err}`)) return otherwise;
    throw failed(args.slice(0, 2).join(' '), said);
  }
}

const failed = (what, { out, err }) => new Stop(`This did not work: wrangler ${what}\n\n${lastOf(err.trim() || out.trim())}`);

/** The JSON in [text], in which a notice can stand before it. */
function jsonIn(text) {
  for (const { index } of text.matchAll(/^[[{]/gm)) {
    try {
      return JSON.parse(text.slice(index));
    } catch {
      // The next line that begins like one.
    }
  }
  return null;
}

/** The last lines of [text], without its colours, the number of the account and an address of mail. */
const lastOf = (text) =>
  text
    .replace(/\u001b\[[0-9;]*m/g, '')
    .replace(/\b[0-9a-f]{32}\b/g, '…')
    .replace(/[^\s@"'<(]+@[^\s@"'>)]+/g, '…')
    .split('\n')
    .slice(-12)
    .join('\n');
