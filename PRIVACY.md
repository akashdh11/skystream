# Privacy

SkyStream has no account, no advertisements and no telemetry. What you watch, mark and set is kept on your device. The history also keeps the languages of the sound and the subtitle that you chose in a title.

## SkyStream's server
It does two things: **sync** between your devices and **watch parties**. If you use neither, the app never speaks to it. It runs at Cloudflare, and its code is in the folder `server` of this project. You can also put the same server online for yourself ([docs/own-server.md](docs/own-server.md)); then all of this goes to yours, and nothing to ours.

If somebody invites you to a watch party on a server of their own, or lets your device into a sync there, the app names that server and asks you before it connects. Whoever runs it can then see the same as we do on ours, your internet address among it, and no titles, names or messages.

**Your device encrypts everything first.** The app makes the codes and keys itself. The server gets only an identifier that is computed from them. Your device keeps the key of the sync in the system's protected store. A Mac's store takes nothing from an app without Apple's paid signature, and an iPhone's may refuse an app that was sideloaded. There the key lies in SkyStream's own settings file. On a Mac other programs can read it there; on an iPhone no other app can. That file, with your sign-ins and the sync's key, is then also part of the system's own backups: Time Machine on a Mac, and the backup of an iPhone or iPad on a computer or in iCloud.

**What the server can't read:** titles, names, messages, your history and bookmarks, your settings, and the addresses of your repositories.

**What it can see:**
- that a group of synced devices or a party exists, when it is used and how much data it has;
- of a party: how many people are in it, whether each of them is loading, has found a source, can't keep up or is away, whether the film plays and at which second it is;
- your internet address, while your device is connected, as with every server. To stop misuse, the server counts requests by address. It writes down a keyed hash and not the address. The hash is a new one each day and is deleted after that day; the one that counts new sync groups is kept for up to a month.

**How long it is kept:**
- A party is deleted ten minutes after the last person has left, and after twelve hours at the latest.
- A sync code works once, for ten minutes.
- Synced data stays until you choose "On all devices" when you turn sync off, or until no device has used it for 180 days (30 days if it was in use for less than two weeks).

**What never goes there:** the film itself, your sign-ins, API keys, passwords and downloads.

**How safe a party's code is:** it has eight letters, so that it can be typed on a TV. Nobody can find a running party by trying codes. Somebody who ran the server, recorded a party and spent a very large amount of computing on it could read that party's names, titles and chat. Sync doesn't have this limit: its keys are longer. So don't write anything into a party's chat that has to stay secret.

## Other services the app speaks to
- **GitHub,** for updates of the app, their download, and the picture under Settings › About.
- **TMDB and AniList,** for Explore, and TMDB for pages of films and series that an extension fills only in part, and for the scores of the season that you open. TMDB is asked by the title's id, or by its name and year.
- **TMDB, for the row "For you" on Home:** the app asks for titles like up to twenty of those that you finished, bookmarked or watched past the middle. So TMDB can see these titles together with your internet address, but not who you are. What suits you is worked out on your device. If you switch the row off in Settings, nothing of it is asked.
- **For an anime that you open:** ani.zip for its numbers at the other services, and for its filler episodes Jikan, which reads MyAnimeList, and animefillerlist.com.
- **YouTube,** for the pictures of the trailers on a film's page, and for a trailer that you open.
- **Whether the network works:** if a film doesn't start on an iPhone, iPad or Mac, the app asks Apple's address for this, `captive.apple.com`, whether the Wi-Fi first wants a sign-in, as the system does itself. If a site can't be reached for a download, it asks TMDB and GitHub whether anything answers. Neither question names a title.
- TMDB, AniList, ani.zip, Jikan, animefillerlist.com and IntroDB aren't asked for titles that are marked as being for adults, nor for those of an extension that says it brings such titles or that isn't installed any more. An extension that says nothing about it counts as one for everybody.
- **Your extensions, repositories and add-ons** connect to the sites that they were made for. We don't control those. The short code of a repository is looked up at cutt.ly or py.md. With Stremio add-ons, Stremio's own Cinemeta fills in the details of films and series; a switch on its page turns that off. Stremio is also asked for its list of community add-ons when you open that list.
- **A site that wants to know that you are a person:** its check then opens in the app, as it would in a browser. Such checks come from Cloudflare, hCaptcha or Google.
- **Only if you use them:** trackers, subtitle services (when you search for subtitles; one of them is Stremio's, which needs no account), debrid services, the DNS service that you chose (names in your home network are never sent to it), jsDelivr (with the switch "GitHub proxy", for the files of extensions), and IntroDB and AnimeSkip (the buttons that skip intros, recaps and credits; both are off until you switch them on in Settings › Integrations & metadata). **IntroDB** is asked as an episode starts and gets the series' IMDb number, the season and the episode, without an account and with nothing about you. As with every server, it sees your internet address. A **TMDB account** gets the titles that you put on its watchlist and your ratings. With **Discord status** on, Discord shows your friends the title, the season and episode and the time left, never an extension, a source or a watch party.
- Your **phone as the remote** speaks to the TV or computer directly in your home network, not through a server.

## Taking it back
Settings › Backup & sync › Sync turns sync off, on this device or on all of them. The second one deletes what the server keeps at once.
