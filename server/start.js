// The server on this machine, for tries with the app: `npm start`, then build the app with
// --dart-define=SKYSTREAM_SERVER=http://127.0.0.1:8799. What it keeps lasts as long as it runs.
import { startServer } from './test/local.js';

const port = Number(process.env.PORT ?? 8799);
const server = await startServer({ isTest: false, host: process.env.HOST ?? '127.0.0.1', port });
console.log(`http://127.0.0.1:${port}`);
process.on('SIGINT', async () => {
  await server.stop();
  process.exit(0);
});
