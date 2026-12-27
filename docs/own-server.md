# A server of your own for sync and watch parties

SkyStream has a small server that keeps your devices in sync and holds watch parties. You don't have to do anything for it. If you would rather have one that is yours alone, you can put the same server online in about fifteen minutes. It costs nothing, and you need no knowledge of servers.

It also helps everybody else: SkyStream's own server has a daily limit that all its users share, and you no longer use any of it.

- **It runs at Cloudflare**, a company that many websites use. You need a free account there, and no payment card.
- **The free plan is enough** for you, your family and your friends. It carries thousands of devices that sync every day, or about 1,800 hours a day of watch parties with four people.
- **It is there for sync and watch parties only.** Films, extensions and updates of the app never pass through it.

## What you need

- A computer with Windows, macOS or Linux. Only to set it up: afterwards you can turn it off.
- **Node.js**, version 22.19 or newer. Take the one that [nodejs.org](https://nodejs.org) offers and install it with its suggested settings.
- **An account at Cloudflare.** If you have none, [make a free one](https://dash.cloudflare.com/sign-up) and press the link in the mail that Cloudflare sends you, before you go on.

## Setting it up

1. **Get the files.** Open the [newest release of SkyStream](https://github.com/akashdh11/skystream/releases/latest), and under "Assets" download **Source code (zip)**. Unpack it. Inside is a folder named `server`.

2. **Open a terminal in that folder.**
   - Windows: open the folder `server`, click into the address bar at the top, type `cmd` and press Enter.
   - macOS: open the app **Terminal**, type `cd` and a space, drag the folder `server` into the window, and press Enter.
   - Linux: right-click in the folder, then **Open in Terminal**.

3. **Type this and press Enter:**

   ```sh
   npm run setup
   ```

   The first time it fetches Cloudflare's own tool, which is called wrangler. That takes a minute.

4. **Sign in at Cloudflare.** A page opens in your browser. Sign in if it asks you to. The page then says "Wrangler wants to access your account": press **Authorize**. From this computer, wrangler may then see which account it is, and work with its Workers and their databases, but with nothing else there. A Worker is what Cloudflare calls a small server like this one. Go back to the terminal: it goes on by itself.

   The page waits for two minutes. If that was too short, press Enter in the terminal, and it opens again. If no page opened, copy the long address from the terminal into your browser.

5. **Only with a new account:** the terminal asks whether you want to register a `workers.dev` subdomain. Press `y`, type a name, and confirm it with `y`. The name becomes a part of your server's address, so take one that says nothing about you.

6. **Wait until it shows the address.** At the end you see:

   ```
   Your server is online:

       https://sync-and-party.your-name.workers.dev
   ```

   Keep this address. If it doesn't answer at once, wait some minutes: a new address isn't known everywhere right away.

If something goes wrong on the way, the terminal says what. Type `npm run setup` again afterwards: it goes on where it stopped, and nothing is made twice.

**Keep the folder.** It has a new file, `wrangler.jsonc`, with the settings of your server. Whoever has it can't get into your account, but it has the account's number in it, so don't pass it on.

## Entering it in SkyStream

You need SkyStream 3.0 or newer.

**On your first device:** open **Settings › Backup & sync › Server**, type the address, and press **Use this server**. The app asks the server first, and tells you if something is wrong with it. Then turn on **Sync**.

**On your other devices** you have the choice:
- Choose **Add a device** on the first one, and scan the picture with the other. It takes over the address by itself, after asking you.
- Or type the address there too, as on the first device, and then the code. On a TV this is the way.

**Watch parties** go over your server from then on. Your friends don't have to change anything: send them the invitation from the party. It has the address in it, and the app asks them before it connects. A friend who joins on a TV pastes the whole invitation there with the phone as the remote; the code alone isn't enough.

**Have your devices synced over SkyStream's server until now?** Enter your address on one of them. The app asks you first: this device then leaves the others and begins a new sync over your server. Nothing on it is lost. Then bring the other devices over, one after the other: on each, turn off **Sync** and add it as above.

## What your server can see

SkyStream encrypts everything on your device before it sends it. That is the same on your server and on ours.

| It can know | It can't know |
|---|---|
| that a sync or a party exists, how big it is, and when it is used | what you watch, your history and your bookmarks |
| how many people are in a party, whether they are loading, and at which second of the film they are | titles, names and messages |
| the internet address of a device while it is connected. It keeps only a scrambled form of it, to stop misuse. | your codes, your settings, and the addresses of your repositories |

Cloudflare runs the computers, so it sees the same things, and which account the server belongs to. SkyStream's makers see nothing of your server.

Whoever has your address can use your server too, within its limits, but can't get at your data. So share it with people you know. Your own devices and guests come in with codes.

## A new version

An update of the app doesn't touch your server, and an old server goes on working. When the notes of a release say that the server has a new version:

1. Download the **Source code (zip)** of that release and unpack it.
2. Copy the file `wrangler.jsonc` from your old folder `server` into the new one.
3. Open a terminal in the new folder `server`, as above, and type `npm run setup`.

It brings the new version to your server. The address stays the same, and so does everything on it. If you no longer have the old folder, leave out step 2: it finds your server by its name.

## A second server

`npm run setup -- --name another` makes one beside the first, with an address of its own. Its settings are in a file of their own, `wrangler.another.jsonc`. Write the same ending behind each command that is for it, `npm run remove -- --name another` too.

## Going back, or deleting it all

1. On each device, open **Settings › Backup & sync › Server** and choose **Use SkyStream's server**. What is on the device stays there.
2. In the folder `server` on your computer, type:

   ```sh
   npm run remove
   ```

   It asks for the name of the server, and then deletes the server and its database at Cloudflare. If you no longer have the folder, download it again and type `npm run setup` first: it finds your server.
3. To take back the permission from step 4, type `npx wrangler logout`.

If you want to delete your Cloudflare account as well, you do that on [Cloudflare's website](https://dash.cloudflare.com).

## For those who want to know more

What is spoken between the app and the server, its limits and the way to set it up by hand are in [server/README.md](../server/README.md).
