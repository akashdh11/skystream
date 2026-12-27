# cs3_engine

Runs CloudStream extensions (`.cs3` files) in SkyStream on Android, iOS, macOS, Windows and Linux.
The app side (repositories, providers on Home and in search) lives in the app's extension runtime,
`packages/sky_extensions` (`lib/src/cloudstream/`, and `lib/src/catalog/` for the repositories),
which the app's `lib/common/extensions/cloudstream_providers.dart` wires in.

| Platform | How the engine runs | Extensions run as |
|---|---|---|
| Android | In the app process | DEX, loaded as CloudStream loads it |
| iOS | An embedded OpenJDK Zero VM (no JIT): `ios/Frameworks/OpenJDKRuntime.xcframework` | JVM classes, converted from DEX |
| macOS, Windows, Linux | A `java` process, on the Java runtime the build bundles: the app's child on macOS and Windows, detached on Linux (below) | JVM classes, converted from DEX |

```dart
final client = await Cs3Client.start(dataDir: dir.path);
final loaded = await client.request('loadPlugin', {'path': cs3File.path, 'url': downloadUrl})
    .result;                                // {providers: [...], extractors: n, notes: {...}}
final search = client.request('search', {'provider': 'Internet Archive', 'query': 'His Girl Friday'},
    parse: parseSearch);                    // a top-level function: it runs in the client's worker
final items = await search.result;          // what parseSearch returned
final details = client.request('load', {'provider': 'Internet Archive', 'url': url});
if (await details.cancel()) { /* the engine ended it: details.result fails with Cancelled */ }
client.events.listen((event) { /* {"event": "repositoryAdded", ...}: read-only, decoded once */ });
```

## Layout

| Path | What | Made by |
|---|---|---|
| `lib/` | The Dart API, the client's worker and its transports (the method channel on Android and iOS, the desktop `java` process) | - |
| `android/` | The Android plugin; compiles `engine/engine-core`, `engine/ui-core` and `engine/app-shims` in | - |
| `ios/` | The iOS plugin and the embedded VM | `tool/ios/` (the xcframework) |
| `engine/` | The engine (Kotlin, Gradle): `engine-core` (the protocol), `app-shims` (stand-ins for the CloudStream app classes extensions call), `ui-core` (extension screens read as trees, and the person's actions applied to them; Android compiles it in too), `android-stubs` (Android's classes on the JVM: hand-written stand-ins that hold state and call listeners, and the readers for an extension's resources), `framework-gen` (the build step that completes the stand-ins and indexes every other framework class), `engine-jvm` (desktop and iOS: DEX conversion, the stdio server, the JNI entry, the screens' host), `compose-screens` (desktop and iOS: Compose for the extensions that draw their settings screen with it) | - |
| `engine/test-fixtures/` | SkyStream's test extensions, built, and a compact `resources.arsc`, for the engine's own tests; committed | `tool/build_test_extension.sh` |
| `test_extension/` | SkyStream's own test extensions, for device tests: one whose settings screen has every kind of control, and a small one whose screen is drawn with Compose | `tool/build_test_extension.sh` (into `test_extension/build/`, not committed) |
| `assets/engine/` | The engine's jars for desktop and iOS, committed; Compose's in a folder of their own | `tool/build_engine.sh` |
| `assets/runtime/` | The desktop Java runtime, not committed | `tool/build_runtime.dart` |
| `m2/` | CloudStream's library (Android and JVM variants), committed | `tool/build_cloudstream_library.sh` |

See [BUILD_INSTRUCTIONS.md](BUILD_INSTRUCTIONS.md) for when and how to rebuild each.

## How it works

- **One protocol everywhere:** a JSON request in, a JSON response out (`hello`, `loadPlugin`,
  `unloadPlugin`, `providers`, `mainPage`, `search`, `load`, `loadLinks`, `video`, `setRepositories`,
  `setClearances`, `setDns`, `cancel`, `memory` and `gc`, the browser's answers `webReply`,
  `webCaptured`, `webScript` and `webPage`, and the resolver's, `dnsReply`; see
  `engine/engine-core/.../Engine.kt`). Events go the other way,
  unprompted: desktop writes them to stdout as lines without a request id, Android sends them over
  the method channel, and on iOS the VM calls a native `EmbeddedEntry.emit`.
- **What the app's scheduler needs** (plan 2F):
  - **`cancel{id}`** ends a request the app gave up on. It still answers, with an error of type
    `Cancelled`, and `cancel` says whether it found it running (`{cancelled}`). Two answers leave the
    app to find out for itself:
    - a cancel can overtake its request, as the hosts run requests side by side: it answers
      `{cancelled: false}`, and the request runs to its end;
    - `Cancelled` from `loadPlugin`, `reloadPlugin` or `unloadPlugin` doesn't say whether the plugin
      changed: `providers` says, or a `loadPlugin`, which is cheap once it's loaded.

    A load given up on (cancelled, or timed out) while the extension's code blocks has what it
    registered removed once it finishes, and only that: a load of the same file meanwhile, which
    doesn't wait for it, keeps its own. A first load cancelled while its code converts (desktop,
    iOS) answers at once, and the conversion runs on for the next load.
  - **Out of memory, told apart.** Such an error carries `outOfMemory: true` and the heap's limit
    (`maxMemoryMb`); links found before one carry its type (`errorType`). The app also hears
    `outOfMemory` (`plugin`, `where`, `maxMemoryMb`, `usedMemoryMb`): from a call (`where: call`,
    also once its code ran on after the call timed out or was cancelled), from a thread an extension
    started (`thread`: Android's crash guard, and a default handler on the desktops and iOS), or from
    its main-thread code (`main`).
  - **The heap's figures,** in whole megabytes: `hello` carries `maxMemoryMb` and `usedMemoryMb`,
    `memory` answers them with `totalMemoryMb`, and `gc` answers them after a full collection on the
    desktops and iOS. On Android, `System.gc()` is only a hint.
  - **Every request answers,** even when its error can't be written (a second out-of-memory error
    while writing the first): the host sends a preformatted error with the request's id.
- **The Dart client, `Cs3Client`** (plan 2F):
  - **A worker isolate per client** (`cs3-engine`) runs its requests, replies, JSON decoding and
    result parsers (`Cs3ResultParser`: a top-level function, run on the decoded `result`), so a large
    answer is decoded and mapped off the UI isolate.
    - On Android and iOS the worker calls the plugin through `BackgroundIsolateBinaryMessenger`, and
      the plugin answers from the engine's thread, not the main one, which is also the UI's.
    - On the desktops the worker owns the `java` process for its whole life. It starts with
      `kCs3DesktopJvmFlags` (`-XX:+UseSerialGC -XX:-ShrinkHeapInSteps -Xms64m`) before `-cp`.
  - **Events stay on the root isolate,** as a worker can't receive platform messages. Each is decoded
    once, whatever the number of listeners, and every listener gets the same read-only map: changing
    any of it, nested maps and lists too, throws.
    - On Android and iOS every client shares the channel's one handler, and hears every event of the
      process's one engine.
    - On the desktops the worker sends each event line to the root isolate as it is.
  - **Request ids are unique in the process:** the client's number times 2^32, plus its own count.
    Android's and iOS's one engine serves every client.
  - **`Cs3Request.cancel()`** sends `cancel{id}` and answers the engine's `cancelled`. Two outcomes
    leave the app to find out for itself:
    - false when the cancel overtook its request, which then runs to its end; its result still comes;
    - `Cancelled` from `loadPlugin`, `reloadPlugin` or `unloadPlugin` doesn't say whether the plugin
      changed.
  - **When the engine or the worker dies,** every pending request fails with a `StateError` and
    `exited` completes. The client doesn't restart itself; the app starts another.
    - A worker that dies takes the desktops' `java` with it. Its pipes would close only once the dead
      worker's objects were collected.
    - On macOS and Windows the engine's last lines, a final event say, are still read for up to 2 s
      after it exits.
  - **Out of memory:** `Cs3EngineException` carries `outOfMemory` and `maxMemoryMb`, read from the
    error object. `memory()` and `gc()` answer `Cs3Memory`. Its `totalMb` is the engine's committed
    heap (`totalMemoryMb`), null when an answer lacks it; compared by `==` and `hashCode`.
- **On Linux the engine runs detached,** not as the app's child. While Dart waits on a child it
  started, it collects any child of the app that ends, and a native library that runs a helper of
  its own then waits for it forever, which once froze the player. A detached engine has no exit
  code, so its output closing is its end.
- **Sites that move.** `setClearances` also carries the app's moves (`{host: origin}`): requests to
  a moved host go straight to where it went, and other hosts of its site stay where they are. When
  a request reaches another host through permanent redirects that keep its path and query, and
  meets a bot check there, the engine reports `siteMoved`, from the address the extension asked for, and the app decides with
  its site list whether that is a move. A moved host whose new domain doesn't answer is dropped
  (`siteMoveDropped`), and the request goes to the extension's address. A check is solved where
  the request ended, not where it started. The engine says of a request that is no page load
  (a POST, or one that asks for JSON or says that a script asked) that it is none (`isPage: false`):
  its address can hold a person's key, so the app keeps only the root of its host for Verify.
- **Streams through an extension's interceptor** (plan NP-05). CloudStream's player hands an extension's
  own OkHttp interceptor (`getVideoInterceptor`) to its HTTP client, for a stream whose every request has
  to be signed or changed. Here such a link carries a handle (`interceptor`), and a player that can't
  take the interceptor itself gets the stream from the engine's endpoint:
  - **`video{handle, endpoint: true}`** answers with a port and a token, and starts it when it doesn't
    run. `GET` or `HEAD /v1/fetch` with the handle, an address and its headers brings what the
    interceptor brings. Android's player takes the client for it from `Cs3Video.clientFor` instead.
  - **What it may do.** It listens on loopback alone, and looks at the token (`X-Sky-Token`) before
    anything else. It fetches only with a handle the engine gave out, and logs no address. The requests
    leave through the app's own proxy when the reader names its outlet (`X-Sky-Outlet`), so they have the
    app's TLS and DNS. It serves 32 requests at a time; an answer that is cut never looks whole, and
    whoever leaves ends the site's request.
  - **A handle lasts** as long as its extension is loaded and the engine runs; after that it is a 410.
- **DNS over HTTPS is the app's.** With it on (`setDns`), CloudStream's shared clients ask the app where a
  host is (`dnsRequest`), and its resolver says (`dnsReply`, an IPv4 address; `0.0.0.0`: blocked), so
  extensions reach the sites that the app reaches. Off, no lookup leaves the engine. The system's DNS
  finds the names only a home network knows, whatever the app has no answer for within 5 s, and for ten
  minutes a host whose address took no connection. A client an extension makes from scratch keeps the
  system's DNS, as in CloudStream.
- **Repositories belong to the app.** It hands the engine its list (`setRepositories`), which
  extensions read through CloudStream's `RepositoryManager`, and hears of each one an extension adds
  (`repositoryAdded`). That is how TerraRepo works: its plugin has no provider and adds every
  repository in CloudStream's community list when it loads.
- **The app's browser, for extensions.** Extensions reach it through the engine for three things:
  - a bot check to clear (`solve`), naming the clearance the request met it with (`failed`), which
    the app doesn't hand back; the answer says whether the browser earned its clearance in that
    solve (`earned`), and a held one that meets the check again is named in a second solve. A
    clearance names its cookies for https alone (`secure`, in `setClearances` too): the engine keeps
    those off plain http, whichever way a redirect sends a request;
  - a request a site takes only from inside one of its pages (`fetch`). A site that refuses a
    clearance the browser just earned lets only the browser through (behind `CloudflareKiller`, a
    403 with none of a check's marks counts only when the site's page gets past it): its later
    requests go to its pages first, and the engine reports `siteBrowserOnly`, which the app keeps;
  - a page for CloudStream's `WebViewResolver` to load hidden (`resolve`). Each request the page
    makes comes back to the engine, which matches it with the extension's own patterns.

  CloudStream's library is built with one patch for that (`tool/patches/`), on every platform:
  Android's pages go through the app's browser too, its page budget and its handling of a
  renderer that ends.
- **Extensions' own screens** (settings, and the dialogs they open) are drawn by the app, in its
  sheet. The sheet and the app's other screens for them left with v2 (plan 1K), and Phase 2
  rebuilds them; until then the engine still sends them, and nothing shows them:
  - **The protocol:**
    - requests: `openSettings`, `uiAction`, `closeUi`, `reloadPlugin` and `setLanguage`;
    - events: `ui` (a screen's windows, as trees), `uiClosed`, `restartRequested` and `openUrl` (a web
      page the extension opened, which the app opens or offers), and on the desktops and iOS also
      `toast` and `copy`: Android shows those itself.

    `engine/ui-core` reads a window's views into a tree, and applies the person's taps, ticks,
    typing, choices and slides to them.
  - **Android** shows the extension's real views, invisible and untouchable: a window hook hides each
    window an open screen's extension adds, before it exists. Android resolves an extension layout's
    references through the app's resources, as CloudStream does, so two things are put right: words left
    as raw references ("@2130968613") are read from the extension's own resources, and its views keep the
    ids its layouts give them, through a factory the host activity installs on its inflater
    (`ExtensionLayoutIds`). Without it, an id that lands on an app resource pointing elsewhere takes that
    resource's id, and the extension's `findViewById` misses the view.
  - **The desktops and iOS** run the same extension code against the stand-ins in
    `engine/android-stubs`, which hold state and call listeners; nothing is measured or drawn.
    - At build time, `framework-gen` gives them every public and protected method of the real classes
      (android.jar API 36, and the AndroidX and Material versions the Android app uses) as no-ops that
      never cover a hand-written one, nor one the JDK class under a stand-in has, and checks them against
      Android.
    - An extension's strings and layouts come from its `resources.arsc` and compiled XML: night
      values first, and the app's language where the extension ships it. A layout's attributes are
      set in the stand-ins' constructors, each class its own, as Android's are, so an extension's own
      view sees them in its init.
    - The host reads a changed screen after each task on the engine's main thread, at most every
      50 ms.
  - **Screens drawn with Compose** (desktop and iOS). Some extensions fill a `ComposeView` in place of views.
    `engine/compose-screens` has Compose's own runtime and value classes, unchanged, and stand-ins of ours
    for what such screens name of its ui, foundation and material3, with Android's signatures. They keep a
    tree of what a page says, and after each change that becomes stand-in views, which the host reads as
    any screen's: words, controls and groups, without looks. What a page paints itself, or says by a colour
    alone, isn't seen.
    - A page lives while its window shows, draws at most thirty times a second, and only while something
      changes. One that fails ends alone.
    - The jars are in `assets/engine/compose/`, which isn't on the engine's class path. The first extension
      that names `ComposeView`, and then something of Compose's, has them opened (`ComposeLoader`, one for
      all of them). The many that name only a mark of Compose's compiler get a placeholder.
    - Which calls there are comes from a survey of real extensions. One that a screen names beyond them
      fails with an error, as anything does that the engine lacks.
  - **Restarts become reloads.** An extension's restart throws before it happens, and the app reloads
    the extension instead. That covers a restart through the activity or the application context,
    and an exit: on the desktops and iOS the converter rewrites `System.exit`, `Runtime.exit`/`halt`,
    `Process.killProcess` and `exitProcess`.
  - **Unloads end screens.** An extension unloaded with its screen open (an update installed, a utility
    plugin run again at launch) has the screen ended first, with `uiClosed` reason `unloaded`, and its
    windows closed before its code goes.
  - **Pop-ups never show over the app.** A window an extension shows with no screen of its open is sorted
    by the spec's rules (engine-core's `ExtensionUi`; the hosts apply them):
    - while the person waits on the extension (its `load` or `loadLinks`, and 5 s after; not one the app
      makes ahead of time, with `ahead: true`), it opens in
      SkyStream's sheet (which left with v2; Phase 2 rebuilds it) as a screen of its own (`uiOpened`;
      kept instead while another screen is open), and nothing reloads after. While it's open, calls'
      clocks stand still, as for the check sheet (5 minutes at most);
    - in the background, one with a page in it is parked and sorted again 5 s later: dismissed as if closed
      (`popupDropped`) while a call of its extension still runs (the call waits on it: SkyStream's own bot
      checks cover the site), else kept as a promotion, as below;
    - anything else is kept out of sight (`popupKept`, and `popups` with the titles), at most 3 per
      extension, newest first, the same words replacing the older one. The extension's row shows Support,
      which opens them live (`openPopups`). They go when it unloads.
    - On Android a window is hidden as it's added, before it exists, and a kept one's root is GONE, so it
      has no drawing surface while it waits; one added off the main thread shows as Android draws it, and
      is reported (`popupEscaped`).
  - **Pages:** on Android an extension's own WebView is lent to the sheet (platform view `cs3_engine/page`)
    and goes back to its window after; on the JVM engine (desktop, iOS) its stand-in WebView asks the app for a
    page (`webRequest` op `page`), which the app opens in its own browser engine with the extension's user
    agent and shows at the node, and the page's events come back as `webPage`. A WebView no open screen holds
    loads nothing. On both, the Dart view that showed the page left with v2's sheet, and Phase 2 rebuilds it.
    Android runs all pages in one process: one that keeps it for ever is ended with it, and its window closes
    (`Cs3Pages`, joined with challenge_browser's `PageProcess` by the app).
- **Conversion (desktop and iOS):** dex2jar (ThexXTURBOXx's maintained fork) turns DEX into JVM
  classes once per plugin file, cached by hash in `<dataDir>/converted`. Methods convert on a few
  shared threads, outside the engine's load lock: without a JIT (iOS) a conversion is a median of
  2 s, and up to minutes for the largest. dex2jar drops named local classes' enclosing methods,
  which kotlin-reflect needs; the converter puts them back from the DEX. It also sends an
  extension's exits and `Class.forName` calls to the engine's stand-ins (below). Cache entries of
  the previous version are carried over with those calls rewritten, not converted again.
- **Plugin class loaders** take Android's classes from the stand-ins, and make every other framework
  class an extension mentions from the index `framework-gen` writes: its real superclass and
  interfaces, enum constants, R ids, and no-op methods. Each is made once, for every extension. Names
  outside the index still get empty stubs (throwables, for the exceptions and errors among them), as
  do CloudStream app classes SkyStream lacks, so code that merely mentions one still loads. A stub is
  marked as one: an extension that asks whether a class exists (`Class.forName`) gets Android's
  answer, "missing" (WatchCircle tells CloudStream from Nuvio so).
  The loaders don't keep an unloaded extension's classes alive through threads it started. Unloading
  removes its providers, extractors, listeners and Jackson cache entries.
- **The desktop runtime:** `tool/build_runtime.dart` links a trimmed Java runtime (every standard
  module, plus the JDK modules extensions use) from the JDK of the platform being built; the build
  carries it as an asset and the app unpacks it once into `<dataDir>/../runtime`. Without one, the
  app uses the machine's Java 17 or newer (JAVA_HOME, macOS's java_home, Android Studio's).
- **Android** loads the `.cs3` DEX directly, like CloudStream. The host activity must be an
  `AppCompatActivity` that extends `com.lagradost.cloudstream3.MainActivity`, because extensions
  cast to it; SkyStream's `MainActivity` hosts Flutter in a `FlutterFragment` for that. The app's
  `Application` must be `dev.akash.cs3engine.android.ExtensionHostApplication` (or extend it): an
  extension restarting the app through its application context is stopped there, and a web page it
  opens there goes to the app (`openUrl`), as one through the activity does. A link that names an app,
  or a film's type, goes to Android.
- **Failures stay contained:** calls time out even when an extension blocks its thread, a failing
  load leaves nothing registered, and on Android a crash on an extension's thread is ignored.

## Tests

- `packages/sky_extensions/test/cloudstream/` and `test/catalog/` cover the app side; the app's
  own tests fake the engine with `test/support/fake_cs3_engine.dart`.
- **Extension screens, on a device:** the app's device suites that drove v2's screens left with them
  (plan 1K), and Phase 2 rewrites the ones it needs. They were `integration_test/cloudstream/`'s
  `extension_settings_test.dart`, `extension_popups_test.dart`, `cloudstream_switch_test.dart` and
  `extension_pages_test.dart` (SkyStream's test extension: its controls, windows, switch and pages),
  `playback_test.dart` (installing extensions and playing a video, against live sites), and
  `maestro/cloudstream_playback.yaml` (the same on a release build).
- **Device suites on a Mac:** `integration_test/cloudstream/support.dart` stays, for the player's
  device suites among others. On a Mac, a test's frames stop while the display sleeps, and every
  pump waits for one: the macOS app's tests keep the display awake while they run, and print
  `CS3-NO-FRAMES` if frames stop anyway. Run the iOS simulator's under `caffeinate -di`.
- The engine's own tests (`engine/*/src/test`, `cd engine && ./gradlew test`) cover the stand-ins,
  the readers, the inflater, the fill and the host.
- **The checkpoint:** `tool/check_cs3_engine.sh`, from the repository root, runs the engine's tests,
  the Android plugin's JVM tests and this package's `flutter analyze` and `flutter test`, which
  `tool/check.sh` leaves out. CI's `cs3-engine` job runs it.

## Licensing

- CloudStream's library (`m2/`) is GPL-3.0, so an app that ships it must be GPL-3.0. So is this
  package (`LICENSE`); the stand-ins adapted from CloudStream's app are marked in their headers.
- OpenJDK is GPL-2.0 with the Classpath Exception. The iOS build applies patches from Mangatan's
  repository, and compiles in `symbol_keeper.cpp` from openjdk-mobile/ios-tools (AGPL-3.0).
- dex2jar is Apache-2.0, ASM is BSD-3-Clause, Gson is Apache-2.0.
