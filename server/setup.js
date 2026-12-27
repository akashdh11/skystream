// `npm run setup` puts this server online at Cloudflare, or brings a new version to the one that is there; `npm run remove`
// deletes it. docs/own-server.md is the guide. `npm run setup -- --name another` is for a second one beside the first.
import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline/promises';
import { setTimeout as wait } from 'node:timers/promises';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { isName, Steps, Stop } from './setup_steps.js';

const HERE = fileURLToPath(new URL('.', import.meta.url));
const DEFAULT = 'sync-and-party';
const NODE = [22, 19];

const at = (path) => join(HERE, path);
const read = (path) => (existsSync(at(path)) ? readFileSync(at(path), 'utf8') : '');

/** Runs a script of Node's without a shell, which is what makes it the same on Windows. */
function run(script, args, { isShown, input = '', env = {} }) {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, [script, ...args], {
      cwd: HERE,
      env: { ...process.env, ...env },
      stdio: isShown ? 'inherit' : 'pipe',
    });
    let out = '';
    let err = '';
    child.stdout?.setEncoding('utf8').on('data', (text) => (out += text));
    child.stderr?.setEncoding('utf8').on('data', (text) => (err += text));
    child.stdin?.on('error', () => {}).end(input);
    child.on('error', reject).on('close', (code) => resolve({ isDone: code === 0, out, err }));
  });
}

/** Cloudflare's tool, in the version that package-lock.json names. It is told to report nothing about the person. */
const wrangler = {
  env: (account, more) => ({
    WRANGLER_SEND_METRICS: 'false',
    WRANGLER_SEND_ERROR_REPORTS: 'false',
    // It would keep the account's number in a log that others on this computer can read.
    WRANGLER_WRITE_LOGS: 'false',
    WRANGLER_HIDE_BANNER: 'true',
    WRANGLER_NO_SKILLS_UPDATE_PROMPTS: 'true',
    ...(account && { CLOUDFLARE_ACCOUNT_ID: account }),
    ...more,
  }),
  quiet(args, { account, input }) {
    return run(at('node_modules/wrangler/bin/wrangler.js'), args, { input, env: this.env(account, { NO_COLOR: '1' }) });
  },
  async shown(args, { account }) {
    const folder = mkdtempSync(join(tmpdir(), 'setup-'));
    const file = join(folder, 'said.ndjson');
    try {
      const { isDone } = await run(at('node_modules/wrangler/bin/wrangler.js'), args, {
        isShown: true,
        env: this.env(account, { WRANGLER_OUTPUT_FILE_PATH: file }),
      });
      const said = existsSync(file) ? readFileSync(file, 'utf8').split('\n').filter(Boolean).map((line) => JSON.parse(line)) : [];
      if (args[0] !== 'deploy') return { isDone };
      // Without a version it asked whether to go on, and the person said no.
      const made = said.find((one) => one.type === 'deploy' && one.version_id);
      return { isDone: isDone && made !== undefined, targets: made?.targets ?? [] };
    } finally {
      rmSync(folder, { recursive: true, force: true });
    }
  },
};

/** Fetches the tools the first time, and again when this version of the server has others. */
async function fetchTools() {
  const wanted = JSON.parse(read('package.json')).devDependencies.wrangler;
  const there = read('node_modules/wrangler/package.json');
  // npm writes the second one last: without it a fetch was cut off.
  if (there !== '' && JSON.parse(there).version === wanted && existsSync(at('node_modules/.package-lock.json'))) return;
  const npm = process.env.npm_execpath;
  if (!/npm-cli\.[cm]?js$/.test(npm ?? '')) throw new Stop('Run this with npm: npm run setup');
  console.log("Fetching Cloudflare's tool. This takes a minute …");
  const { isDone } = await run(npm, ['ci', '--ignore-scripts', '--no-audit', '--no-fund'], { isShown: true });
  if (!isDone) throw new Stop('The tool could not be fetched. Is this device online? Run this again then.');
}

/** What the server at [address] says it is, or null while nothing of ours answers. */
async function about(address) {
  try {
    const response = await fetch(`${address}/v1/server`, { signal: AbortSignal.timeout(10_000), redirect: 'error' });
    return await response.json();
  } catch {
    return null;
  }
}

/** The name of the server, and whether it is to go. */
function wish() {
  const isRemoval = process.argv[2] === 'remove';
  const twoDashes = `For another server write it like this: npm run ${isRemoval ? 'remove' : 'setup'} -- --name another`;
  // `npm run setup --name another`: npm keeps that for itself, and the first server would be the one it works on.
  if (process.env.npm_config_name !== undefined) throw new Stop(twoDashes);
  try {
    const { values } = parseArgs({ args: process.argv.slice(isRemoval ? 3 : 2), options: { name: { type: 'string', default: DEFAULT } } });
    return { name: values.name, isRemoval };
  } catch {
    throw new Stop(twoDashes);
  }
}

async function main() {
  const { name, isRemoval } = wish();
  const [major, minor] = process.versions.node.split('.').map(Number);
  if (major < NODE[0] || (major === NODE[0] && minor < NODE[1])) {
    throw new Stop(`This needs Node.js ${NODE.join('.')} or newer, and here is ${process.versions.node}. Take the one that https://nodejs.org offers.`);
  }
  if (!process.stdin.isTTY || !process.stdout.isTTY) throw new Stop('Run this in a terminal of your own: it has to ask you something.');
  if (!isName(name)) throw new Stop(`A server can't be called "${name}". Take another name: small letters, digits and dashes, a letter first, 54 at most.`);
  await fetchTools();

  // A second server has a file of its own, so that the first one's is never touched for it.
  const path = name === DEFAULT ? 'wrangler.jsonc' : `wrangler.${name}.jsonc`;
  const steps = new Steps({
    wrangler,
    settings: { path, read: () => read(path), write: (text) => writeFileSync(at(path), text, { mode: 0o600 }), remove: () => rmSync(at(path)) },
    example: read('wrangler.example.jsonc').replaceAll('\r\n', '\n'),
    schema: read('schema.sql').replace(/--.*$/gm, '').replace(/\s+/g, ' ').trim(),
    newSecret: () => randomBytes(32).toString('hex'),
    ask: async (question) => {
      // Only while it asks: else it would take the keys that wrangler waits for.
      const line = createInterface({ input: process.stdin, output: process.stdout });
      try {
        return (await line.question(question)).trim();
      } catch (error) {
        throw error.code === 'ABORT_ERR' ? new Stop('Stopped.') : error;
      } finally {
        line.close();
      }
    },
    say: (text) => console.log(text),
    about,
    wait,
  });
  await (isRemoval ? steps.remove() : steps.setUp(name));
}

try {
  await main();
} catch (error) {
  if (!(error instanceof Stop)) throw error;
  console.error(`\n${error.message}`);
  process.exitCode = 1;
}
