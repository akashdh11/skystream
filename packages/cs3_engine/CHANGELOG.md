## Unreleased

- **Android 7 runs the extensions built for Android 8 and later.** It refuses their code file for its newer edition
  alone, so it gets a copy that says the older one, and the few classes of Java that it lacks (`java.util.Base64` and
  what extensions call of `java.time`) come with this package in a file of their own, `older_java.jar`, 6 KB. One
  extension in ten is such a one. From Android 8 on nothing changes.
- **An extension's page whose script never ends no longer keeps every page of the app white, on Android.** The
  app's one watch over the process that runs all pages (`Cs3Pages`) ends it: the page's window closes, and the
  next page has a new process. Never while a person is asked something by a page. From Android 8 on, but for weak
  devices up to Android 10, which have no such process.
- **A window says how often a Back took its page a step back** (`stepsBack`, on Android): such a Back is no wish
  to leave the window.
- **Android draws the settings of extensions that use Jetpack Compose.** One extension in twenty-five has such a screen,
  and until now it failed for want of the classes. The package brings Compose's material3 (1.5.0), and `ComposeScreens`
  reads what Compose tells a screen reader into the widgets the sheet knows already, a dialog over such a screen
  included. The screen itself stays hidden, as every extension's does. An extension needs `Plugin.$stable` as well,
  which the change of CloudStream's library brings.
- **An extension that fails at the app's fragments no longer closes the others' settings.** Three of 777 look for
  CloudStream's player among them, and one that failed there did so at every settings screen of any extension. The names
  of that player are there now, and a listener that fails is taken out.
- **A question that an extension asks as its window closes stays until it is answered.** Closing a single window ended
  everything 0.4 seconds later, the question with it. Closing again before the person has done anything in there ends
  all of it, as before.
- **On the desktops and iOS, a settings screen drawn with Compose shows.** Compose's own runtime and stand-ins for
  its ui, foundation and material3 turn such a screen into the views the host reads (`engine/compose-screens`,
  about 5 MB in `assets/engine/compose/`). Only an extension with such a screen has them opened.
- **On the desktops and iOS, an extension can call a static method that an interface has** (`Job.cancel()` with its
  defaults, in newer coroutines). The call failed before with an IncompatibleClassChangeError.
- **A home row goes on past its first page:** each section of `mainPage`'s answer says whether its page
  has another one after it (`hasNext`), so that the app can ask for the next `page` of that section. The
  engine sets the system property `cs3engine.homePaging=true`, by which an extension can tell.
- **Today's CloudStream extensions load.** `Plugin`, and the AniList classes that extensions read it from,
  have the field `$stable` that Compose's compiler gives CloudStream's own (its pull request 174, by
  khabib): an extension built with Compose reads it as it loads.
- **What an extension can't get, it can say, and what it names counts.** An extension's own limits
  (`loadTimeoutMs`, `searchTimeoutMs`, `getMainPageTimeoutMs`, `loadLinksTimeoutMs`) hold, from 5 to 90
  seconds. `loadLinks` that has found nothing by its `timeoutMs` goes on for up to 60 seconds, and ends 3
  seconds after its first link; one that has found some by then still ends with its `timeoutMs`. A
  `withTimeout` of the extension's own that runs out inside it is the extension's failure, and leaves the
  links it found. A provider's `sequentialMainPage` and its delays hold: its home's
  sections go one after the other, and `providers` says so (`sequentialMainPage`).
- **A hidden page's time begins once it is there.** The app says so (`webStarted{rid}`, answered with whether
  the engine still waits for it), so that a page that stood in line behind others has its whole `timeoutMs`.
- **`setKey` keeps a string as JSON,** in quotes, as CloudStream does: an extension's own `getKey` reads it
  again.
- **On the desktops and iOS, a big extension converts whole.** The steps that took the most memory are
  Streamlah's leaner ones, with the same results; a method that is too big, for the heap or for a class file,
  is stood in for by one that says so, where its whole class was missing before. Conversions that lost
  something are made again.
- **On the desktops and iOS, an extension can load code of its own** (`dalvik.system`'s class loaders),
  converted as the extension is: several files know each other's classes, and what plugins inside it
  register is the extension's, and goes with it. A cookie set with `Max-Age=0`, or an `Expires` in the past, goes.
  `WebView.getWebViewClassLoader` is there. In a settings screen, a switch the extension draws itself is a
  switch, and what a frame pins to its top or bottom comes first or last.
- **An error in an extension's window no longer jams the app, on Android.** One in a window's layout pass
  takes the passes behind it in that frame along, and the barrier that each of them had set stayed in the main
  thread's queue: the picture went on, and nothing else reached the app any more. Now the app's window asks
  for its pass before an extension's window asks for its first. Where a pass is lost all the same, the app's
  window is put up again, and an extension's is closed; where that doesn't help, the app ends with the error,
  as it did before.
- **On the desktops and iOS, an extension can read XML with Android's pull parser** (`XmlPullParserFactory`,
  `Xml.newPullParser`). It fetches no document type and no file a document names.
- **An extension's coroutine that fails on the main thread no longer ends the app, on Android:** its open
  screen closes with the error, as after any other error of its on that thread. A request that fails in a
  coroutine nobody watches ends nothing on any thread.
- **Two extensions with the same class names, a copy or a fork:** a window that the frames alone can't tell
  apart belongs to the one a person waits on, or whose screen is open, before the one loaded last.
- **An unloaded extension leaves the memory on Android (plan 3S).** Kotlin's reflection kept every class it
  had looked at, and with it the whole extension, where Java has no `ClassValue`: before Android 14, and in
  every shrunk release. Unloading one clears that table too. A device that keeps few extensions loaded grew
  by 10 MB with a second search over 60; now by 3.
- **Streams through an extension's interceptor (plan NP-05).** A link whose provider has a video
  interceptor carries a handle (`interceptor`). `video{handle, endpoint?}` says whose it is, counts
  as a use, and with `endpoint: true` starts a loopback endpoint through which any player gets the stream
  as the extension wants it asked for. Android's player takes the client itself (`Cs3Video.clientFor`).
- **A video without subtitles keeps its links (plan NP-05):** one of CloudStream's extractors read both in
  one go, and lost the links where the list of subtitles was empty. The library is built with a second
  patch for it.
- **DNS over HTTPS for extensions (plan NP-05).** `setDns{on}` makes the engine ask the app for its
  hosts' addresses (the event `dnsRequest{rid, host}`, answered by `dnsReply{rid, address?}`). What the
  app can't answer, the system's DNS does.
- **A call made ahead of time (plan NP-05).** `load` and `loadLinks` take `ahead: true`, for one that
  nobody waits on yet: a window the extension shows meanwhile opens no screen.
- **A home page's rows say when their pictures are wide (plan NP-05):** `horizontalImages` in
  `mainPage`'s answer, CloudStream's `isHorizontalImages`.
- **The log names a site, never a whole address,** which can hold a token.
- **A bot check says when it was met by no page load:** `webRequest{op: solve}` carries `isPage: false`
  for a POST, or a request that asks for JSON or says that a script asked. The app keeps a check's
  address, and such a request's can hold a person's key: only the root of its host is kept.
- **On Android, a web page an extension opens goes to the app (plan NP-05),** as on the desktops and
  iOS: the event `openUrl{url, plugin, session?}` instead of the browser, which came up by itself, over
  a film too. An intent that names an app or a film's type still goes to Android, whose toasts and
  copies stay its own.
- **The engine is 0.4.0, with what the app's scheduler needs (plan 2F):**
  - **`cancel{id}`** ends a running request the app gave up on. It still answers, with an error of
    type `Cancelled`; `cancel` answers `{cancelled}`, false for an id that isn't running, including
    one whose request hasn't begun (that request then runs to its end). `Cancelled` from
    `loadPlugin`, `reloadPlugin` or `unloadPlugin` doesn't say whether the plugin changed.
  - **A load given up on** (cancelled, or timed out) while its extension's code blocks has what it
    registered removed once it finishes, and only that: a load of the same file meanwhile keeps its
    own providers, extractors and `PluginManager` entry. A timed-out one used to keep everything. A
    first load cancelled while its code converts (desktop, iOS) answers at once; the conversion runs
    on for the next load, and a load of a file being converted waits for that conversion.
  - **Out-of-memory errors are told apart:** their error carries `outOfMemory: true` and
    `maxMemoryMb`, and links found before one carry its type (`errorType`). The app hears
    `outOfMemory` (`plugin`, `where`: `call`, `thread` or `main`, `maxMemoryMb`, `usedMemoryMb`) from
    a call (also once its code ran on after the call ended), from a thread an extension started
    (Android's crash guard reports it instead of only logging it; the desktops and iOS gain a default
    handler), and from its main-thread code.
  - **The heap's figures,** in whole megabytes: `hello` carries `maxMemoryMb` and `usedMemoryMb`,
    `memory` answers them with `totalMemoryMb`, and `gc` answers them after a full collection on the
    JVM engines (on Android, `System.gc()` is only a hint).
  - **Every request answers,** even when its error can't be written (a second out-of-memory error
    while writing the first): each host sends a preformatted error with the request's id.
  - **The test extension's search** takes `oom` (runs out of memory in the call), `oom-thread` (on a
    thread of its own) and `big` (3,000 items with 200-character names).
- **`Cs3Client`, the engine's client (plan 2F).** Each client has its own worker isolate (`cs3-engine`)
  for requests, replies, JSON decoding and result parsers (`Cs3ResultParser`).
  - **Events stay on the root isolate:** each is decoded once and every listener gets the same
    read-only map. On Android and iOS every client shares the channel's one handler.
  - **Request ids are unique in the process.**
  - **`Cs3Request.cancel()`** sends `cancel{id}`, and answers whether the engine found the request
    running.
  - **`memory()` and `gc()`** answer `Cs3Memory`.
  - **A dead engine or worker** fails pending requests with `StateError` and completes `exited`. A
    dead worker takes the desktops' `java` with it.
  - **`stopReason`** says why a stopped client stopped, as its pending requests failed: the engine's
    exit (with the desktops' exit code and last error lines), the worker's death, or the close. Null
    while it runs.
  - **`workerDied`** says whether it stopped because its worker died once started, the death
    `onWorkerError` hears: so whoever also watches `exited` reports that death once.
  - **`processWide`** says whether the engine outlives the client: Android's and iOS's, which the
    whole process shares, where `close()` ends only the worker and what the engine loaded stays.
  - **Android and iOS answer each call from the engine's thread,** not the main one, which Flutter
    3.50 shares with the UI.
  - **The desktops' `java` starts with `kCs3DesktopJvmFlags`** (`-XX:+UseSerialGC
    -XX:-ShrinkHeapInSteps -Xms64m`), and iOS's VM gains `-XX:-ShrinkHeapInSteps`. So one `gc` shrinks the
    heap all the way.
    - `-Xms64m` gives the desktops' heap iOS's floor: a heap never shrinks below its initial size, which
      without it was a sixty-fourth of the machine's memory (256 MB on 16 GB). Still no `-Xmx`.
  - **On macOS and Windows the engine's last lines,** a final event say, are read for up to 2 s after
    it exits.
  - **`Cs3EngineException.named(type, message, {trace, outOfMemory, maxMemoryMb})`** reads the
    out-of-memory mark. The positional constructor is unchanged.
  - **`Cs3Engine` is gone (plan 2I).** Plan 2F kept it as a facade over `Cs3Client`, with the same
    API, while the app's v2 code called it, and it went with that code. `Cs3Client` is the API:
    `Cs3Engine.start` is `Cs3Client.start`, a method is `request(method, params).result`, and
    `dispose` is `close`.
- **`Cs3Memory.totalMb`:** the engine's committed heap (`totalMemoryMb`), null when an answer lacks
  it; compared by `==` and `hashCode` (plan 2K).
- **A site counts as letting only the browser through on proof only:** a clearance the browser
  earned in that solve (or moments before) meeting the check again. Behind `CloudflareKiller`, a 403
  with none of a check's marks counts only when one of the site's pages gets past it. A 503 with
  none is the origin's own answer, no longer a refusal: it costs no solve. Each mark is reported
  (`siteBrowserOnly {url}`), so the app keeps it.
- **A clearance a check refused isn't handed back.** The `solve` op names it (`failed`: its
  cookies); the app solves again when that's the one it holds, however fresh it looked, unless it
  was solved moments ago. `webReply` says whether the browser earned the clearance (`earned`). One
  the app held that meets the check again (or, behind `CloudflareKiller`, a 403 its page gets past)
  is named in a second solve. On a host already marked, a check names nothing: it says nothing of
  the clearance's age.
- **Android:** a resolve sets CloudStream's `WebViewResolver.webViewUserAgent` from the device's
  WebView again, as CloudStream's own resolver did.
- **`load` answers with everything CloudStream's details page shows:** `score` (out of 10, none
  under 0.1), `contentRating`, `logoUrl`, `posterHeaders`, `comingSoon`, `actors` (with voice
  actors), `trailers`, `recommendations` (search items) and `syncIds` (`mal`, `anilist`, `kitsu`,
  `simkl`, `imdb`, `tmdb`); for shows, `showStatus`, `nextAiring` (`unixTime` in seconds) and
  `seasonNames`; per episode, `score`, `date` (epoch ms) and `runTime` (minutes). Search items
  carry `apiName`, `score` and `quality`.
- **CloudStream's id keys are named at start-up** (`mal`, `kitsu`, `anilist`, `simkl`), as its app
  does. Every `addMalId`, `addAniListId`, `addImdbId` and `addTMDbId` used to write the one key
  `""`, each overwriting the last.

## 0.5.0

- **More of the CloudStream app for extensions** (`app-shims`, Android and the JVM alike). Eight of
  the 485 surveyed extensions didn't load on any platform because they reach into the app itself:
  - Accounts and sync (`AccountManager`, `SyncRepo`, `SyncAPI`, AniList and Simkl): nobody is signed
    in, so lists come back empty. AniList's data classes are there for extensions that parse
    AniList's answers into them.
  - The app's watch history (`DataStoreHelper`, `WatchType`, `SyncWatchType`, `VideoWatchState`):
    nothing is bookmarked or resumed. A `when` over a watch state reads every constant the first
    time it runs, so they're needed even without sync.
  - Older plugins' account settings (`InAppAuthAPIManager`, from before the app's 2025 account
    rework), source priorities (`QualityDataHelper`), `UiText`, `VideoClickAction`s (accepted, not
    shown) and the `Chillx` extractor the library dropped (registers, finds no links).
- **`loadPlugin` takes `url`,** where the plugin was downloaded from: extensions read it back from
  `PluginManager` (ViBrook registers nothing unless it came from its own repository). Without
  one, a plugin is a local file, as upstream.
- **The JVM's placeholders for missing Android exceptions are throwables.** DEX 035 plugins
  convert to Java 6 classes, and the JVM's older verifier rejected a `catch` of a placeholder
  (StreamOrchard catches `ActivityNotFoundException`).
- **On Linux the `java` sidecar starts detached,** not as the app's child. Dart collected libVLC's
  `proxy` helper while it waited on the engine, and VLC then waited for it forever: the player
  froze opening a stream. Its end is now told by its output closing, and `dispose` still ends it.
- **Sites that move.** `setClearances` takes the app's moves (`{host: origin}`), and extensions'
  requests to a moved host go straight to its new domain. A request that reaches another host
  through permanent redirects (301, 308) keeping its path and query, and meets a bot check there, is
  reported as `siteMoved`, from the address the extension asked for. Without a check it's no move:
  hosts redirect for good for their own reasons (GitHub's raw host to github.com). A move whose new domain doesn't answer is dropped and
  reported as `siteMoveDropped`, and the request goes to its own address.
- **A bot check is solved where the request ended,** after any redirect, and the request the site
  answered is sent again, as the redirect made it (a POST a redirect turned into a GET stays a
  GET): a moved site's check and clearance are on its new domain.

## 0.4.0

- **The app's browser, for extensions.** Besides solving bot checks, the engine asks the app for
  two more things:
  - A request sent from inside one of a site's pages (`webRequest` op `fetch`), when the site
    refuses a fresh clearance from the engine.
  - A page loaded hidden for CloudStream's `WebViewResolver` (op `resolve`), on every platform.
    Its requests come back one at a time (`webCaptured`, `webScript`) to be matched with the
    extension's own patterns.
- CloudStream's library is built with a patch (`tool/patches/`): its `WebViewResolver` asks the
  engine's resolver first. On the JVM that replaces a `TODO()`. On Android it replaces CloudStream's
  own WebView, which took the app down when its renderer ended (low memory, a WebView update), and
  kept its pages out of the app's page budget.
- `CloudflareKiller` does what the shared clients' interceptor does, triaging as the app does:
  - block pages never ask for a solve;
  - DDoS-Guard's check is solved too;
  - a request both handle makes one solve.

## 0.3.0

- Part of SkyStream's repository (`packages/cs3_engine`): the engine's sources (`engine/`),
  CloudStream's library (`m2/`) and the build tools (`tool/`) came along, so the app builds on its
  own. The Android plugin adds its repositories to the build itself.
- Desktop builds carry a trimmed Java runtime (`tool/build_runtime.dart`), unpacked on first use;
  without one the engine uses the machine's Java 17+, Android Studio's included.

## 0.2.0

- Events from the engine (`Cs3Engine.events`), such as `repositoryAdded` when a plugin like
  TerraRepo's adds repositories; `setRepositories` hands the engine the app's list.
- `isRunning`, and a `dispose` that waits for the desktop engine to exit.
- An optional `java` executable for the desktop engine; a clear error when there is none.
- Faster conversion on desktop and iOS: several threads, and plugins convert side by side.
- iOS: requests no longer hold a thread while they run; an arm64 device slice for the runtime.
- Calls give up on plugins that block their thread; partial links survive a failing plugin;
  a plugin that fails to load leaves nothing behind.
- Android builds leave out the engine jars, and carry the R8 rules extensions need.

## 0.1.0

- First version: load, search, details and links for CloudStream extensions on Android, iOS,
  macOS, Windows and Linux.
