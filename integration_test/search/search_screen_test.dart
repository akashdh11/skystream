/// Search's screen on a device (plan 3G, Task 3G-17; Rulings 3G-26 and
/// 3G-104): `SEARCH-SCREEN`, the real app's Search driven as a person drives
/// it, by touch on a phone and a tablet, by the pointer and keys on macOS, and
/// by the D-pad on a TV.
///
/// The real app starts through `bootstrap()`, as Home's screen suite starts it
/// (`integration_test/home/home_screen_test.dart`), so it runs on the app's
/// own data: its support folder, its database and its preferences. Every site
/// is the suite's own process's, on the device's loopback, and every package,
/// title, key and address is made up.
///
/// **Before anything** it fails at once, writing nothing, unless it runs as
/// the preview app (`expectPreviewApp`, by the app's own id: the production
/// app's data is never touched); and once the app is up, unless the extension
/// state is fresh (`expectFreshExtensionState`).
///
/// **The start,** on a fresh install:
/// 1. **The servers:** `SearchSteps` (Task 3G-16) serves, as they are, its
///    five synthetic SkyStream packages, each answering "Stand-in" with 20
///    titles that have posters of their own, a Stremio add-on, Nuvio's two
///    scrapers, TMDB's stand-in with its made-up key, and `PosterServer`'s
///    art. Beside them the suite serves one package of its own that fails by
///    design ([_Failing]): the synthetic set's package under the stem
///    `failing`, `dev.skystream.test.failing00` in a repository of its own
///    (`SyntheticSkyStream.serve(stem:)`, the least the set gained for it),
///    on a server of its own whose search answers its first ask 503, so the
///    submit's search of it fails, and each later ask with titles
///    (`failSearches: 1`), its chip's Retry's among them.
/// 2. **The app:** `bootstrap()`'s root mounted again with `SearchSteps`'
///    overrides (TMDB's client on the stand-in), the suite's count of
///    Search's sources ([_CountedSources]), its count of the history's
///    writes ([_CountedHistory]), and the catalogs reaching both
///    servers' sites over http (`withRootOverrides`, `plainCatalogFetcher`);
///    the shell and the first idle waited for.
/// 3. **The set:** `SearchSteps.install` installs its seven entries through
///    the catalogs, as the extension page does, then the failing package is
///    installed the same way, and Search's view lists all eight ready.
/// 4. **The recents:** `SearchSteps.remember` writes its ten made-up recents
///    through the history, four of them holding "stand".
/// 5. **Search:** on a TV, focus on the rail's Home item, Back from the page
///    taking it there when it is not, sent as the host cases send it, a bare
///    `handlePopRoute()` (never Back on the rail, where it would leave the
///    app), then Up to Search and OK; elsewhere a tap or a click on Search in
///    the pill. Before a query the panel is Search's body, with the ten
///    recents newest first.
///
/// **Then, by form factor** (Ruling 3G-26), each step an `expect` with its
/// reason, the first that fails ending the run:
/// - **A phone, by touch,** held upright, which it checks before the install;
///   and **a tablet, by touch:**
///   1. **suggestions:** a tap in the field; "Stand" typed (`typeInto`): the
///      panel shows the four recents that hold it, and TMDB's suggestions
///      come, asked of TMDB 350 ms after the last key, not before;
///   2. **a submit:** "Stand-in" typed and the keyboard's search key: the
///      results settle, "8 providers · 7 answered", eight chips, seven
///      sections with hits, Nuvio's (TMDB's) among them, and the failing
///      package's section collapsed to its chip, "failed · Retry", with no
///      rail; the submit writes one history row, its query's, which heads
///      the history, read from the app's store;
///   3. **the chip's Retry:** a tap on the chip runs that section again, and
///      it alone, and its site answers with titles: the section stands again
///      with its hits, every chip answered and none offering Retry, the band
///      and the status kept at their slots, "8 providers · all answered", and
///      no history row written (lens B's M3);
///   4. **the sections:** the results scrolled down until the failing
///      section's rail is built, a card for each of its titles, then on to
///      Nuvio's, found by its name, "TMDB", in its header, beside its id and
///      its hits; then back at their top;
///   5. **on a phone, the panel in place of the body:** a tap in the field,
///      the panel in the results' place, the results kept offstage, and the
///      keyboard over the bottom pill, which stays where it was; then Back
///      (`handlePopRoute`) under touch: the panel closes, the field lets go,
///      and the view's bottom inset is back to 0 (Ruling 3G-104). **On a
///      tablet,** the panel as the flyout over the results, and Back closes
///      it, the field letting go (Rulings 3G-98(1) and 3G-99);
///   6. **Only one provider:** the provider pill, its picker, the first of
///      `SearchSteps`' packages: its section alone, "1 provider · 1
///      answered", its name on the pill; then the picker's All providers: the
///      eight again, every one standing;
///   7. **View all:** on a phone, the first section's heading opens its grid
///      page, the section's titles, and asks nothing; Back closes it, and the
///      panel stays shut (Ruling 3G-98(4)). **On a tablet,** Ruling 3G-98(4)
///      as touch meets it (Ruling 3G-126): a tap in the field, the flyout
///      showing; Esc, a key event, shuts it, focus kept in the field; a touch
///      on the chip leaves the field its focus and opens the grid page,
///      asking nothing; Back closes the page, hands focus back to the field,
///      and the flyout stays shut; a tap in the focused field opens it
///      (Ruling 3G-96), and Back closes it, the field letting go;
///   8. **a card's menu:** a long press on the first section's first card
///      through `holdTouch`, held as long as the person's own Touch and hold
///      delay asks and 300 ms more: a sheet on a phone, a popover on a
///      tablet, View details first; Back closes it;
///   9. **a tab return:** the results dragged down, then a tap on Home and
///      one on Search: the results built again at the offset, asking nothing
///      and writing no history row;
///   10. **a drop** (Rulings 3G-118 and 3G-7): Only one provider again, by
///      the picker; a tap on Home; a critical warning on the app's memory
///      pressure bus (`memoryPressureBusProvider`) while Search is away,
///      which drops the results; a tap on Search: the kept query runs once,
///      Only, its one provider asked, no TMDB request, and no history row;
///   11. **Clear's confirm:** a tap in the field and on its ×: the panel's ten
///      recents, the submitted query first, and Clear; Clear asks first,
///      Cancel clears nothing, and OK clears them.
/// - **macOS, by the pointer and keys,** at the app's default window: the
///   touch steps by clicks, the field focused by a click, and moreover Down
///   from the field enters the panel on its first recent (Ruling 3G-95); the
///   flyout, which Esc closes with focus kept in the field (Ruling 3G-98(2)),
///   and straight after it a click in the field so focused, which opens the
///   flyout again (Ruling 3G-96), then View all, whose closing page leaves
///   the flyout shut (Ruling 3G-98(4); a click outside a focused field lets
///   go of it on a desktop, so the page takes no focus from the field there);
///   a card's menu by a right click, a popover with a corner at the pointer,
///   which Esc closes; Esc for Back, and the results scrolled by the wheel.
///   The chip's Retry, the sections, the drop and Clear's query first are the
///   touch steps', by clicks.
///   Esc reaches the app as a Mac delivers it (Ruling 3G-136): the key,
///   then, when the framework leaves it to the platform with a field
///   focused, the `cancelOperation:` that macOS's text input sends that
///   field ([macEsc]).
/// - **A TV, by the D-pad,** on U3 (plan 3T, Ruling 3T-19): TV-low or the mid
///   class, a 4 GB TV, by its facts (`deviceFactsProvider`), which it checks
///   before the install and prints as `tv_class`. Lever 1, the results
///   building nothing past their view (Task 3G-15b), is expected on TV-low
///   alone. No step presses Back as a key: Back is sent as the host cases send
///   it, a bare `handlePopRoute()`, and Search is left by the D-pad. Left and
///   Right are pressed as a left-to-right page lays them out, which the steps
///   check first: the round runs in English.
///
///   Each step mirrors the host case and the ruling it names (3G's device fix
///   2), each case green in a host run, under `test/features/search/` unless
///   its path is given whole:
///
///   | Step | Host case | Ruling |
///   |---|---|---|
///   | 1. The grid and the panel | Task 3T-7's "end from the grid's end-most keys lands on the panel's line nearest the key while the panel shows" (`search_u3_focus_test.dart:911`), and Task 3T-8a's first, "on a TV the panel shows in the results column once the grid's typing holds a text that isn't the query and the panel holds a row…" (`search_u3_test.dart:1773`) | 3T-8, 3T-9 |
///   | 2. The Keyboard key | Task 3T-6's Keyboard case, "the Keyboard key asks the field's entry with its text, the search hint and the search action; its answer is written, told and submitted, and focus comes back to the Keyboard key" (`search_u3_test.dart:1488`) | 3T-11 |
///   | 3. Up to the pills, Down into the chips, Retry | Task 3T-7's Up and Down cases, "Up from the first band, the panel's top or a message's primary lands on the pills, never the field" (`search_u3_focus_test.dart:1170`) and "Down from a pill lands on the panel's nearest line while it shows, else the results' entry, fromBar heard once" (`search_u3_focus_test.dart:1101`) | 3T-8 |
///   | 4. The sections, View all, a card's menu, the provider picker, the tab return, the drop | 3G's cases: the sections, "Down from the bar enters the first section with hits where TV-low does…" (`search_tv_test.dart:1364`) and "Down from the bar's pills hands on to the entry rule…" (`search_tv_test.dart:1404`); View all, "View all shows on every section with results…" (`search_results_view_test.dart:2478`); a card's menu, "a card's tap opens its target, and its menu offers View details…" (`search_results_view_test.dart:2708`); the picker, "while one provider is chosen its pill names it, through an update of its plugin too…" (`search_bar_test.dart:816`); the tab return, "a tab to Home and back rebuilds Search from the kept sections with no request" (`search_return_test.dart:754`) and "on a TV focus comes back to the remembered card…" (`search_return_test.dart:935`); the drop, "on a TV the return after a drop enters the new run fresh…" (`search_return_test.dart:997`) and "a query narrowed to one provider and dropped while away runs once at the return, in its scope…" (`search_return_test.dart:2522`). Task 3T-5's narrowing pick, "on a TV a narrowing pick puts focus on the provider pill…" (`search_bar_test.dart:2251`); Task 3T-7's return cases, "on a TV a return left through the grid with results held lands on the card the column remembers…" (`search_return_test.dart:1595`) and "on a TV the list's kept place on a return is the remembered card's section…" (`search_return_test.dart:1725`); Task 3T-8b's two renamed exits (`search_return_test.dart:1428`, `search_return_test.dart:1509`) | 3T-6, 3T-7, 3T-8, 3T-14 |
///   | 5. Back, as `handlePopRoute()` | Task 3T-8b's ladder cases: "with the panel over held results, Back closes the panel…" (`search_u3_test.dart:2286`), "with a query held and focus on a card, Back clears…; the next Back goes to the rail" (`search_u3_test.dart:2399`), and the ladder's other cases beside them; what a clear by Back leaves, "a clear by Back writes no history row and deletes none" (`search_u3_test.dart:3121`); and this step and the next as the round runs them, scoped after the drop, "the device round's Back and Clear recent searches under Only one provider, by the D-pad…" (`search_u3_test.dart:3179`) | 3T-10, 3T-22, 3T-45 |
///   | 6. "Clear recent searches" | Its first move, Right from the rail back to the field, "the stop focus came from is returned to once" (`test/app/shell/rail_focus_test.dart:196`); Task 3T-8a's Clear cases: "on a TV the recents end with Clear recent searches…" (`search_panel_test.dart:1053`), "with suggestions too, a TV's lines go recents, search-panel.clear, then suggestions…" (`search_panel_test.dart:1107`) and "Clear recent searches asks R3-58's confirm with Cancel focused; Cancel leaves focus on the row; Clear empties the recents and puts focus on the pills once the confirm has handed it back" (`search_panel_test.dart:1165`); and step 5's scoped case (`search_u3_test.dart:3179`) | 3T-9 |
///   | 7. The real Back, opt-in | Its set-up's Down from the failing chip into the first section, "a TV's order: the field, the grid, the pills, the chips' Retry stops, the check section, then the sections, each row ending on its end tile" (`search_tv_test.dart:1040`); Task 3T-8b's "Back as Android 16 delivers it, goBack's down that no widget takes, then popRoute, then the up, clears once…" (`search_u3_test.dart:2764`); the key itself comes through Android's own input path | 3T-10 |
///
///   The moves between them are Task 3T-7's other cases, in
///   `search_u3_focus_test.dart`: Down from the field into the grid on a
///   (`:860`), end from the grid with results onto a chip's Retry (`:910`),
///   start from a panel line or a first card onto the grid key at its height
///   (`:1208`), and start from the grid's start-most keys (`:884`) and from
///   the field (`:848`) onto the rail; and the band's order (`:811`). Three
///   more are pinned in other cases: step 5's clear by Back, which asks
///   nothing and writes no row (`search_u3_test.dart:3121`); step 6's first
///   move, Right from the rail back to the field
///   (`test/app/shell/rail_focus_test.dart:196`); and step 7's set-up, Down
///   from the failing chip into the first section (`search_tv_test.dart:1040`).
///   Steps 5 and 6 run scoped, in Search's state after the drop, as one host
///   case runs them too (`search_u3_test.dart:3179`).
///
///   1. **The grid and the panel:** Down from the field enters the grid on a;
///      "stand", the typed text lower-cased, typed through it
///      (`letterGridPresses`): the panel shows the four recents that hold it,
///      then TMDB's suggestions, asked of TMDB for "stand" 350 ms after the
///      last key, not before; along the top row to its end-most key, f, and
///      end from it onto the panel's line at its height;
///   2. **the Keyboard key:** start from the line onto the grid key at its
///      height, and along the grid to the Keyboard key; OK opens the system
///      keyboard's entry with "stand" in it, whose field takes "Stand-in"
///      and the search key in one turn (`typeWithAction`; Ruling 3T-62).
///      The results settle as off a TV, and on TV-low build nothing past
///      their view; the submit writes one history row, its query's, which
///      heads the history, read from the app's store; and focus is back on
///      the Keyboard key;
///   3. **up to the pills, down into the chips:** end from the grid, through
///      its Search key, onto the failing package's chip, the results' entry;
///      Up to the pills, never the field, and Down into the chips on the
///      failing one (Rulings 3G-108 and 3G-112); OK runs it again, focus
///      moving on to the first card of the first section (Ruling 3G-63), and
///      its site answers with titles, as off a TV;
///   4. **the sections, View all, a card's menu, the scope's picker, the tab
///      return and the drop,** as 3G's, Up going to the pills:
///      - Down through the sections to Nuvio's, named "TMDB" in its header, and
///        on to the failing one, with its rail of titles, last since it
///        answered last (plan 3I, decision 6); Up to the pills, and Down into
///        the first section again;
///      - Right to the first section's end tile; OK opens its View all, Back
///        returns to the tile; Left to its last card, OK held opens its menu,
///        a panel with View details first, and Back closes it;
///      - Up to the pills, no chip offering Retry now; the provider pill's
///        picker, the first of `SearchSteps`' packages, and focus back on the
///        pill; the picker again, its All providers one row up, and focus on
///        the pill once more (plan 3I, decision 3);
///      - **a tab return:** Down from the pills through three sections, and
///        Right along the third; out by the D-pad: start along its rail to
///        its first card, onto the grid key at its height, and along the grid
///        to the rail; Home, and Search again through the rail: focus on the
///        card the column remembers, that first card (Ruling 3T-8), the
///        results at their offset, on TV-low nothing past their view, nothing
///        asked, and no history row;
///      - **a drop:** Up to the pills, Only one provider by the picker, and
///        focus on the provider pill; out by the D-pad, start along the band
///        through the field's × and the field to the rail, then Home; the
///        critical warning while Search is away; Search again through the
///        rail: the run as off a TV, and focus on the field, the new run
///        entered fresh;
///   5. **Back,** each a bare `handlePopRoute()` (Ruling 3T-10):
///      - Down into the grid on a, along to Backspace and OK: the field holds
///        "Stand-i", which the submitted query, a recent, holds, so the panel
///        lies over the held results with its suggestions. Back closes it:
///        the field shows the query again, the results come back at their
///        offset, focus stays on Backspace, and nothing is asked nor written;
///      - along the grid's action row and end from it into the section, on a
///        card: Back clears the search, the field empty and no query held;
///        the idle panel shows its ten recents, the submitted query first,
///        and focus is on the field; nothing is asked nor written;
///      - the next Back is the shell's: focus on the rail's Search item;
///   6. **"Clear recent searches"** (Ruling 3T-9): Right from the rail back to
///      the field, Down into the grid, end from its top row onto the panel's
///      line, and Down to the row that ends the recents; OK, and the confirm
///      opens on Cancel: OK keeps the recents, focus back on the row; OK,
///      Right to the confirm's Clear and OK: the recents are gone, and focus
///      is on the pills once the confirm has handed it back (Ruling 3T-44);
///   7. **the real Back, opt-in** (below), for the round alone: built with
///      `--dart-define=SEARCH_SCREEN_REAL_BACK=true`, the suite runs the start
///      and this step alone; without it, the step never runs.
///
/// **The key scan** (Ruling 3G-22's device line; Ruling 3H-47) seeks TMDB's
/// stand-in's made-up key in every file under the app's support folder,
/// executables and libraries included (`filesHolding`), twice: after the
/// cases, on a run that passed them, no file may hold it; and in the
/// `finally`, whatever the run found, before the line prints and before the
/// clean-up takes the set off the app, the files that hold it are counted
/// for the line's `key_files`, so a failing target still reports it (lens
/// A's M2). A failure names each file that holds it, never the key, and
/// nothing prints it.
///
/// **What a request is:** a call of Search's sources, counted by the override
/// the app starts with ([_CountedSources]): a SkyStream package's search,
/// Stremio's or TMDB's, Nuvio's section; or a request TMDB's stand-in
/// answered, its suggestions among them. A tab return asks for none: Search
/// is built again from the kept sections (Task 3G-15a). A failure names the
/// sections' ids and the requests' paths, never a query, which holds the key.
///
/// **What a history write is:** an `add` of the app's search history store,
/// counted by the override the app starts with ([_CountedHistory]), which
/// passes each on to the store unchanged: the same database, the same rows.
/// The submit writes one, its query's, the count's positive control on every
/// target; the chip's Retry, a tab return and the run after a drop write
/// none, each judged by the count across its step (Ruling 3G-134). The count
/// is the check, not the history as read: a repeat's write moves only its
/// row's time, and `recent()` gives the queries alone.
///
/// **The view state is read to check, never to drive,** and only while Search
/// shows (`searchScreenControllerProvider`): a read with Search gone would
/// build a controller of the suite's own. Every wait is bounded and names
/// what it waited for, with where focus stands, and each looks again every
/// 100 ms, pumping (`pumpUntil`).
///
/// **The real Back** (Ruling 3T-19's step 7; Rulings 3T-10, 3T-30 and 3T-35)
/// proves Back on Android 16 with a real key, which only the round can send:
/// its stand-in results live in the suite's process, so a launch of the app
/// alone would hold no card. After the start, through the Keyboard key,
/// "Stand-in" is submitted and its results checked as in step 2; end from
/// the grid onto the failing chip, then Down into the first section, on a
/// card. Then, its counts listening:
/// 1. it prints `SEARCH-SCREEN real_back=ready`, and the round sends
///    `adb shell input keyevent 4`, Android's own input path;
/// 2. it waits up to 120 s, by `pumpUntil`, for the field to empty and the
///    search to clear; pumps 2 s more and requires focus still on the field,
///    so a press that also went on to the shell's Back fails the suite; then
///    prints `real_back=cleared`, and the round sends its second;
/// 3. it waits up to 120 s for focus on the rail's Search item; pumps 2 s more
///    and requires it still there, so a late second up is counted (Ruling
///    3T-35, N13); then prints `real_back=rail`.
///
/// Each line holds where focus is and the counts so far, and the screen holds
/// about 3 s after it for the round's screenshot:
///
/// ```
/// SEARCH-SCREEN real_back=<ready|cleared|rail> focus=<stop> started=<n> keys=<n> up_cancelled=<n>
/// ```
///
/// - `started`: `handleStartBackGesture` calls, heard by a
///   `WidgetsBindingObserver` that answers false, which leaves the
///   framework's path as it was; recorded, not judged (Ruling 3T-19);
/// - `keys`: `goBack` key-downs, heard by a `HardwareKeyboard` handler that
///   answers false;
/// - `up_cancelled`: `goBack` key-ups that carry Android's `FLAG_CANCELED`,
///   0x20, heard by a passive `RawKeyboard` listener (Ruling 3T-30): on
///   Android 16's path each up is cancelled once the back callback has run, so
///   on API 36 or later it reads 1 at `cleared` and 2 at `rail`, as `keys`
///   does.
///
/// Each listener takes nothing, and each is removed as the step ends, pass or
/// fail. The raw key API is deprecated since Flutter 3.18 and is the only one
/// that gives Android's key flags, so each line that names it carries its own
/// ignore of `deprecated_member_use`, and none is file-wide.
///
/// It prints one line once its cases have run, pass or fail, each figure
/// recorded the moment it is measured, `null` for a step not reached:
///
/// ```
/// SEARCH-SCREEN sections=<n> chips=<n> collapsed=<n> return_requests=0 entry=<stop> nuvio=<n> tv_class=<low|mid> key_files=<n>
/// ```
///
/// - `sections`: the sections the results stand with hits as the submit
///   settles, 7;
/// - `chips`: the chips band's chips, a section each, 8;
/// - `collapsed`: the failed sections collapsed to their chips as the submit
///   settles, 1;
/// - `return_requests`: the requests the tab return asked, 0;
/// - `entry`: on a TV, the stop focus landed on as Search came back, judged
///   against the card the results column remembers, the first card of the
///   section it was left from (Ruling 3T-8); `na` off a TV, where nothing
///   takes focus at rest;
/// - `nuvio`: the titles in Nuvio's section, TMDB's;
/// - `tv_class`: on a TV, its RAM class by its facts, `low` or `mid` (Ruling
///   3T-19); `na` off a TV;
/// - `key_files`: the files under the app's support folder that hold TMDB's
///   stand-in's made-up key, 0, counted in the `finally` before the clean-up,
///   pass or fail; `null` with no app or no set started, or when the count
///   failed, which a `PERF_SEARCH` line names by its type.
///
/// **The end,** in a `finally`, whatever the run found: the key's files
/// counted, then the line printed; the history rows the run wrote removed,
/// so the perf suites the round drives on this install after it show no
/// recents; the failing package and `SearchSteps`' set taken off the app; and
/// the servers closed. None throws: what could not be taken back or stopped
/// is printed as a `PERF_SEARCH` line, by its type alone.
///
/// **CI's smoke legs must leave it out,** as they leave `integration_test/home/`
/// out (Ruling 3D-21): it needs a fresh install of the preview app and the
/// app's own data, and those legs share one install, on desktops that
/// `expectPreviewApp` refuses besides. `.github/workflows/ci.yml`'s four
/// `find` lists are to name `integration_test/search/` beside
/// `integration_test/home/`.
///
/// **Running it,** as the exit's round runs it (Ruling 3G-27): one device at a
/// time, each on a fresh install of the preview app. Every server is in the
/// suite's own process, so nothing is served from the Mac:
///
/// ```
/// D='--flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true'
/// ```
///
/// - **macOS** (`-d macos`), under the preview-data guard Home's screen suite
///   runs under, its window at the app's default size. The suite keeps the
///   display awake while it runs (`keepAwake`):
///
///   ```
///   flutter test integration_test/search/search_screen_test.dart -d macos $D
///   ```
///
/// - **The TV emulator** (`Television_4K`, `-d SERIAL`), at 1080p
///   through `tool/perf/at_1080p.sh`, with `--no-uninstall`, the preview app
///   uninstalled before the run and after it; once as it boots, TV-low, and
///   once booted with `-memory 4096`, the mid class (Ruling 3T-21):
///
///   ```
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/search/search_screen_test.dart -d SERIAL --no-uninstall $D
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   ```
///
///   The real Back runs on TV-low the same way, its define added; the round
///   records `persist.wm.debug.predictive_back` and the API level, and sends
///   one Back as `real_back=ready` prints and one as `real_back=cleared`
///   prints, never a third:
///
///   ```
///   bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/search/search_screen_test.dart -d SERIAL --no-uninstall $D --dart-define=SEARCH_SCREEN_REAL_BACK=true
///   adb -s SERIAL shell input keyevent 4
///   ```
///
/// - **The tablet emulator and the phone emulator,** each alone, its serial
///   as `SERIAL`, the same without the wrapper, the phone held upright
///   with its on-screen keyboard showing: with a hardware keyboard attached,
///   Android shows none unless its "Use on-screen keyboard" setting is on,
///   and the phone's panel step waits for the keyboard's inset:
///
///   ```
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   flutter test integration_test/search/search_screen_test.dart -d SERIAL --no-uninstall $D
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   ```
///
/// `SKYSTREAM_NO_BACKGROUND_UPDATES` keeps the app's own update pass away from
/// the packages.
// The printed line is the report, and what could not be taken back is printed.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        LogicalKeyboardKey,
        PhysicalKeyboardKey,
        PredictiveBackEvent,
        // The real Back's raw key listener's, deprecated since 3.18: the only
        // API that gives Android's key flags (Ruling 3T-30; [_BackCounts]).
        // ignore: deprecated_member_use
        RawKeyEvent,
        // ignore: deprecated_member_use
        RawKeyEventDataAndroid,
        // ignore: deprecated_member_use
        RawKeyUpEvent,
        // ignore: deprecated_member_use
        RawKeyboard,
        TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope, Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FormFactor,
        InputModality,
        NfContext,
        NfDialogSurface,
        NfLetterGrid,
        NfMenuRow,
        NfPopoverSurface,
        NfPosterGrid,
        NfRail,
        NfSectionHeader,
        NfSheetSurface,
        NfStatusChip,
        NfStatusChipKind,
        NfTvPanelSurface,
        pickInDirection;
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, MemoryPressureLevel, RamClass;
import 'package:sky_data/sky_data.dart' show SearchHistoryStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallResult,
        CallScope,
        ExtensionCatalog,
        FanOutPacer,
        StremioSearchBatch;
import 'package:sky_test/sky_test.dart'
    show
        TestHttpServer,
        filesHolding,
        findStop,
        focusedStopId,
        hold,
        letterGridPath,
        letterGridPresses,
        press;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        searchHistoryStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, startupTimelineProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart'
    show
        ProviderAnswer,
        SearchHit,
        SearchSources,
        searchSources,
        searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show
        SearchableProvider,
        SearchableState,
        kNuvioSectionId,
        searchableProvidersProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/search_suggestions.dart'
    show kSearchSuggestionDelay;
import 'package:skystream/common/search/search_history.dart'
    show kSearchHistoryEmptyFieldLimit, kSearchHistoryTypingLimit;
import 'package:skystream/common/search/search_results.dart'
    show SearchResultsState, searchResultsProvider;
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/common/search/search_summary.dart' show SearchSummary;
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/search/application/search_view_state.dart'
    show SearchPhase, SearchViewState;
import 'package:skystream/features/search/presentation/search_chips.dart'
    show SearchChipsBand, searchChipStop;
import 'package:skystream/features/search/presentation/search_one_view.dart'
    show searchOneGroup;
import 'package:skystream/features/search/presentation/search_panel.dart'
    show SearchPanel, SearchPanelFlyout;
import 'package:skystream/features/search/presentation/search_screen.dart'
    show SearchScreen;
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show SearchSectionView, searchSectionGroup;
import 'package:skystream/features/search/presentation/search_status.dart'
    show searchOneStatusOf, searchStatusOf;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

import '../perf/support/search_steps.dart' show SearchSteps;
import '../support/device_steps.dart'
    show holdTouch, keepAwake, pumpUntil, typeInto, typeWithAction;
import '../support/plain_app.dart'
    show
        expectFreshExtensionState,
        expectPreviewApp,
        plainCatalogFetcher,
        withRootOverrides;
import '../support/suite_steps.dart' show cornerGap, SuiteSteps;
import '../support/synthetic_set.dart' show SkyStreamBatch, SyntheticSkyStream;
import '../support/test_undo.dart' show takeBack;

/// The sections a search has here (Ruling 3G-26), a chip each: `SearchSteps`'
/// five SkyStream packages', its add-on's, Nuvio's (TMDB's), and the failing
/// package's.
const _sections = SearchSteps.skyStream + 3;

/// The sections that stand with hits: all but the failing package's, which
/// collapses to its chip.
const _standing = _sections - 1;

/// The stem the failing package is named by (`SyntheticSkyStream.serve`):
/// `dev.skystream.test.failing00`, in `dev.skystream.test.failingrepo`.
const _failingStem = 'failing';

/// What each line about the clean-up starts with: `SearchSteps`' own.
const _undo = 'PERF_SEARCH';

/// The bar's stops (`search_bar.dart`): the field, its ×, and the provider
/// pill. There is no pill for Live TV: `SearchSteps`' providers are of one sort
/// (plan 3I, decision 3).
const _field = 'search-field';
const _fieldClear = 'search-field.clear';
const _provider = 'search-provider';

/// The pills, a TV's band's own row group (`search-pills`, Ruling 3T-5): Up
/// from the results column goes to them, never to the field (Ruling 3T-8).
const _pills = {_provider};

/// The panel's Clear (`search_panel.dart`): on a TV the "Clear recent
/// searches" row that ends the recents (Ruling 3T-9).
const _clear = 'search-panel.clear';

/// The letter grid's group on a TV (`search_screen.dart`): each key's stop is
/// `search-grid.<key>`.
const _grid = 'search-grid';

/// The system keyboard's entry's field (`SystemImeEntry`), which OK on the
/// field and the Keyboard key open on a TV.
const _imeField = 'ime.field';

/// The rail's Search item, where focus goes from the field and the grid's
/// start-most keys, and where Back with nothing to undo puts it.
const _railSearch = 'rail.search';

/// Whether the suite runs the real Back alone (Ruling 3T-19's step 7): built
/// with `--dart-define=SEARCH_SCREEN_REAL_BACK=true`, the round's run, the
/// start then that step; without it, the step never runs.
const _realBack = bool.fromEnvironment('SEARCH_SCREEN_REAL_BACK');

/// How long the real Back waits for each Back the round sends, failing the
/// suite at its end.
const _realBackWait = Duration(seconds: 120);

/// How long focus must stay where a real Back put it before its line prints,
/// so a press that went on to a second Back, or a late up, is caught (Ruling
/// 3T-35, N13).
const _realBackCheck = Duration(seconds: 2);

/// How long the screen holds after each `real_back=` line, for the round's
/// screenshot.
const _realBackHold = Duration(seconds: 3);

/// Android's `KeyEvent.FLAG_CANCELED`: set on the up of a Back whose press the
/// back callback took, on Android 16's path (TF§2.3).
const _flagCanceled = 0x20;

/// The results' one scroll view: every provider's sections
/// (`search_results_view.dart`), or the one chosen provider's grid
/// (`search_one_view.dart`).
const _listKey = ValueKey<String>('search-sections');
const _oneKey = ValueKey<String>('search-one-results');

/// How long a wait looks before it looks again.
const _step = Duration(milliseconds: 100);

/// How long a step that must ask nothing waits once it has ended before the
/// requests are counted: a call the return started, a microtask on, is well
/// within it.
const _quiet = Duration(seconds: 3);

/// Two offsets, or two edges, are the same within this, in dp.
const _slack = 0.5;

/// What the line gives a figure its target has no step for: never null, which
/// is a step not reached.
const _notApplying = 'na';

/// The form factors the suite drives, and the drivers: touch on a phone and a
/// tablet, the pointer and keys on macOS, the D-pad on a TV.
enum _Target { tv, phone, tablet, macos }

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    "Search's screen: five synthetic packages, one that fails by design, a "
    "Stremio add-on and Nuvio's section, driven by a phone's and a tablet's "
    "touch, macOS's pointer and keys and a TV's D-pad: suggestions, a "
    'submit with its chips and Retry, Only one provider, View all, a card\'s '
    'menu, a tab return that asks nothing, a drop that runs once, Clear\'s '
    "confirm and the phone's panel over the keyboard",
    (tester) async {
      // The SEARCH-SCREEN line's figures, in its order: null for a step not
      // reached, "na" for one its target has no step for.
      final line = <String, Object?>{
        'sections': null,
        'chips': null,
        'collapsed': null,
        'return_requests': null,
        'entry': null,
        'nuvio': null,
        'tv_class': null,
        'key_files': null,
      };
      // bootstrap()'s error capture replaces both, and the binding checks
      // them as the test body ends, before any tear-down: they are put back
      // first.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      SearchSteps? steps;
      _Failing? failing;
      ProviderContainer? app;
      keepAwake();
      try {
        // Before the app's own data is opened: the preview app's alone, never
        // the production app's.
        await expectPreviewApp();
        final served = steps = await SearchSteps.start();
        final fails = failing = await _Failing.serve();
        final calls = <String>[];
        final adds = <String>[];
        final container = app = await _startApp(
          tester,
          {...served.plainOrigins, fails.origin},
          [...served.overrides, _countedSources(calls), _countedHistory(adds)],
        );
        await expectFreshExtensionState(container);
        await _Run(tester, container, served, fails, calls, adds, line).run();
      } finally {
        // Counted before the line prints and before the clean-up takes the
        // set off the app, whatever the run found (lens A's M2).
        line['key_files'] = _keyFiles(app, steps);
        print('SEARCH-SCREEN ${_lineOf(line)}');
        // None throws: what could not be taken back or stopped is printed.
        await _removeHistory(app);
        await failing?.remove();
        await steps?.remove();
        await steps?.close();
        await failing?.close();
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// The run's steps, over the app's container, `SearchSteps`' set and the
/// failing package. Each records its figures in the line the moment it
/// measures them.
final class _Run with SuiteSteps {
  _Run(
    this.tester,
    this.container,
    this.steps,
    this.failing,
    this.calls,
    this.adds,
    this.line,
  );

  @override
  final WidgetTester tester;
  final ProviderContainer container;
  final SearchSteps steps;
  final _Failing failing;

  /// The calls of Search's sources so far, each by the id of its section
  /// ([_CountedSources]).
  final List<String> calls;

  /// The writes of Search's history so far, each an `add` of the app's
  /// history store, by its query ([_CountedHistory]).
  final List<String> adds;

  /// How many writes of the history there were as the submit began: the
  /// submit's own are those after ([_expectSubmitWrote]).
  var _addsBeforeSubmit = 0;

  /// The SEARCH-SCREEN line.
  final Map<String, Object?> line;

  /// The form factor the shell is laid out for, and so the driver.
  late final _Target _target;

  /// Whether the TV is TV-low (`DeviceFacts.isTvLow`), where lever 1 builds
  /// nothing past the results' view; read on a TV alone ([_expectTvClass]).
  late final bool _tvLow;

  /// The failing package's section's id, as Search's view lists it.
  late final String _failingId;

  /// The app's strings, in the device's language: what the chips, the
  /// summary, the menus and the confirm say.
  late final AppLocalizations _l10n = AppLocalizations.of(
    tester.element(find.byType(AppShell)),
  )!;

  /// The start's last steps, then the form factor's, then the key scan.
  Future<void> run() async {
    _target = _targetOf();
    if (_realBack && _target != _Target.tv) {
      fail(
        'the real Back (SEARCH_SCREEN_REAL_BACK) runs on a TV alone (Ruling '
        '3T-19), and this is a ${_target.name}: run it on the TV emulator',
      );
    }
    if (_target != _Target.tv) {
      line['entry'] = _notApplying;
      line['tv_class'] = _notApplying;
    }
    if (_target == _Target.phone) expectUpright();
    if (_target == _Target.tv) _expectTvClass();
    await steps.install(container);
    await failing.install(container);
    _failingId = await _untilListed();
    await SearchSteps.remember(container);
    await _openSearch();
    await _idlePanel();
    switch (_target) {
      case _Target.tv:
        await _tv();
      case _Target.phone:
      case _Target.tablet:
        await _touch();
      case _Target.macos:
        await _macos();
    }
    _keyKept();
  }

  /// The form factor the shell is laid out for: a TV; a desktop on macOS; a
  /// phone; or a tablet. Any other fails, naming it: the round runs on the
  /// TV emulator, the tablet and phone emulators and macOS (Ruling 3G-27),
  /// and `expectPreviewApp` has refused Windows and Linux.
  _Target _targetOf() {
    final form = FormFactor.of(tester.element(find.byType(AppShell)));
    if (form.isTv) return _Target.tv;
    if (Platform.isMacOS && form.device == DeviceClass.desktop) {
      return _Target.macos;
    }
    if (form.device == DeviceClass.phone) return _Target.phone;
    if (form.device == DeviceClass.tablet) return _Target.tablet;
    fail(
      "Search's device suite drives a phone, a tablet, macOS or a TV (Ruling "
      '3G-27), and this is a ${form.device.name} on '
      '${Platform.operatingSystem}',
    );
  }

  /// A TV's steps are TV-low's or the mid class's, a 4 GB TV's, by the
  /// device's facts (Ruling 3T-19): the round runs the TV emulator as it
  /// boots, TV-low, and booted with `-memory 4096`, the mid class (Ruling
  /// 3T-21). The class goes in the line as `tv_class`, recorded before it is
  /// judged. Lever 1, the results building nothing past their view (Task
  /// 3G-15b), is TV-low's alone ([_tvLow]).
  void _expectTvClass() {
    final facts = container.read(deviceFactsProvider);
    line['tv_class'] = facts.ramClass.name;
    expect(
      facts.isTv &&
          (facts.ramClass == RamClass.low || facts.ramClass == RamClass.mid),
      isTrue,
      reason:
          "a TV's steps are TV-low's or the mid class's (Ruling 3T-19), and "
          'this TV is of the ${facts.ramClass.name} class, '
          '${facts.totalRamMb} MB: run on the TV emulator at 1080p, as it '
          'boots or booted with -memory 4096',
    );
    _tvLow = facts.isTvLow;
  }

  // -- The start --------------------------------------------------------------

  /// Waits, with the view listened to, for Search's view to list the set's
  /// seven entries and the failing package's, every one ready, and gives the
  /// failing package's section's id.
  Future<String> _untilListed() async {
    final view = container.listen(searchableProvidersProvider, (_, _) {});
    try {
      await until(
        () {
          final providers = view.read().value?.providers;
          return providers != null &&
              providers.length == _sections &&
              providers.every(
                (entry) => entry.state == SearchableState.ready,
              ) &&
              providers.any((entry) => entry.plugin == failing.plugin);
        },
        "the set's seven entries and the failing package's, every one ready, "
        'in the searchable-providers view',
        within: SearchSteps.readyBound,
      );
      return view
          .read()
          .value!
          .providers
          .singleWhere((entry) => entry.plugin == failing.plugin)
          .id;
    } finally {
      view.close();
    }
  }

  /// Search, from Home: on a TV through the rail, its field taking focus as
  /// the idle screen's entry (Ruling 3G-19); elsewhere by Search in the pill.
  Future<void> _openSearch() async {
    if (_target == _Target.tv) {
      await _parkOnRail();
      await move(
        'U',
        'rail.search',
        'Up on the rail reaches Search, its first',
      );
      await press(tester, 'O');
      await until(
        () =>
            _onSearch() &&
            find.byType(HomeScreen).evaluate().isEmpty &&
            focusedStopId() == _field,
        'Search, its field with focus (Ruling 3G-19), and Home released with '
        'its tab',
      );
      return;
    }
    await _hit('nav.search');
    await until(
      () => _onSearch() && find.byType(HomeScreen).evaluate().isEmpty,
      'Search, and Home released with its tab',
    );
  }

  /// A TV's focus on the rail's Home item: Back from Home's page moves it
  /// there, the TV ladder's first rung, sent as `handlePopRoute()` ([_tvPop]).
  /// Back is never sent with focus on the rail: on the default tab it would
  /// leave the app.
  Future<void> _parkOnRail() async {
    // The install's states have come and gone: focus settles where they left
    // it.
    await dwell(const Duration(milliseconds: 500));
    if (!onRail()) await _tvPop("Back from Home's page");
    await focusOn(
      'rail.home',
      "Back from Home's page moves focus to the rail's Home item, the TV "
          "ladder's first rung",
    );
  }

  /// Before a query the panel is Search's body, with the ten recents newest
  /// first and the field empty (Task 3G-14).
  Future<void> _idlePanel() async {
    await until(
      () =>
          _onSearch() &&
          findStop(_recent(kSearchHistoryEmptyFieldLimit - 1))
              .evaluate()
              .isNotEmpty,
      "the idle panel, Search's body before a query, with its ten recents",
    );
    expect(
      _state().panel.recents,
      SearchSteps.recents,
      reason:
          "before a query the panel is Search's body, with the ten recents "
          'newest first and the field empty (Task 3G-14; '
          'kSearchHistoryEmptyFieldLimit)',
    );
  }

  // -- A TV -------------------------------------------------------------------

  /// A TV's steps, by the D-pad, on TV-low or the mid class
  /// ([_expectTvClass]), each mirroring the host case and the ruling the
  /// header's table names (Ruling 3T-19). Built with the real Back's define,
  /// the real Back alone ([_tvRealBack]).
  Future<void> _tv() async {
    _expectLeftToRight();
    if (_realBack) {
      await _tvRealBack();
      return;
    }
    await _tvGrid();
    await _tvKeyboard(typed: _typedOnGrid);
    if (_tvLow) _expectNothingPastView('as the results first show');
    await _tvRetry();
    await _tvSections();
    await _tvViewAll();
    await _tvMenu();
    await _tvPicker();
    await _tvReturn();
    await _drop();
    await _tvLadder();
    await _tvClear();
  }

  /// A TV's steps press Left and Right as a left-to-right page lays them out,
  /// and read the grid's end-most keys on its right ([_topEndKey]): the round
  /// runs in English. A page that reads right to left fails here, before any
  /// press, naming it.
  void _expectLeftToRight() {
    expect(
      Directionality.of(tester.element(find.byType(SearchScreen))),
      TextDirection.ltr,
      reason:
          "a TV's steps press Left and Right as a left-to-right page lays "
          'them out: run the device in a left-to-right language, as the '
          "round's English",
    );
  }

  /// Step 1, the grid and the panel (Rulings 3T-8 and 3T-9): Down from the
  /// field enters the grid on a, and "stand", the typed text lower-cased,
  /// is typed through it as `letterGridPresses` gives the presses. The panel
  /// shows the four recents that hold it (`kSearchHistoryTypingLimit`), and
  /// then TMDB's suggestions, from a request for "stand" that TMDB's stand-in
  /// received no sooner than 350 ms after the text was typed (Ruling 3G-10).
  /// A pause between two keys may ask for the text so far, a request for
  /// another text, which is not the one judged. Then along the top row to its
  /// end-most key, f, and end from it onto the panel's line at its height,
  /// as the engine picks it ([_lineNear]).
  Future<void> _tvGrid() async {
    await move(
      'D',
      _gridKey('a'),
      'Down from the field enters the grid on a (Ruling 3T-8)',
    );
    final controller = _fieldController();
    DateTime? typedAt;
    void heard() {
      if (typedAt == null && controller.text == _typedOnGrid) {
        typedAt = DateTime.now();
      }
    }

    final asked = _tmdbRequests();
    controller.addListener(heard);
    try {
      await press(tester, letterGridPresses(_typedOnGrid));
    } finally {
      controller.removeListener(heard);
    }
    final typed = typedAt;
    expect(
      typed,
      isNotNull,
      reason:
          'the grid types "$_typedOnGrid" into the field, which holds '
          '"${controller.text}"',
    );
    if (DateTime.now().difference(typed!) < kSearchSuggestionDelay) {
      expect(
        findStop(_suggestion(0)),
        findsNothing,
        reason: 'no suggestion shows before 350 ms after the last key',
      );
    }
    final last = _typedOnGrid.substring(_typedOnGrid.length - 1);
    await focusOn(_gridKey(last), "the grid's typing ends on its last key");
    await until(
      () =>
          _state().panel.recents.length == kSearchHistoryTypingLimit &&
          findStop(_recent(kSearchHistoryTypingLimit - 1))
              .evaluate()
              .isNotEmpty &&
          findStop(_recent(kSearchHistoryTypingLimit)).evaluate().isEmpty,
      'the panel to show the four recents that hold "$_typedOnGrid"',
    );
    final recents = _state().panel.recents;
    expect(
      recents.every((recent) => recent.toLowerCase().contains(_typedOnGrid)),
      isTrue,
      reason:
          'while the person types, the panel shows the four recents that '
          'match (kSearchHistoryTypingLimit; Ruling 3G-103(1)): $recents',
    );
    final first = findStop(_suggestion(0));
    DateTime? shownAt;
    await until(
      () {
        if (first.evaluate().isEmpty) return false;
        shownAt ??= DateTime.now();
        return true;
      },
      "TMDB's suggestions for the typed text",
      within: SearchSteps.showBound,
    );
    final multi = [
      for (final request in steps.debugTmdb.requests.skip(asked))
        if (request.path.endsWith('/search/multi') &&
            request.query['query']?.trim().toLowerCase() == _typedOnGrid)
          request,
    ];
    expect(
      multi,
      isNotEmpty,
      reason:
          "the suggestions are TMDB's, asked of its search for the typed "
          'text',
    );
    final waited = multi.first.at.difference(typed);
    expect(
      waited,
      greaterThanOrEqualTo(kSearchSuggestionDelay),
      reason:
          'TMDB is asked 350 ms after the last key, not before (Ruling '
          '3G-10): it was asked ${waited.inMilliseconds} ms after it',
    );
    expect(
      shownAt!.difference(typed),
      greaterThanOrEqualTo(kSearchSuggestionDelay),
      reason: 'the suggestions show 350 ms after the last key, not before',
    );
    final suggestions = _state().panel.suggestions;
    expect(
      suggestions.isNotEmpty &&
          suggestions.every((title) => title.startsWith('Stand-in')),
      isTrue,
      reason:
          "the suggestions show under the recents, each one of TMDB's "
          'stand-in\'s titles, which all start "Stand-in": $suggestions',
    );
    final top = _topEndKey;
    await press(tester, letterGridPath(last, top));
    await focusOn(
      _gridKey(top),
      "along the grid's top row to its end-most key",
    );
    await move(
      'R',
      _lineNear(_gridKey(top), TraversalDirection.right),
      "end from the grid's top row lands on the panel's line at its height "
          '(Ruling 3T-8)',
    );
  }

  /// Step 2, the Keyboard key (Ruling 3T-11): from a panel line, start onto
  /// the grid key at its height ([_gridKeyNear]), and from a key along the
  /// grid to the Keyboard key. OK opens the system keyboard's entry with the
  /// field's text, [typed]; its field takes the query and the search key in
  /// one turn (`typeWithAction`, Ruling 3T-62), and the entry closes, its
  /// answer written into the field and submitted. The results settle
  /// ([_results]), the submit writing one history row, its query's, and
  /// focus is back on the Keyboard key, where the search's own frames leave
  /// it.
  Future<void> _tvKeyboard({required String typed}) async {
    final from = focusedStopId() ?? '';
    if (!from.startsWith('$_grid.')) {
      await move(
        'L',
        _gridKeyNear(from),
        'start from the panel\'s line lands on the grid key at its height, '
            'never the rail (Ruling 3T-8)',
      );
    }
    final at = focusedStopId()!.substring(_grid.length + 1);
    await press(tester, letterGridPath(at, 'keyboard'));
    await focusOn(_gridKey('keyboard'), 'along the grid to the Keyboard key');
    _addsBeforeSubmit = adds.length;
    await press(tester, 'O');
    await until(
      () => _editableFocused(_imeField),
      "the system keyboard's entry, its field focused (Ruling 3T-11)",
    );
    expect(
      _textOf(_imeField),
      typed,
      reason:
          "the Keyboard key asks the field's entry with the field's text "
          '(Ruling 3T-11)',
    );
    await typeWithAction(
      tester,
      findStop(_imeField),
      SearchSteps.query,
      TextInputAction.search,
    );
    await until(
      () => findStop(_imeField).evaluate().isEmpty,
      'the entry to close with the query',
    );
    await _results();
    await focusOn(
      _gridKey('keyboard'),
      "the Keyboard key's answer is written and submitted, and focus comes "
      'back to the key (Ruling 3T-11)',
    );
  }

  /// Step 3, Up to the pills, Down into the chips (Ruling 3T-8): from the
  /// Keyboard key down to Search, under the action row, and end from it into
  /// the results, whose entry is the one chip that offers Retry, the
  /// failing package's (Rulings 3G-108 and 3G-112). Up from that first band
  /// goes to the pills, never the field, and Down from the pill enters the
  /// chips on it again. OK runs its section again, and its stop goes, so
  /// focus moves on to the first card of the first section that stands, no
  /// other chip offering Retry (Ruling 3G-63). The site answers the Retry
  /// with titles ([_retry]), and the section stands again in its own place,
  /// the sixth, after `SearchSteps`' five packages, whose repository was
  /// added first: the first section is still their first's.
  Future<void> _tvRetry() async {
    await move(
      'D',
      _gridKey('submit'),
      'Down from the action row lands on Search, under it',
    );
    await move(
      'R',
      searchChipStop(_failingId),
      "end from the grid with results lands on the chip that offers Retry, "
          "the results' entry (Ruling 3T-8)",
    );
    await _upToPills(
      "Up from the chips, the results' first band, lands on the pills "
      '(Ruling 3T-8)',
    );
    await move(
      'D',
      searchChipStop(_failingId),
      "Down from a pill enters the results on their entry, the chip that "
          'offers Retry (Rulings 3G-108, 3G-112 and 3T-8)',
    );
    await _retry(() => press(tester, 'O'));
    await focusOn(
      _cardStop(_state().shown.first, 0),
      "the chip's Retry runs its section again, and its stop goes: focus "
      'moves on to the first card of the first section that stands '
      '(Ruling 3G-63)',
    );
  }

  /// The sections after the Retry, by the D-pad: Down through them until
  /// focus is on a card of Nuvio's, named "TMDB" in its header
  /// ([_expectNuvioNamed]), and on to the failing section, which stands with
  /// its rail of titles ([_expectRail]), last, as it answered last (plan 3I,
  /// decision 6); then Up to the pills (Ruling 3T-8), and
  /// Down into the first section again. TV-low builds nothing past the list's
  /// view (Task 3G-15b), so focus walks there, as a person's remote does, each
  /// section revealed as it takes focus.
  Future<void> _tvSections() async {
    await _downInto(kNuvioSectionId);
    _expectNuvioNamed();
    expect(
      _state().shown.last.provider.id,
      _failingId,
      reason: 'the section that answered its Retry comes in last',
    );
    await _downInto(_failingId);
    _expectRail(_failingId);
    await _upToPills('Up through the sections reaches the pills (Ruling 3T-8)');
    final first = searchSectionGroup(_state().shown.first.provider.id);
    await press(tester, 'D');
    await until(
      () => _focusedCardOf(first) != null,
      'Down from the pills into the first section, on one of its cards, no '
      'chip offering Retry (Rulings 3G-108 and 3T-8)',
      within: const Duration(seconds: 10),
    );
  }

  /// Right along the first section to its end tile; OK opens its View all,
  /// the section's titles, asking nothing; Back ([_tvPop]) returns to the
  /// tile, and the panel stays shut.
  Future<void> _tvViewAll() async {
    final section = _state().shown.first;
    final end = '${searchSectionGroup(section.provider.id)}.end';
    await _moveUntil(
      'R',
      end,
      section.hits.length + 2,
      "Right along the first section's ${section.hits.length} cards reaches "
          'its end tile',
    );
    final asked = calls.length;
    await press(tester, 'O');
    await _gridShows(section.hits.length);
    await _tvPop('Back from the View all');
    await _gridCloses();
    await focusOn(end, 'Back from the View all returns to the end tile');
    expect(
      calls.length,
      asked,
      reason:
          "View all asks nothing: its page 0 is the section's kept hits "
          '(Ruling 3E-16)',
    );
    _expectPanelShut();
  }

  /// Left from the end tile to the last card; OK held until the remote's
  /// first repeat opens the card's menu, a TV's panel with View details
  /// first; Back ([_tvPop]) closes it, focus back on the card.
  Future<void> _tvMenu() async {
    final section = _state().shown.first;
    final last = _cardStop(section, section.hits.length - 1);
    await move(
      'L',
      last,
      "Left from the end tile reaches the section's last card",
    );
    await hold(
      tester,
      'O',
      repeats: 1,
      initialDelay: const Duration(milliseconds: 400),
    );
    final panel = find.byType(NfTvPanelSurface);
    await until(
      () => opened(panel),
      "the card's menu, a TV's panel, on OK held",
    );
    await focusOn('menu.0', 'the menu opens on its first row');
    _expectViewDetailsFirst(panel, 'OK held on a card opens its menu');
    await _tvPop("Back from the card's menu");
    await until(() => panel.evaluate().isEmpty, 'the menu to close on Back');
    await focusOn(last, 'Back closes the menu, focus back on the card');
  }

  /// Up to the pills, no chip offering Retry once the failing section
  /// answered its Retry (Ruling 3G-108); the provider pill's picker, whose
  /// first of `SearchSteps`' packages narrows the search to it ([_tvNarrow]);
  /// the picker again, open on that provider, whose All providers, one row up,
  /// widens the search. Each pick leaves focus on the pill (plan 3I, decision
  /// 3).
  Future<void> _tvPicker() async {
    await _upToPills(
      'Up from the first section reaches the pills, no chip offering Retry '
      '(Rulings 3G-108 and 3T-8)',
    );
    await _tvNarrow(_pick());
    await _tvOpensPicker();
    await focusOn(
      'search-picker.1',
      'the picker opens on the provider chosen, right under All providers',
    );
    await move('U', 'search-picker.0', 'Up reaches All providers');
    await press(tester, 'O');
    await _allShows();
    await focusOn(_provider, 'focus is back on the provider pill');
  }

  /// OK on the provider pill opens its picker, a TV's panel.
  Future<void> _tvOpensPicker() async {
    await focusOn(_provider, "focus on the provider pill, the pills' one stop");
    final panel = find.byType(NfTvPanelSurface);
    await press(tester, 'O');
    await until(
      () => opened(panel) && findStop('search-picker.0').evaluate().isNotEmpty,
      "the provider picker, a TV's panel",
    );
  }

  /// From focus on the pills with every provider asked, Only one provider by
  /// the D-pad: the provider pill's picker, whose row of [pick] narrows the
  /// search to it. Focus then lands on the pill again.
  Future<void> _tvNarrow(({int row, String id}) pick) async {
    await _tvOpensPicker();
    await focusOn(
      'search-picker.0',
      'the picker opens on All providers, no provider being chosen',
    );
    for (var row = 1; row <= pick.row; row++) {
      await move('D', 'search-picker.$row', 'Down along the picker');
    }
    await press(tester, 'O');
    await _onlyShows(pick.id);
    await focusOn(_provider, 'focus is back on the provider pill');
  }

  /// A tab return (Ruling 3T-8): Down from the pills through three sections,
  /// no chip offering Retry (Ruling 3G-108), and Right along the third; out
  /// by the D-pad ([_tvToRail]), whose way through the grid leaves the
  /// section's first card the last the results column focused, so the card
  /// it remembers; Home, and Search again through the rail. Focus lands on
  /// that card, the results are at the offset they were left at, on TV-low
  /// they build nothing past their view, and nothing was asked (Tasks 3G-15a
  /// and 3G-15b), nor a history row written, from the way out on.
  Future<void> _tvReturn() async {
    await until(() => _pills.contains(focusedStopId()), 'focus on the pills');
    for (final section in _state().shown.take(3)) {
      final group = searchSectionGroup(section.provider.id);
      await press(tester, 'D');
      await until(
        () => _focusedCardOf(group) != null,
        "Down into ${section.provider.id}'s section, on one of its cards "
        '(Rulings 3G-83 and 3G-106)',
        within: const Duration(seconds: 10),
      );
    }
    for (var i = 0; i < 2; i++) {
      final next = _nextCard(focusedStopId()!);
      if (findStop(next).evaluate().isEmpty) break;
      await move('R', next, 'Right along the section');
    }
    // The window for requests and history rows opens before the way out, as
    // 3G's opened before `_tvAway()`, so a way out that asks something or
    // writes a row fails the checks below.
    final rows = await _history();
    final added = adds.length;
    final asked = calls.length;
    final tmdb = _tmdbRequests();
    final card = await _tvToRail();
    final before = await _heldOffset();
    expect(
      before,
      greaterThan(_slack),
      reason: 'three sections down, the results have scrolled',
    );
    await _tvHome();
    await _tvBack();
    await settle(() => focusedStopId() == card, const Duration(seconds: 15));
    line['entry'] = focusedStopId();
    expect(
      focusedStopId(),
      card,
      reason:
          "a TV's return left through the grid with results held lands on "
          'the card the results column remembers, the last it focused: the '
          'first card of the section left (Ruling 3T-8)',
    );
    await dwell(_quiet);
    _expectNoRequest(asked, tmdb);
    final after = await _heldOffset();
    expect(
      (after - before).abs() <= _slack,
      isTrue,
      reason:
          "a tab return keeps the results' offset (Task 3G-15a): $before, "
          'then $after',
    );
    if (_tvLow) _expectNothingPastView('back from Home');
    _expectNoWrite(added, 'a tab return (Task 3G-15a)');
    expect(
      await _history(),
      rows,
      reason: 'a tab return leaves the history as it was (Task 3G-15a)',
    );
  }

  /// Away from Search on a TV by the D-pad, never Back, which clears there
  /// now (Ruling 3T-10; 3G's device fix 2): out to the rail's Search item
  /// ([_tvToRail]), then Home ([_tvHome]).
  Future<void> _tvAway() async {
    await _tvToRail();
    await _tvHome();
  }

  /// Out of Search's content to the rail's Search item by the D-pad (Ruling
  /// 3T-8), from where focus is:
  /// - **from a card:** start along its rail to the section's first card,
  ///   then onto the grid key at its height ([_gridKeyNear]), then along the
  ///   grid's row to its start-most key, and start from it to the rail. That
  ///   first card is the last the results column focused, so the card it
  ///   remembers, which this gives;
  /// - **from a pill:** start along the band to the field's ×, which shows
  ///   while the field holds the query, then the field, and start from it to
  ///   the rail; this gives null.
  ///
  /// From any other stop it fails, naming it.
  Future<String?> _tvToRail() async {
    final from = focusedStopId();
    if (_pills.contains(from)) {
      await move(
        'L',
        _fieldClear,
        "start from the pills goes back along the band to the field's × "
            '(Ruling 3T-8)',
      );
      await move('L', _field, 'start from the × reaches the field');
      await move(
        'L',
        _railSearch,
        'start from the field enters the rail (Ruling 3T-8)',
      );
      return null;
    }
    final dot = from?.lastIndexOf('.') ?? -1;
    final group = dot < 0 ? '' : from!.substring(0, dot);
    final place = dot < 0 ? null : int.tryParse(from!.substring(dot + 1));
    final sections = {
      for (final section in _state().shown)
        searchSectionGroup(section.provider.id),
    };
    if (place == null || !sections.contains(group)) {
      fail(
        'Search is left by the D-pad from a card or a pill, and focus is on '
        '${from ?? 'no stop'}',
      );
    }
    final first = '$group.0';
    await _moveUntil(
      'L',
      first,
      place,
      "start along the section's rail reaches its first card",
    );
    await move(
      'L',
      _gridKeyNear(first),
      'start from a first card lands on the grid key at its height, never '
          'the rail (Ruling 3T-8)',
    );
    await _moveUntil(
      'L',
      _railSearch,
      NfLetterGrid.letterRows.first.length + 1,
      "start along the grid's row reaches its start-most key, and start from "
          'it the rail (Ruling 3T-8)',
    );
    return first;
  }

  /// From the rail's Search item to Home: Down to its Home item and OK; Home
  /// shows, and Search is released with its tab.
  Future<void> _tvHome() async {
    await move('D', 'rail.home', 'Down on the rail reaches Home');
    await press(tester, 'O');
    await until(
      () => find.byType(HomeScreen).evaluate().isNotEmpty && !_onSearch(),
      'Home shown, and Search released with its tab',
    );
  }

  /// Back to Search on a TV, through the rail: focus on its Home item, Back
  /// from Home's page ([_tvPop]) taking it there when it is not, then Up to
  /// Search and OK.
  Future<void> _tvBack() async {
    await dwell(const Duration(seconds: 1));
    if (!onRail()) await _tvPop("Back from Home's page");
    await focusOn('rail.home', "focus on the rail's Home item");
    await move('U', _railSearch, 'Up on the rail reaches Search');
    await press(tester, 'O');
  }

  /// Step 5, Back on the mode rung (Ruling 3T-10), each Back a bare
  /// `handlePopRoute()`, as the host cases send it ([_tvPop]), from where the
  /// drop left the run: "Stand-in" held, Only one provider, and focus on the
  /// field, the new run entered fresh.
  /// 1. Down into the grid on a, along to Backspace, and OK: the field holds
  ///    "Stand-i", which the submitted query, a recent, holds, so the panel
  ///    lies over the held results (Ruling 3T-9), and its suggestions come.
  ///    Back closes it: the field shows the query again, the results come
  ///    back at their offset, focus stays on Backspace, and nothing is asked
  ///    nor written (Rulings 3T-45 and 3T-48);
  /// 2. down to Search, under the action row, and end from it into the one
  ///    provider's grid, on a card: Back clears the search, the field empty and
  ///    no query held, and the idle panel shows its ten recents, the submitted
  ///    query first; focus on the card goes to the field; nothing is asked
  ///    nor written;
  /// 3. the next Back is the shell's, nothing being left to undo: focus goes
  ///    to the rail's Search item, Search still shown.
  Future<void> _tvLadder() async {
    await focusOn(
      _field,
      'the return after a drop enters the new run fresh, on the field '
      '(Ruling 3T-8)',
    );
    await move(
      'D',
      _gridKey('a'),
      'Down from the field enters the grid on a (Ruling 3T-8)',
    );
    await press(tester, letterGridPath('a', 'backspace'));
    await focusOn(_gridKey('backspace'), 'along the grid to Backspace');
    final offset = await _heldOffset();
    final rows = await _history();
    final added = adds.length;
    await press(tester, 'O');
    final edited = SearchSteps.query.substring(0, SearchSteps.query.length - 1);
    await until(
      () => _panelOver() && findStop(_suggestion(0)).evaluate().isNotEmpty,
      'the panel over the held results, the field holding "$edited", with '
      'its suggestions (Ruling 3T-9)',
      within: SearchSteps.showBound,
    );
    expect(
      _fieldController().text,
      edited,
      reason: 'Backspace takes the last character away',
    );
    var asked = calls.length;
    var tmdb = _tmdbRequests();
    await _tvPop('Back with the panel over the held results');
    await until(
      () => !_panelOver() && _list.evaluate().isNotEmpty,
      'Back to close the panel over the held results, and the results to '
      'come back (Ruling 3T-10)',
    );
    expect(
      (_fieldController().text, _state().query),
      (SearchSteps.query, SearchSteps.query),
      reason:
          'Back with the panel over held results gives the field the query '
          'again, and the query is held still (Ruling 3T-10)',
    );
    expect(
      focusedStopId(),
      _gridKey('backspace'),
      reason: 'focus on a key stays where it is (Ruling 3T-10)',
    );
    final back = await _heldOffset();
    expect(
      (back - offset).abs() <= _slack,
      isTrue,
      reason:
          'the results come back as they were, at their offset (Ruling '
          '3T-10): $offset, then $back',
    );
    await dwell(_quiet);
    _expectAskedNothing(asked, tmdb, 'Back closing the panel (Ruling 3T-45)');
    _expectNoWrite(added, 'Back closing the panel (Ruling 3T-10)');

    await press(tester, letterGridPath('backspace', 'submit'));
    await focusOn(_gridKey('submit'), 'down to Search, under the action row');
    await press(tester, 'R');
    await until(
      () => _focusedCardOf(searchOneGroup) != null,
      "end from the letters enters the provider's grid, on a card (Ruling 3T-8)",
      within: const Duration(seconds: 10),
    );
    asked = calls.length;
    tmdb = _tmdbRequests();
    await _tvPop('Back with a query held and focus on a card');
    await until(
      () =>
          _onSearch() &&
          _fieldController().text.isEmpty &&
          _state().query.isEmpty &&
          _state().sections.isEmpty,
      'Back to clear the search: the field, the query and the results '
      '(Ruling 3T-10)',
    );
    await until(
      () =>
          findStop(_recent(kSearchHistoryEmptyFieldLimit - 1))
              .evaluate()
              .isNotEmpty,
      "the idle panel, Search's body with the field empty, with its ten "
      'recents',
    );
    final recents = _state().panel.recents;
    expect(
      recents.length == kSearchHistoryEmptyFieldLimit &&
          recents.first == SearchSteps.query,
      isTrue,
      reason:
          'the idle panel shows its ten recents, the submitted query first '
          '(Task 3G-7): $recents',
    );
    await focusOn(
      _field,
      'Back clears, and focus on the card, which goes with the results, '
      'moves to the field (Ruling 3T-10)',
    );
    await dwell(_quiet);
    _expectAskedNothing(asked, tmdb, 'a clear by Back (Ruling 3T-22)');
    _expectNoWrite(added, 'a clear by Back (Ruling 3T-10)');
    expect(
      await _history(),
      rows,
      reason: 'a clear by Back leaves the history as it was (Ruling 3T-10)',
    );

    await _tvPop('Back with nothing to undo');
    await focusOn(
      _railSearch,
      "with nothing to undo, Back is the shell's: focus to the rail's Search "
      'item (Ruling 3T-10)',
    );
    expect(
      _onSearch(),
      isTrue,
      reason: "the shell's Back from Search's content leaves Search shown",
    );
  }

  /// Step 6, "Clear recent searches" (Ruling 3T-9), from focus on the rail's
  /// Search item, where the ladder left it: Right back to the field, the
  /// stop focus came from; Down into the grid on a, along the top row to its
  /// end-most key, end onto the panel's line at its height ([_lineNear]),
  /// and Down along the recents to the row that ends them. OK asks first:
  /// the confirm opens on Cancel (R3-58), and OK on it keeps the recents,
  /// focus back on the row. OK again, Right to the confirm's Clear and OK:
  /// the recents are gone, and focus is on the pills once the confirm has
  /// handed it back, three frames on (Ruling 3T-44), waited for, never
  /// counted.
  Future<void> _tvClear() async {
    await move(
      'R',
      _field,
      'Right from the rail returns to the field, the stop focus came from',
    );
    await move(
      'D',
      _gridKey('a'),
      'Down from the field enters the grid on a (Ruling 3T-8)',
    );
    final top = _topEndKey;
    await press(tester, letterGridPath('a', top));
    await focusOn(
      _gridKey(top),
      "along the grid's top row to its end-most key",
    );
    await move(
      'R',
      _lineNear(_gridKey(top), TraversalDirection.right),
      "end from the grid's top row lands on the panel's line at its height "
          '(Ruling 3T-8)',
    );
    await _moveUntil(
      'D',
      _clear,
      kSearchHistoryEmptyFieldLimit + 1,
      'Down along the recents reaches "Clear recent searches", the row that '
          'ends them (Ruling 3T-9)',
    );
    final dialog = find.byType(NfDialogSurface);
    await press(tester, 'O');
    await _confirmShows(dialog);
    await focusOn(
      'confirm.cancel',
      'the confirm opens on Cancel: Clear removes the recents for good '
          '(R3-58)',
    );
    await press(tester, 'O');
    await until(
      () => dialog.evaluate().isEmpty && focusedStopId() == _clear,
      'Cancel to close the confirm and leave focus on the row (Ruling 3T-9)',
    );
    expect(
      _state().panel.recents,
      hasLength(kSearchHistoryEmptyFieldLimit),
      reason: 'Cancel clears nothing: the panel keeps its ten recents',
    );
    await press(tester, 'O');
    await _confirmShows(dialog);
    await focusOn('confirm.cancel', 'the confirm opens on Cancel again');
    await move('R', 'confirm.ok', "Right reaches the confirm's Clear");
    await press(tester, 'O');
    await until(
      () =>
          dialog.evaluate().isEmpty &&
          _onSearch() &&
          _state().panel.recents.isEmpty,
      "the recents cleared at the confirm's Clear",
    );
    await until(
      () => _pills.contains(focusedStopId()),
      'a confirmed Clear puts focus on the pills once the confirm has handed '
      'it back (Ruling 3T-44)',
    );
  }

  /// Step 7, the real Back (the header's "The real Back"), alone, built with
  /// the define: from the field, Down into the grid and along to the
  /// Keyboard key, whose entry takes "Stand-in" and submits it
  /// ([_tvKeyboard]); down to Search, end from it onto the failing chip, the
  /// results' entry, and Down into the first section, on a card. With its
  /// counts listening ([_BackCounts]), it prints `real_back=ready`; waits for
  /// the round's first Back to clear the search, then for its second to put
  /// focus on the rail, each wait failing the suite at 120 s, and focus held
  /// 2 s more where each Back put it before the line prints (Ruling 3T-35,
  /// N13). The counts' listeners are removed as it ends, pass or fail.
  Future<void> _tvRealBack() async {
    await move(
      'D',
      _gridKey('a'),
      'Down from the field enters the grid on a (Ruling 3T-8)',
    );
    await _tvKeyboard(typed: '');
    await move(
      'D',
      _gridKey('submit'),
      'Down from the action row lands on Search, under it',
    );
    await move(
      'R',
      searchChipStop(_failingId),
      "end from the grid with results lands on the chip that offers Retry, "
          "the results' entry (Ruling 3T-8)",
    );
    await _downInto(_state().shown.first.provider.id);
    final counts = _BackCounts()..attach();
    try {
      await _realBackLine('ready', counts);
      await until(
        () =>
            _onSearch() &&
            _fieldController().text.isEmpty &&
            _state().query.isEmpty &&
            _state().sections.isEmpty,
        "the round's first Back, a real key, to clear the search: the field, "
        'the query and the results (Ruling 3T-10)',
        within: _realBackWait,
      );
      await dwell(_realBackCheck);
      expect(
        focusedStopId(),
        _field,
        reason:
            'one real Back clears the search and leaves focus on the field: '
            "a press that also went on to the shell's Back would have put it "
            'on the rail (Rulings 3T-10 and 3T-19)',
      );
      await _realBackLine('cleared', counts);
      await until(
        () => focusedStopId() == _railSearch,
        "the round's second Back to put focus on the rail's Search item, "
        'nothing being left to undo (Ruling 3T-10)',
        within: _realBackWait,
      );
      await dwell(_realBackCheck);
      expect(
        focusedStopId(),
        _railSearch,
        reason:
            'focus stays on the rail once the second Back put it there: a '
            'late up would move it on (Ruling 3T-35, N13)',
      );
      await _realBackLine('rail', counts);
    } finally {
      counts.detach();
    }
  }

  /// Prints the real Back's line at [stage], where focus is and [counts] so
  /// far, as the header shows it; then holds about 3 s, so the round's
  /// screenshot shows the screen the line found:
  ///
  /// ```
  /// SEARCH-SCREEN real_back=<stage> focus=<stop> started=<n> keys=<n> up_cancelled=<n>
  /// ```
  Future<void> _realBackLine(String stage, _BackCounts counts) async {
    final figures = <String, Object?>{
      'real_back': stage,
      'focus': focusedStopId(),
      'started': counts.started,
      'keys': counts.keys,
      'up_cancelled': counts.upCancelled,
    };
    print('SEARCH-SCREEN ${_lineOf(figures)}');
    await dwell(_realBackHold);
  }

  /// Back on a TV as the host cases send it (Ruling 3T-19): a bare
  /// `handlePopRoute()`, never the `goBack` key, which no widget takes; then
  /// a frame. The app takes it, as [why] says: the suite never sends Back
  /// where nothing would, as on the default tab's rail, where the system
  /// would close the app.
  Future<void> _tvPop(String why) async {
    expect(
      await tester.binding.handlePopRoute(),
      isTrue,
      reason: '$why: the app takes Back',
    );
    await tester.pump();
  }

  // -- A phone and a tablet ---------------------------------------------------

  /// A phone's and a tablet's steps, by touch.
  Future<void> _touch() async {
    await _suggestions();
    await _submit();
    await _results();
    await _retry(() => _hit(searchChipStop(_failingId)));
    await _pointerSections();
    if (_target == _Target.phone) {
      await _phonePanel();
    } else {
      await _tabletFlyout();
    }
    await _pointerPicker();
    if (_target == _Target.phone) {
      await _pointerViewAll();
    } else {
      await _tabletViewAll();
    }
    await _touchMenu();
    await _pointerReturn();
    await _drop();
    await _pointerClear();
  }

  /// On a phone, the panel in place of the body, and the keyboard over the
  /// pill (Ruling 3G-26), then Back under touch (Ruling 3G-104).
  ///
  /// A tap in the field after a query opens the panel in the results' place,
  /// the results kept offstage, and brings up the keyboard, which covers the
  /// bottom pill: the pill stays where it was (`app_shell.dart`'s keyboard).
  /// Then Back, the system's (`handlePopRoute`), with the highlight mode
  /// touch: the panel closes, the field lets go, and the keyboard goes, the
  /// view's bottom inset back to 0 (Rulings 3G-98(1) and 3G-99).
  Future<void> _phonePanel() async {
    final pill = findStop('nav.home');
    final before = tester.getRect(pill);
    final panel = find.byType(SearchPanel);
    await _hit(_field);
    await until(
      () =>
          panel.evaluate().isNotEmpty &&
          _list.evaluate().isEmpty &&
          _editableFocused(_field),
      "a tap in the field after a query opens the panel in the results' "
      'place, the field focused',
    );
    expect(
      find.byKey(_listKey, skipOffstage: false),
      findsOneWidget,
      reason:
          'under the panel the results stay built, offstage (Ruling 3G-66(2))',
    );
    final view = tester.view;
    await until(
      () => view.viewInsets.bottom > 0,
      "the on-screen keyboard to rise at the tap, the view's bottom inset "
      'above 0: with a hardware keyboard attached, Android shows none unless '
      'its "Use on-screen keyboard" setting is on',
      within: const Duration(seconds: 10),
    );
    final inset = await _heldInset();
    final after = tester.getRect(pill);
    expect(
      (after.bottom - before.bottom).abs() <= _slack,
      isTrue,
      reason:
          'the keyboard covers the bottom pill, which stays where it was '
          "(app_shell.dart's keyboard): $before, then $after",
    );
    final keyboardTop =
        (view.physicalSize.height - inset) / view.devicePixelRatio;
    expect(
      keyboardTop <= after.top + _slack,
      isTrue,
      reason:
          'the keyboard lies over the bottom pill: its top at $keyboardTop, '
          'the pill $after',
    );
    expect(
      FocusManager.instance.highlightMode,
      FocusHighlightMode.touch,
      reason:
          'the person uses touch, so Back lets go of the field (Ruling 3G-99)',
    );
    expect(
      await tester.binding.handlePopRoute(),
      isTrue,
      reason: "Back is the app's: the panel takes it (Ruling 3G-66(4))",
    );
    await tester.pump();
    await until(
      () => panel.evaluate().isEmpty && _list.evaluate().isNotEmpty,
      'the panel to close on Back, the results shown again',
    );
    expect(
      _editableFocused(_field),
      isFalse,
      reason:
          'Back under touch lets go of the field (Rulings 3G-98(1) and 3G-99)',
    );
    await until(
      () => view.viewInsets.bottom == 0,
      "the keyboard to go with Back, the view's bottom inset back to 0 "
      '(Ruling 3G-104)',
      within: const Duration(seconds: 10),
    );
  }

  /// On a tablet, the panel as the flyout over the results; Back under touch
  /// closes it, and the field lets go (Rulings 3G-98(1) and 3G-99).
  Future<void> _tabletFlyout() async {
    final flyout = find.byType(SearchPanelFlyout);
    await _hit(_field);
    await until(
      () => flyout.evaluate().isNotEmpty && _editableFocused(_field),
      'a tap in the field after a query opens the panel as the flyout over '
      'the results, the field focused',
    );
    expect(
      _list,
      findsOneWidget,
      reason: 'under the flyout the results still show (Ruling 3G-66)',
    );
    expect(
      FocusManager.instance.highlightMode,
      FocusHighlightMode.touch,
      reason:
          'the person uses touch, so Back lets go of the field (Ruling 3G-99)',
    );
    expect(
      await tester.binding.handlePopRoute(),
      isTrue,
      reason: "Back is the app's: the flyout takes it (Ruling 3G-66(4))",
    );
    await tester.pump();
    await until(() => flyout.evaluate().isEmpty, 'the flyout to close on Back');
    await until(
      () => !_editableFocused(_field),
      'the field to let go at Back under touch (Rulings 3G-98(1) and 3G-99)',
    );
  }

  /// On a tablet, Ruling 3G-98(4) as touch meets it (Ruling 3G-126), as the
  /// host case runs it on the tablet preset (`search_panel_test.dart`'s
  /// "after Esc, the field keeps focus, and a route that closes hands it back
  /// without the flyout"):
  /// 1. a tap in the field, the flyout showing over the results;
  /// 2. Esc, a key event: the flyout shuts, and focus stays in the field
  ///    (Ruling 3G-98(2));
  /// 3. a touch on the first section's heading: the field keeps its
  ///    focus at the press, a touch outside a field letting go of nothing off
  ///    a desktop, and the grid page opens, asking nothing;
  /// 4. Back closes the page: focus is handed back to the field, and the
  ///    flyout stays shut (Ruling 3G-98(4));
  /// 5. a tap in the focused field opens the flyout (Ruling 3G-96).
  ///
  /// Then Back under touch closes it, and the field lets go (Rulings 3G-98(1)
  /// and 3G-99). A Mac can't meet step 3: a click outside a focused field
  /// lets go of it there ([_macosViewAll]).
  Future<void> _tabletViewAll() async {
    final flyout = find.byType(SearchPanelFlyout);
    await _hit(_field);
    await until(
      () => flyout.evaluate().isNotEmpty && _editableFocused(_field),
      'a tap in the field opens the flyout over the results, the field '
      'focused',
    );
    await _key(LogicalKeyboardKey.escape, PhysicalKeyboardKey.escape);
    await until(() => flyout.evaluate().isEmpty, 'the flyout to close on Esc');
    expect(
      _editableFocused(_field),
      isTrue,
      reason: 'Esc keeps focus in the field (Ruling 3G-98(2))',
    );

    final section = _state().shown.first;
    final heading = findStop(
      '${searchSectionGroup(section.provider.id)}.viewAll',
    );
    await _reveal(heading, "the first section's heading");
    final asked = calls.length;
    // Read at the press, before the tap opens the page: the touch is let go
    // of whatever it finds.
    final touch = await tester.startGesture(tester.getCenter(heading));
    final bool kept;
    try {
      await tester.pump();
      kept = _editableFocused(_field);
    } finally {
      await touch.up();
    }
    await tester.pump();
    expect(
      kept,
      isTrue,
      reason:
          'a touch on the heading, the flyout shut, leaves the field its focus: '
          'off a desktop a touch outside a field lets go of nothing (Ruling '
          '3G-126)',
    );
    await _gridShows(section.hits.length);
    await _back();
    await _gridCloses();
    await until(
      () => _editableFocused(_field),
      'the closing grid page to hand focus back to the field (Ruling 3G-98(4))',
    );
    await dwell(const Duration(seconds: 1));
    expect(
      calls.length,
      asked,
      reason:
          "View all asks nothing: its page 0 is the section's kept hits "
          '(Ruling 3E-16)',
    );
    expect(
      flyout,
      findsNothing,
      reason:
          'the closing grid page hands focus back to the field and opens '
          'nothing: the flyout stays shut (Ruling 3G-98(4))',
    );
    _expectPanelShut();
    expect(
      _editableFocused(_field),
      isTrue,
      reason: 'focus stays in the field the page handed it back to',
    );

    await _hit(_field);
    await until(
      () => flyout.evaluate().isNotEmpty && _editableFocused(_field),
      'a tap in the focused field, after the hand-back, to open the flyout '
      '(Ruling 3G-96)',
    );
    await _back();
    await until(() => flyout.evaluate().isEmpty, 'the flyout to close on Back');
    await until(
      () => !_editableFocused(_field),
      'the field to let go at Back under touch (Rulings 3G-98(1) and 3G-99)',
    );
  }

  /// A long press on the first section's first card, held as long as the
  /// person's own Touch and hold delay asks (`InputModality.longPressTimeout`,
  /// Android's setting) and 300 ms more, through `holdTouch`, which passes a
  /// device's pointer events on while it holds (Ruling 3H-51): the card's
  /// menu, a sheet on a phone and a popover on a tablet, View details first.
  /// Back closes it.
  Future<void> _touchMenu() async {
    final card = findStop(_cardStop(_state().shown.first, 0));
    await _reveal(card, "the first section's first card");
    await holdTouch(
      tester,
      card,
      hold:
          InputModality.of(tester.element(card)).longPressTimeout +
          const Duration(milliseconds: 300),
    );
    final surface = find.byType(
      _target == _Target.phone ? NfSheetSurface : NfPopoverSurface,
    );
    await until(() => opened(surface), "the card's menu, on a long press");
    _expectViewDetailsFirst(surface, 'a long press on a card opens its menu');
    await _back();
    await until(() => surface.evaluate().isEmpty, 'the menu to close on Back');
  }

  // -- macOS ------------------------------------------------------------------

  /// macOS's steps, by the pointer and keys: View all straight after the
  /// flyout, while Esc has left focus in the field (Task 3G-17's review, M4).
  Future<void> _macos() async {
    await _suggestions();
    await _submit();
    await _results();
    await _retry(() => _hit(searchChipStop(_failingId)));
    await _pointerSections();
    await _macosFlyout();
    await _macosViewAll();
    await _pointerPicker();
    await _macosMenu();
    await _pointerReturn();
    await _drop();
    await _pointerClear();
  }

  /// A click in the field after a query opens the panel as the flyout over
  /// the results; Esc closes it, and focus stays in the field (Ruling
  /// 3G-98(2)).
  Future<void> _macosFlyout() async {
    final flyout = find.byType(SearchPanelFlyout);
    await _hit(_field);
    await until(
      () => flyout.evaluate().isNotEmpty && _editableFocused(_field),
      'a click in the field after a query opens the panel as the flyout over '
      'the results, the field focused',
    );
    await macEsc();
    await until(() => flyout.evaluate().isEmpty, 'the flyout to close on Esc');
    expect(
      _editableFocused(_field),
      isTrue,
      reason: 'Esc keeps focus in the field (Ruling 3G-98(2))',
    );
  }

  /// Straight after the flyout, Rulings 3G-96 and 3G-98(4) as a Mac meets
  /// them (Task 3G-17's review, M4):
  /// 1. Esc has left focus in the field, the flyout shut, and a click in the
  ///    field so focused opens the flyout again (Ruling 3G-96); Esc closes
  ///    it, focus kept;
  /// 2. View all by a click: its grid page, the section's titles, asking
  ///    nothing; Esc closes it, and Search shows again with the flyout shut,
  ///    whatever focus the closing page hands back opening nothing (Ruling
  ///    3G-98(4));
  /// 3. a click in the field opens the flyout, and Esc closes it, focus kept.
  ///
  /// On a Mac, a click outside a focused field lets go of it
  /// (`EditableTextTapOutsideIntent`'s default on a desktop, which the
  /// screen keeps: "a desktop lets go of it only where the platform does, at
  /// a click outside"). So the click on View all takes focus from the field
  /// before the grid page opens, and the page hands none back to it as it
  /// closes. Ruling 3G-96's click comes first, while Esc's focus holds, and
  /// step 2 asks only that the flyout stay shut.
  Future<void> _macosViewAll() async {
    final flyout = find.byType(SearchPanelFlyout);
    expect(
      _editableFocused(_field) && flyout.evaluate().isEmpty,
      isTrue,
      reason:
          'Esc closed the flyout and left focus in the field (Ruling '
          '3G-98(2))',
    );
    await _hit(_field);
    await until(
      () => flyout.evaluate().isNotEmpty && _editableFocused(_field),
      'a click in the focused field, after Esc, to open the flyout again '
      '(Ruling 3G-96)',
    );
    await macEsc();
    await until(() => flyout.evaluate().isEmpty, 'the flyout to close on Esc');
    expect(
      _editableFocused(_field),
      isTrue,
      reason: 'Esc keeps focus in the field (Ruling 3G-98(2))',
    );

    final section = _state().shown.first;
    final asked = calls.length;
    await _hit('${searchSectionGroup(section.provider.id)}.viewAll');
    await _gridShows(section.hits.length);
    await _back();
    await _gridCloses();
    await dwell(const Duration(seconds: 1));
    expect(
      calls.length,
      asked,
      reason:
          "View all asks nothing: its page 0 is the section's kept hits "
          '(Ruling 3E-16)',
    );
    expect(
      flyout,
      findsNothing,
      reason:
          'the closing grid page hands focus back and opens nothing: the '
          'flyout stays shut (Ruling 3G-98(4))',
    );
    _expectPanelShut();

    await _hit(_field);
    await until(
      () => flyout.evaluate().isNotEmpty && _editableFocused(_field),
      'a click in the field to open the flyout',
    );
    await macEsc();
    await until(() => flyout.evaluate().isEmpty, 'the flyout to close on Esc');
    expect(
      _editableFocused(_field),
      isTrue,
      reason: 'Esc keeps focus in the field (Ruling 3G-98(2))',
    );
  }

  /// A right click on the first section's first card opens its menu at the
  /// pointer, a popover with a corner there and View details first; Esc
  /// closes it.
  Future<void> _macosMenu() async {
    final card = findStop(_cardStop(_state().shown.first, 0));
    await _reveal(card, "the first section's first card");
    final at = tester.getCenter(card);
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    try {
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(at);
      await mouse.down(at);
      await mouse.up();
      final menu = find.byType(NfPopoverSurface);
      await until(() => opened(menu), "the card's menu, on a right click");
      final box = tester.getRect(menu);
      expect(
        cornerGap(box, at),
        lessThan(2),
        reason:
            "a right click opens the card's menu at the pointer, a corner of "
            'it there (showNfPopover): the pointer at $at, the menu $box',
      );
      _expectViewDetailsFirst(menu, 'a right click on a card opens its menu');
      await macEsc();
      await until(() => menu.evaluate().isEmpty, 'the menu to close on Esc');
    } finally {
      await mouse.removePointer();
    }
  }

  // -- Shared steps -----------------------------------------------------------

  /// Suggestions, 350 ms after the last key (Ruling 3G-10): a tap or a click
  /// in the field, then "Stand" typed. The panel shows the four recents that
  /// hold it (`kSearchHistoryTypingLimit`), and then TMDB's suggestions,
  /// which come from a request TMDB's stand-in received no sooner than 350 ms
  /// after the text changed. On macOS, Down from the field then enters the
  /// panel on its first recent (Ruling 3G-95).
  Future<void> _suggestions() async {
    await _hit(_field);
    await until(() => _editableFocused(_field), 'the field to take focus');
    final controller = _fieldController();
    DateTime? typedAt;
    void heard() {
      if (typedAt == null && controller.text == SearchSteps.typed) {
        typedAt = DateTime.now();
      }
    }

    final asked = _tmdbRequests();
    controller.addListener(heard);
    try {
      await typeInto(tester, findStop(_field), SearchSteps.typed);
    } finally {
      controller.removeListener(heard);
    }
    final typed = typedAt;
    expect(typed, isNotNull, reason: 'the field takes the typed text');
    if (DateTime.now().difference(typed!) < kSearchSuggestionDelay) {
      expect(
        findStop(_suggestion(0)),
        findsNothing,
        reason: 'no suggestion shows before 350 ms after the last key',
      );
    }
    final first = findStop(_suggestion(0));
    DateTime? shownAt;
    await until(
      () {
        if (first.evaluate().isEmpty) return false;
        shownAt ??= DateTime.now();
        return true;
      },
      "TMDB's suggestions for the typed text",
      within: SearchSteps.showBound,
    );
    final multi = [
      for (final request in steps.debugTmdb.requests.skip(asked))
        if (request.path.endsWith('/search/multi')) request,
    ];
    expect(
      multi,
      isNotEmpty,
      reason: "the suggestions are TMDB's, asked of its search",
    );
    final waited = multi.first.at.difference(typed);
    expect(
      waited,
      greaterThanOrEqualTo(kSearchSuggestionDelay),
      reason:
          'TMDB is asked 350 ms after the last key, not before (Ruling '
          '3G-10): it was asked ${waited.inMilliseconds} ms after it',
    );
    expect(
      shownAt!.difference(typed),
      greaterThanOrEqualTo(kSearchSuggestionDelay),
      reason: 'the suggestions show 350 ms after the last key, not before',
    );
    final panel = _state().panel;
    final lower = SearchSteps.typed.toLowerCase();
    expect(
      panel.recents,
      hasLength(kSearchHistoryTypingLimit),
      reason:
          'while the person types, the panel shows the four recents that '
          'match (kSearchHistoryTypingLimit; Ruling 3G-103(1)): '
          '${panel.recents}',
    );
    expect(
      panel.recents.every((recent) => recent.toLowerCase().contains(lower)),
      isTrue,
      reason: 'each recent shown holds the typed text: ${panel.recents}',
    );
    expect(
      findStop(_recent(kSearchHistoryTypingLimit - 1)),
      findsOneWidget,
      reason: 'the four recents show',
    );
    expect(
      findStop(_recent(kSearchHistoryTypingLimit)),
      findsNothing,
      reason: 'no fifth recent shows while the person types',
    );
    expect(
      panel.suggestions,
      isNotEmpty,
      reason: 'the suggestions show under the recents',
    );
    expect(
      panel.suggestions.every((title) => title.startsWith('Stand-in')),
      isTrue,
      reason:
          "each suggestion is one of TMDB's stand-in's titles, which all "
          'start "Stand-in": ${panel.suggestions}',
    );
    if (_target == _Target.macos) {
      await _key(LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown);
      await focusOn(
        _recent(0),
        'Down from the field enters the panel on its first recent, never '
        'Clear (Ruling 3G-95)',
      );
    }
  }

  /// The query typed into the field, focused again by a tap or a click when
  /// it is not, and submitted as the keyboard's search key, or macOS's Enter,
  /// submits it (`TextInputAction.search`).
  Future<void> _submit() async {
    _addsBeforeSubmit = adds.length;
    if (!_editableFocused(_field)) {
      await _hit(_field);
      await until(() => _editableFocused(_field), 'the field to take focus');
    }
    await typeInto(tester, findStop(_field), SearchSteps.query);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
  }

  /// The query settled with its list built: done, its eight sections in scope,
  /// the failing package's failed and collapsed to its chip, "failed · Retry",
  /// with no rail of its own; seven sections standing with hits, Nuvio's,
  /// TMDB's, among them; eight chips; and the summary, "8 providers · 7
  /// answered · 1 failed" (Rulings 3G-15, 3G-16 and SRCH-11). The submit's row
  /// heads the history ([_expectHistoryHead]), the one write of it the submit
  /// made ([_expectSubmitWrote]).
  Future<void> _results() async {
    await until(
      () => _list.evaluate().isNotEmpty && _settledOn(SearchSteps.query),
      'the search for "${SearchSteps.query}" to settle with its list built',
      within: SearchSteps.showBound,
    );
    final state = _state();
    final shown = {for (final section in state.shown) section.provider.id};
    line['sections'] = state.shown.length;
    line['collapsed'] = [
      for (final section in state.sections)
        if (section.status == SearchSectionStatus.failed &&
            !shown.contains(section.provider.id))
          section,
    ].length;
    line['chips'] = _chips.evaluate().length;
    final nuvio = state.sectionOf(kNuvioSectionId);
    line['nuvio'] = nuvio?.hits.length;
    expect(
      state.phase,
      SearchPhase.done,
      reason: 'a search with results settles done, a failed section among them',
    );
    expect(
      state.sections,
      hasLength(_sections),
      reason:
          "every entry has its section in scope: SearchSteps' seven and the "
          "failing package's",
    );
    expect(
      state.sectionOf(_failingId)?.status,
      SearchSectionStatus.failed,
      reason: "the failing package's search fails, its site answering 503",
    );
    expect(
      line['sections'],
      _standing,
      reason: "every section but the failing package's stands with hits",
    );
    expect(
      shown.contains(_failingId),
      isFalse,
      reason: 'a failed section stands not: it collapses to its chip',
    );
    expect(
      state.shown.every(
        (section) =>
            section.status == SearchSectionStatus.results &&
            section.hits.isNotEmpty,
      ),
      isTrue,
      reason: 'each section that stands has results',
    );
    expect(line['collapsed'], 1, reason: 'one section collapses to its chip');
    expect(
      nuvio != null &&
          nuvio.hits.isNotEmpty &&
          nuvio.hits.every((hit) => hit.title.startsWith('Stand-in')),
      isTrue,
      reason:
          "Nuvio's section is TMDB's search, the stand-in's titles, which all "
          'start "Stand-in" (Ruling 3G-5)',
    );
    expect(
      line['chips'],
      _sections,
      reason: 'the chips band holds a chip for each section in scope',
    );
    _expectRetryChip();
    expect(
      _railOf(_failingId),
      findsNothing,
      reason:
          'a failed section has no rail: its chip carries it (Ruling 3G-16)',
    );
    expect(
      find.text(_statusOf(_sections, failed: 1)),
      findsOneWidget,
      reason:
          'the summary counts the providers and those that answered, the '
          'failed one not among them (SRCH-11)',
    );
    await _expectHistoryHead();
    _expectSubmitWrote();
  }

  /// A chip's Retry, by [act] (lens B's M3): the failing package's site,
  /// which failed the submit's ask, is asked again and answers with titles.
  /// It runs that section alone, one call of Search's sources, its own, and
  /// writes no history row. The section, collapsed to its chip before
  /// ([_results]), stands again with its hits; every chip is answered, none
  /// offering Retry; and the band and the summary are kept at their slots in
  /// the list, the summary counting all eight answered.
  Future<void> _retry(Future<void> Function() act) async {
    final searched = failing.searches;
    final asked = calls.length;
    final own = _callsOf(_failingId);
    final rows = await _history();
    final added = adds.length;
    final band = _slotOf(_band);
    final summary = _slotOf(_summary(failed: 1));
    await act();
    await until(
      () => failing.searches > searched,
      "the failing package's site asked again by its chip's Retry",
    );
    await until(
      () =>
          _onSearch() &&
          _state().settled &&
          _state().sectionOf(_failingId)?.status == SearchSectionStatus.results,
      'the failing section to answer its Retry with titles',
      within: SearchSteps.showBound,
    );
    final state = _state();
    expect(
      calls.length - asked,
      1,
      reason:
          "a chip's Retry runs its own section alone: one call of Search's "
          'sources, ${calls.sublist(asked)}',
    );
    expect(
      _callsOf(_failingId) - own,
      1,
      reason: "the Retry's call is the failing package's own",
    );
    expect(
      state.sectionOf(_failingId)?.hits.length,
      SearchSteps.searchItems,
      reason:
          "the failing package's site answers the Retry with its "
          '${SearchSteps.searchItems} titles',
    );
    expect(
      [for (final section in state.shown) section.provider.id],
      contains(_failingId),
      reason: 'the section stands again with its hits',
    );
    expect(
      state.shown,
      hasLength(_sections),
      reason: 'every section in scope stands now, the failing one again',
    );
    final chips = tester.widgetList<NfStatusChip>(_chips).toList();
    expect(
      chips,
      hasLength(_sections),
      reason: 'the band keeps a chip for each section in scope',
    );
    expect(
      chips.every((chip) => chip.kind == NfStatusChipKind.answered),
      isTrue,
      reason:
          "every chip is answered, the failing section's among them: "
          '${[for (final chip in chips) chip.value]}',
    );
    expect(
      chips.where((chip) => chip.value?.contains(_l10n.retry) ?? false),
      isEmpty,
      reason: 'no chip offers Retry once its section answers',
    );
    final bandNow = _slotOf(_band);
    expect(
      (bandNow - band).abs() <= _slack,
      isTrue,
      reason: 'the band is kept at its slot in the list: $band, then $bandNow',
    );
    expect(
      _summary(),
      findsOneWidget,
      reason:
          'the summary counts the eight providers, every one answered now '
          '(SRCH-11)',
    );
    final summaryNow = _slotOf(_summary());
    expect(
      (summaryNow - summary).abs() <= _slack,
      isTrue,
      reason:
          'the summary is kept at its slot in the list: $summary, then '
          '$summaryNow',
    );
    await dwell(_quiet);
    _expectNoWrite(added, "a chip's Retry (Task 3G-7)");
    expect(
      await _history(),
      rows,
      reason: "a chip's Retry leaves the history as it was (Task 3G-7)",
    );
  }

  /// The sections after the Retry, by the pointer or a touch: the results
  /// scrolled down until Nuvio's rail is built, named "TMDB" in its header
  /// ([_expectNuvioNamed]), then on until the failing section's is, last, with
  /// its titles ([_expectRail]); then back at their top, where the
  /// steps after find what they reach. The list builds a section only near
  /// its view ([_scrollUntilBuilt]).
  Future<void> _pointerSections() async {
    await _scrollUntilBuilt(_railOf(kNuvioSectionId), "Nuvio's rail");
    _expectNuvioNamed();
    await _scrollUntilBuilt(_railOf(_failingId), "the failing section's rail");
    _expectRail(_failingId);
    final position = _position();
    position.jumpTo(position.minScrollExtent);
    await tester.pump();
    expect(
      await _heldOffset(),
      lessThanOrEqualTo(_slack),
      reason: 'the results back at their top',
    );
  }

  /// Only one provider through the pointer or a touch: the provider pill's
  /// picker, its first of `SearchSteps`' packages; then the picker's All
  /// providers.
  Future<void> _pointerPicker() async {
    await _pointerNarrow(_pick());
    await _hit(_provider);
    await _hit('search-picker.0');
    await _allShows();
  }

  /// Only one provider through the pointer or a touch: the provider pill, and
  /// its picker's row of [pick].
  Future<void> _pointerNarrow(({int row, String id}) pick) async {
    await _hit(_provider);
    await _hit('search-picker.${pick.row}');
    await _onlyShows(pick.id);
  }

  /// View all by the first section's heading: its grid page, the section's
  /// titles, asking nothing; Back closes it, and the panel stays shut (Ruling
  /// 3G-98(4)).
  Future<void> _pointerViewAll() async {
    final section = _state().shown.first;
    final asked = calls.length;
    await _hit('${searchSectionGroup(section.provider.id)}.viewAll');
    await _gridShows(section.hits.length);
    await _back();
    await _gridCloses();
    await dwell(const Duration(seconds: 1));
    expect(
      calls.length,
      asked,
      reason:
          "View all asks nothing: its page 0 is the section's kept hits "
          '(Ruling 3E-16)',
    );
    _expectPanelShut();
  }

  /// A tab return by the pointer or a touch: the results scrolled down, by
  /// a drag or, on macOS, the wheel; Home in the pill, then Search. The
  /// results are built again from the kept sections at their offset, nothing
  /// was asked, and no history row was written (Task 3G-15a).
  Future<void> _pointerReturn() async {
    if (_target == _Target.macos) {
      await wheel(tester.getCenter(_list), 300);
    } else {
      await tester.drag(_list, const Offset(0, -300));
      await tester.pump();
    }
    final before = await _heldOffset();
    expect(
      before,
      greaterThan(_slack),
      reason: 'the results have scrolled down before the tab away',
    );
    final rows = await _history();
    final added = adds.length;
    final asked = calls.length;
    final tmdb = _tmdbRequests();
    await _pointerAway();
    await _hit('nav.search');
    await until(
      () => _onSearch() && _list.evaluate().isNotEmpty,
      'Search shown again, its results built from the kept sections',
    );
    await dwell(_quiet);
    _expectNoRequest(asked, tmdb);
    final after = await _heldOffset();
    expect(
      (after - before).abs() <= _slack,
      isTrue,
      reason:
          "a tab return keeps the results' offset (Task 3G-15a): $before, "
          'then $after',
    );
    _expectNoWrite(added, 'a tab return (Task 3G-15a)');
    expect(
      await _history(),
      rows,
      reason: 'a tab return leaves the history as it was (Task 3G-15a)',
    );
  }

  /// Away from Search by the pill: Home; Home shows, and Search is released
  /// with its tab.
  Future<void> _pointerAway() async {
    await _hit('nav.home');
    await until(
      () =>
          find.byType(HomeScreen).evaluate().isNotEmpty &&
          find.byType(SearchScreen).evaluate().isEmpty,
      'Home shown, and Search released with its tab',
    );
  }

  /// A drop while Search is away (Rulings 3G-118 and 3G-7 on a device; lens
  /// A's M3), on every target, narrowed by the picker, which every target's
  /// steps reach:
  /// 1. the query narrowed to Only one provider, the first of `SearchSteps`'
  ///    packages, by the provider pill's picker ([_tvNarrow] by the D-pad
  ///    from the pills, Up to them from the sections; else
  ///    [_pointerNarrow]);
  /// 2. Search left for Home, on a TV by the D-pad through the rail
  ///    ([_tvAway]), else the pill;
  /// 3. a critical warning on the app's memory pressure bus while Search is
  ///    away, which drops the results at once, nothing watching them: heard
  ///    through a weak listener, which neither builds the holder nor keeps it
  ///    listened to;
  /// 4. Search again: the return runs the kept query once, in the scope kept
  ///    across the drop, Only (Ruling 3G-118): a new generation, its one
  ///    provider's call alone, no TMDB request, and no history row (Ruling
  ///    3G-7: the run after a drop writes none).
  Future<void> _drop() async {
    final pick = _pick();
    if (_target == _Target.tv) {
      await _upToPills('Up from the sections reaches the pills (Ruling 3T-8)');
      await _tvNarrow(pick);
    } else {
      await _pointerNarrow(pick);
    }
    final rows = await _history();
    final added = adds.length;
    final generation = _state().generation;
    final asked = calls.length;
    final tmdb = _tmdbRequests();
    if (_target == _Target.tv) {
      await _tvAway();
    } else {
      await _pointerAway();
    }
    final heard = <SearchResultsState>[];
    final weak = container.listen<SearchResultsState>(
      searchResultsProvider,
      (_, next) => heard.add(next),
      weak: true,
    );
    try {
      container
          .read(memoryPressureBusProvider)
          .emit(MemoryPressureLevel.critical, source: 'search screen suite');
      await settle(
        () => heard.any((state) => state.dropped),
        const Duration(seconds: 10),
      );
    } finally {
      weak.close();
    }
    expect(
      heard.any((state) => state.dropped),
      isTrue,
      reason:
          'a critical warning while Search is away drops its results at once, '
          'nothing watching them (Ruling 3G-7)',
    );
    if (_target == _Target.tv) {
      await _tvBack();
    } else {
      await _hit('nav.search');
    }
    await _onlyShows(pick.id);
    await dwell(_quiet);
    final called = calls.sublist(asked);
    expect(
      called,
      [pick.id],
      reason:
          'the return after a drop runs the kept query once, in the scope '
          'kept across the drop, Only one provider (Rulings 3G-118 and 3G-7): '
          "its one provider's call alone, and these were asked",
    );
    expect(
      _state().generation,
      generation + 1,
      reason: 'the return after a drop runs the kept query once, a new run',
    );
    expect(
      _tmdbRequests(),
      tmdb,
      reason:
          "the return after a drop sends TMDB nothing: Nuvio's section is out "
          'of scope, and a restored text asks no suggestion',
    );
    _expectNoWrite(added, 'the run after a drop (Ruling 3G-7)');
    expect(
      await _history(),
      rows,
      reason: 'the run after a drop leaves the history as it was (Ruling 3G-7)',
    );
  }

  /// Clear's confirm by the pointer or a touch: the field focused and emptied
  /// by its ×, so the panel shows its ten recents, the submitted query first
  /// (Task 3G-7; lens A's M3), and Clear; Clear asks first, Cancel clears
  /// nothing, and the confirm's Clear clears them.
  Future<void> _pointerClear() async {
    await _hit(_field);
    await until(
      () =>
          _editableFocused(_field) &&
          findStop(_fieldClear).evaluate().isNotEmpty,
      'the field focused, holding the query, its × shown',
    );
    await _hit(_fieldClear);
    await until(
      () =>
          _onSearch() &&
          _state().panel.text.isEmpty &&
          findStop(_clear).evaluate().isNotEmpty &&
          findStop(_recent(kSearchHistoryEmptyFieldLimit - 1))
              .evaluate()
              .isNotEmpty,
      'the field emptied by its ×, the panel showing its ten recents and '
      'Clear',
    );
    final recents = _state().panel.recents;
    expect(
      recents.isNotEmpty && recents.first == SearchSteps.query,
      isTrue,
      reason:
          "the submit wrote its row at the history's head, so the panel's "
          'first recent is the submitted query (Task 3G-7): $recents',
    );
    final dialog = find.byType(NfDialogSurface);
    await _hit(_clear);
    await _confirmShows(dialog);
    await _hit('confirm.cancel');
    await until(
      () => dialog.evaluate().isEmpty,
      'the confirm to close on Cancel',
    );
    await dwell(const Duration(milliseconds: 500));
    expect(
      _state().panel.recents,
      hasLength(kSearchHistoryEmptyFieldLimit),
      reason: 'Cancel clears nothing: the panel keeps its ten recents',
    );
    await _hit(_clear);
    await _confirmShows(dialog);
    await _hit('confirm.ok');
    await until(
      () =>
          dialog.evaluate().isEmpty &&
          _onSearch() &&
          _state().panel.recents.isEmpty,
      "the recents cleared at the confirm's Clear",
    );
  }

  /// Clear's confirm, open and at rest, asking whether to clear the recents.
  Future<void> _confirmShows(Finder dialog) async {
    await until(() => opened(dialog), "Clear's confirm");
    expect(
      find.descendant(
        of: dialog,
        matching: find.text(_l10n.searchClearRecentsTitle),
      ),
      findsOneWidget,
      reason: 'Clear asks first, through a confirm (Task 3G-14)',
    );
  }

  /// Search narrowed to [id] alone: its titles in a grid under how many there
  /// are, with no list of sections (plan 3I, decision 10), and its name on the
  /// provider pill (decision 3).
  Future<void> _onlyShows(String id) async {
    await until(
      () =>
          _onSearch() &&
          _onlyId() == id &&
          _state().settled &&
          _state().sections.length == 1,
      'the search narrowed to the provider picked',
    );
    final state = _state();
    expect(
      [for (final section in state.sections) section.provider.id],
      [id],
      reason: "Only one provider: the provider's section alone is in scope",
    );
    expect(state.shown, hasLength(1), reason: 'its section stands with hits');
    _expectPill(
      _l10n.searchOnlyProvider(state.sections.single.provider.name),
      "the provider pill shows the provider's name",
    );
    expect(
      find.text(searchOneStatusOf(_l10n, state)!.text),
      findsOneWidget,
      reason: "the line counts the provider's titles (SRCH-11)",
    );
    expect(find.byKey(_oneKey), findsOneWidget, reason: 'its grid');
    expect(find.byKey(_listKey), findsNothing, reason: 'no list of sections');
  }

  /// Search widened to All providers again: the eight sections, every one
  /// standing, the failing one's with the titles its Retry brought (a
  /// widening asks only the sections it holds unasked: `SearchFanOut`'s
  /// `setScope`), the summary of eight answered, and the pill saying so.
  Future<void> _allShows() async {
    await until(
      () =>
          _onSearch() &&
          _onlyId() == null &&
          _state().settled &&
          _state().sections.length == _sections &&
          _state().sectionOf(_failingId)?.status == SearchSectionStatus.results,
      'the search widened to All providers again',
    );
    final state = _state();
    expect(
      state.shown,
      hasLength(_sections),
      reason:
          'All providers: every section stands, the failing one since its '
          'Retry',
    );
    _expectPill(_l10n.searchScopeAll, 'the provider pill says All providers');
    expect(
      find.text(_statusOf(_sections)),
      findsOneWidget,
      reason:
          'the summary counts the eight providers again, every one answered '
          '(SRCH-11)',
    );
  }

  /// The View all's grid page, once it is on top and its grid shows: the
  /// section's [items] titles, its page 0 the section's kept hits.
  Future<void> _gridShows(int items) async {
    final page = find.byType(GridPage);
    final grid = find.descendant(of: page, matching: find.byType(NfPosterGrid));
    await until(
      () => opened(page) && grid.evaluate().isNotEmpty,
      "the View all's grid page",
    );
    expect(
      tester.widget<NfPosterGrid>(grid).itemCount,
      items,
      reason:
          "the View all's grid shows the section's $items titles, its page 0 "
          "the section's kept hits (Ruling 3E-16)",
    );
  }

  /// Waits for the grid page to close on Back, Search shown again under it.
  Future<void> _gridCloses() => until(
    () =>
        find.byType(GridPage).evaluate().isEmpty &&
        _onSearch() &&
        _list.evaluate().isNotEmpty,
    'the grid page to close on Back, Search shown again',
  );

  // -- The end ----------------------------------------------------------------

  /// No file under the app's support folder holds TMDB's stand-in's made-up
  /// key, sought in every file, executables and libraries included (Ruling
  /// 3G-22's device line; Ruling 3H-47). A failure names each file that holds
  /// it, never the key.
  void _keyKept() {
    final support = container.read(appSupportDirectoryProvider);
    expect(
      filesHolding(support, steps.debugTmdb.key),
      isEmpty,
      reason:
          "no file under the app's support folder holds TMDB's stand-in's "
          'made-up key, sought in every file, executables and libraries '
          "included (Ruling 3G-22's device line; Ruling 3H-47): these do",
    );
  }

  // -- Checking ---------------------------------------------------------------

  /// The failing section's chip offers Retry: a stop of its own, "failed ·
  /// Retry", which runs it again (Ruling 3G-16).
  void _expectRetryChip() {
    final chip = find.byWidgetPredicate(
      (widget) =>
          widget is NfStatusChip && widget.stopId == searchChipStop(_failingId),
    );
    expect(
      chip,
      findsOneWidget,
      reason: "the failed section's chip offers Retry, a stop of its own",
    );
    final widget = tester.widget<NfStatusChip>(chip);
    expect(
      widget.value,
      _l10n.searchChipFailedRetry,
      reason: 'the failed section collapses to its chip, "failed · Retry"',
    );
    expect(widget.onPressed, isNotNull, reason: 'the chip runs it again');
  }

  /// [surface]'s menu, opened by [how], lists View details first.
  void _expectViewDetailsFirst(Finder surface, String how) {
    final rows = [
      for (final element
          in find
              .descendant(of: surface, matching: find.byType(NfMenuRow))
              .evaluate())
        (element.widget as NfMenuRow).label,
    ];
    expect(
      rows.isNotEmpty && rows.first == _l10n.viewDetailsAction,
      isTrue,
      reason: '$how, View details first (Ruling 3G-16): $rows',
    );
  }

  /// What was asked since [asked] calls of Search's sources and [tmdb]
  /// requests at TMDB's stand-in: the sections' ids called, and the
  /// requests' paths, never a query, which holds the key.
  ({List<String> called, List<String> paths}) _askedSince(
    int asked,
    int tmdb,
  ) => (
    called: calls.sublist(asked),
    paths: [
      for (final request in steps.debugTmdb.requests.skip(tmdb)) request.path,
    ],
  );

  /// Nothing was asked since [asked] calls of Search's sources and [tmdb]
  /// requests at TMDB's stand-in ([_askedSince]): the figure recorded first,
  /// then judged.
  void _expectNoRequest(int asked, int tmdb) {
    final (:called, :paths) = _askedSince(asked, tmdb);
    line['return_requests'] = called.length + paths.length;
    expect(
      line['return_requests'],
      0,
      reason:
          'a tab return builds Search again from the kept sections and asks '
          "nothing (Task 3G-15a): no call of its sources, no request at TMDB's "
          'stand-in, its suggestions among them. Asked: the sources of '
          '$called; TMDB at $paths',
    );
  }

  /// Nothing was asked since [asked] calls of Search's sources and [tmdb]
  /// requests at TMDB's stand-in, across [what] ([_askedSince]): no call of
  /// its sources and no request at TMDB's stand-in, its suggestions among
  /// them (Rulings 3T-22 and 3T-45). A failure names the sections' ids and
  /// the requests' paths, never a query, which holds the key.
  void _expectAskedNothing(int asked, int tmdb, String what) {
    final (:called, :paths) = _askedSince(asked, tmdb);
    expect(
      called.length + paths.length,
      0,
      reason:
          '$what asks nothing: the sources of $called were asked, and TMDB '
          'at $paths',
    );
  }

  /// On TV-low the results build nothing past their view (Task 3G-15b): each
  /// section built, onstage or not, lies at least in part in the list's view,
  /// its slot's gap below it counted, as the list builds slots.
  void _expectNothingPastView(String when) {
    final view = tester.getRect(_list);
    final gap = tester.element(_list).nf.spacing.rowGap;
    final past = <String>[];
    for (final element
        in find.byType(SearchSectionView, skipOffstage: false).evaluate()) {
      final box = element.renderObject;
      if (box is! RenderBox || !box.hasSize || !box.attached) continue;
      final rect = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      if (rect.top >= view.bottom + _slack ||
          rect.bottom + gap <= view.top - _slack) {
        past.add((element.widget as SearchSectionView).section.provider.id);
      }
    }
    expect(
      past,
      isEmpty,
      reason:
          'on TV-low the results build nothing past their view (Task '
          '3G-15b), $when: these sections are built past it',
    );
  }

  /// No panel shows: focus handed back to the field by a closing route opens
  /// nothing (Ruling 3G-98(4)).
  void _expectPanelShut() {
    expect(
      find.byType(SearchPanel),
      findsNothing,
      reason:
          'a closing route hands focus back and opens nothing: the panel '
          'stays shut (Ruling 3G-98(4))',
    );
  }

  /// The section [id] stands with hits and its rail, built with a card for
  /// each of its hits (Ruling 3G-16).
  void _expectRail(String id) {
    final hits = _state().sectionOf(id)?.hits.length ?? 0;
    expect(hits, greaterThan(0), reason: 'the section $id stands with hits');
    final rail = _railOf(id);
    expect(rail, findsOneWidget, reason: 'the section $id has its rail');
    expect(
      tester.widget<NfRail>(rail).itemCount,
      hits,
      reason: "the section $id's rail holds a card for each of its $hits hits",
    );
  }

  /// Nuvio's section, found on screen by its name, "Nuvio", in its rail's
  /// header (Ruling 3G-5; lens A's M3; plan 3I, decision 7), beside its id, the
  /// rail's, and its hits, the rail's cards ([_expectRail]).
  void _expectNuvioNamed() {
    _expectRail(kNuvioSectionId);
    final header = find.descendant(
      of: _railOf(kNuvioSectionId),
      matching: find.byWidgetPredicate(
        (widget) => widget is NfSectionHeader && widget.title == 'Nuvio',
        skipOffstage: false,
      ),
      skipOffstage: false,
    );
    expect(
      find.descendant(
        of: header,
        matching: find.text('Nuvio', skipOffstage: false),
        skipOffstage: false,
      ),
      findsOneWidget,
      reason: "Nuvio's section shows its name in its header (Ruling 3G-5)",
    );
  }

  /// The submit's row heads the history, as the app's store holds it (Task
  /// 3G-7): read until it does, at most for 10 s, the write being the
  /// controller's own, a microtask or more after the submit.
  Future<void> _expectHistoryHead() async {
    final clock = Stopwatch()..start();
    var rows = await _history();
    while (rows.firstOrNull != SearchSteps.query &&
        clock.elapsed < const Duration(seconds: 10)) {
      await tester.pump(_step);
      rows = await _history();
    }
    expect(
      rows.firstOrNull,
      SearchSteps.query,
      reason:
          "the submit writes its query's row at the history's head (Task "
          '3G-7): $rows',
    );
  }

  /// The submit wrote the history once, its query's row, as the app's store
  /// took it ([_CountedHistory]): the positive control of the count the
  /// steps after it judge ([_expectNoWrite]; Ruling 3G-134). Read once the
  /// row heads the history ([_expectHistoryHead]), so its write was made.
  void _expectSubmitWrote() {
    expect(
      adds.sublist(_addsBeforeSubmit),
      [SearchSteps.query],
      reason:
          "the submit writes one history row, its query's, counted as the "
          "app's store takes it (Task 3G-7; Ruling 3G-134)",
    );
  }

  /// No write of the history since [since], the count of [adds] as the step
  /// began: [what] writes no history row (Ruling 3G-134). A repeat's write
  /// would move only its row's time, which the history as read can't show.
  void _expectNoWrite(int since, String what) {
    expect(
      adds.sublist(since),
      isEmpty,
      reason: '$what writes no history row: the writes since it began',
    );
  }

  // -- Driving ----------------------------------------------------------------

  /// Brings the stop [id] into view and taps it, or clicks it on macOS.
  Future<void> _hit(String id) async {
    final stop = findStop(id);
    await _reveal(stop, 'the stop $id');
    if (_target == _Target.macos) {
      await click(tester.getCenter(stop));
    } else {
      await tester.tap(stop);
      await tester.pump();
    }
  }

  /// Waits for [finder]'s widget, [what], on a route at rest, brings it to
  /// the middle of what scrolls it (`Scrollable.ensureVisible`), and waits
  /// for a tap at its centre to reach it.
  Future<void> _reveal(Finder finder, String what) async {
    await until(() => finder.evaluate().isNotEmpty, '$what built');
    await until(() => routeAtRest(finder), '$what on a route at rest');
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pump();
    await until(
      () => finder.hitTestable().evaluate().isNotEmpty,
      '$what to take a tap',
    );
  }

  /// A key's down and up, [key] with its [physical] key, as the framework
  /// hears them, then a frame: a tablet's Esc, and a Mac's Down, which the
  /// kit's field takes before Flutter's text shortcuts do
  /// (`remoteTextFieldKeys`). A Mac's Esc is [macEsc]'s.
  Future<void> _key(
    LogicalKeyboardKey key,
    PhysicalKeyboardKey physical,
  ) async {
    await tester.sendKeyEvent(key, platform: 'android', physicalKey: physical);
    await tester.pump();
  }

  /// Back as the target's person presses it: on a TV as the host cases send
  /// it, a bare `handlePopRoute()` ([_tvPop]); macOS's Esc; or the system's
  /// Back under touch (`handlePopRoute`), which the app takes.
  Future<void> _back() async {
    switch (_target) {
      case _Target.tv:
        await _tvPop("the remote's Back");
      case _Target.macos:
        await macEsc();
      case _Target.phone:
      case _Target.tablet:
        expect(
          await tester.binding.handlePopRoute(),
          isTrue,
          reason: "the system's Back is the app's",
        );
        await tester.pump();
    }
  }

  /// Scrolls the results down, half their view at a time, until [target], a
  /// section's widget, is built, onstage or off, then brings it into view
  /// ([_reveal]); it fails, naming [what], at their end without it. The list
  /// builds a section only near its view, and the suite moves it itself, as
  /// [_reveal] does, so no fling carries it past a section it then lets go.
  Future<void> _scrollUntilBuilt(Finder target, String what) async {
    for (var i = 0; i < 4 * _sections && target.evaluate().isEmpty; i++) {
      final position = _position();
      if (position.pixels >= position.maxScrollExtent - _slack) break;
      position.jumpTo(
        math.min(
          position.pixels + position.viewportDimension / 2,
          position.maxScrollExtent,
        ),
      );
      await tester.pump(_step);
    }
    expect(
      target,
      findsOneWidget,
      reason: 'the results, scrolled down, build $what',
    );
    await _reveal(target, what);
  }

  /// Presses Up on a TV, each press waited for until focus moves, until focus
  /// is on the pills: at most a press a section and one more. Up from the
  /// results column goes to the pills, never the field (Ruling 3T-8), so
  /// focus on the field fails at once. Then expects it on them, for [why].
  Future<void> _upToPills(String why) async {
    for (var i = 0; i <= _sections && !_pills.contains(focusedStopId()); i++) {
      final from = focusedStopId();
      await press(tester, 'U');
      await settle(() => focusedStopId() != from, SearchSteps.landBound);
      expect(
        focusedStopId(),
        isNot(_field),
        reason: '$why: Up from the results never lands on the field',
      );
    }
    expect(
      _pills.contains(focusedStopId()),
      isTrue,
      reason: '$why: focus is on ${focusedStopId()}',
    );
  }

  /// Presses Down on a TV, each press waited for until focus moves, until
  /// focus is on a card of the section [id]: at most a press a section. Then
  /// expects it there.
  Future<void> _downInto(String id) async {
    final group = searchSectionGroup(id);
    for (var i = 0; i < _sections && _focusedCardOf(group) == null; i++) {
      final from = focusedStopId();
      await press(tester, 'D');
      await settle(() => focusedStopId() != from, SearchSteps.landBound);
    }
    expect(
      _focusedCardOf(group),
      isNotNull,
      reason:
          "Down through the sections reaches $id's, on one of its cards "
          '(Rulings 3G-83 and 3G-106): focus is on ${focusedStopId()}',
    );
  }

  /// Presses [key] until focus is on [target], at most [presses] times, each
  /// press waited for until focus moves, then expects it there, for [why].
  Future<void> _moveUntil(
    String key,
    String target,
    int presses,
    String why,
  ) async {
    for (var i = 0; i < presses && focusedStopId() != target; i++) {
      final from = focusedStopId();
      await press(tester, key);
      await settle(() => focusedStopId() != from, SearchSteps.landBound);
    }
    expect(focusedStopId(), target, reason: why);
  }

  // -- Reading ----------------------------------------------------------------

  /// The results' scroll view.
  Finder get _list => _listOf();

  Finder _listOf({bool skipOffstage = true}) => find.byWidgetPredicate(
    (widget) => widget.key == _listKey || widget.key == _oneKey,
    description: "the results' scroll view",
    skipOffstage: skipOffstage,
  );

  /// The results' scroll position: their list's own, the first scrollable
  /// under it, above the band's and the rails'.
  ScrollPosition _position() => tester
      .state<ScrollableState>(
        find.descendant(of: _list, matching: find.byType(Scrollable)).first,
      )
      .position;

  /// Where [finder]'s one widget lies in the results' list, its top as the
  /// list lays it out: the same however far the list has scrolled.
  double _slotOf(Finder finder) =>
      tester.getRect(finder).top -
      tester.getRect(_list).top +
      _position().pixels;

  /// The chips band, built onstage or off.
  Finder get _band => find.byType(SearchChipsBand, skipOffstage: false);

  /// The band's chips, a section each.
  Finder get _chips =>
      find.descendant(of: _band, matching: find.byType(NfStatusChip));

  /// What the status line reads once [providers] have ended, [failed] of them
  /// with a failure (plan 3I, decision 8).
  String _statusOf(int providers, {int failed = 0}) => searchStatusOf(
    _l10n,
    SearchSummary(
      providers: providers,
      answered: providers - failed,
      failed: failed,
    ),
    TextDirection.ltr,
  );

  /// The status line's words with the eight ended, [failed] of them with a
  /// failure.
  Finder _summary({int failed = 0}) =>
      find.text(_statusOf(_sections, failed: failed), skipOffstage: false);

  /// The rail of the section [id], built onstage or off.
  Finder _railOf(String id) => find.byWidgetPredicate(
    (widget) => widget is NfRail && widget.id == searchSectionGroup(id),
    description: "the section $id's rail",
    skipOffstage: false,
  );

  /// The history's rows as the app's store holds them, newest first, read
  /// within 10 s.
  Future<List<String>> _history() => container
      .read(searchHistoryStoreProvider)
      .recent()
      .timeout(const Duration(seconds: 10));

  /// The results' offset, once it has held still for 400 ms: a scroll the
  /// steps' last move may still animate.
  Future<double> _heldOffset() async {
    double read() => _position().pixels;
    final clock = Stopwatch()..start();
    final still = Stopwatch()..start();
    var last = read();
    while (still.elapsed < const Duration(milliseconds: 400)) {
      if (clock.elapsed >= const Duration(seconds: 10)) {
        throw TestFailure(
          "Timed out after 10 s waiting for the results' offset to hold: "
          '$last.',
        );
      }
      await tester.pump(_step);
      final now = read();
      if ((now - last).abs() > 0.01) {
        last = now;
        still.reset();
      }
    }
    return last;
  }

  /// The view's bottom inset, in physical pixels, once it has held still for
  /// 400 ms: the keyboard rises over several frames.
  Future<double> _heldInset() async {
    final view = tester.view;
    final clock = Stopwatch()..start();
    final still = Stopwatch()..start();
    var last = view.viewInsets.bottom;
    while (still.elapsed < const Duration(milliseconds: 400)) {
      if (clock.elapsed >= const Duration(seconds: 10)) {
        throw TestFailure(
          'Timed out after 10 s waiting for the keyboard to stand still: its '
          'inset $last px.',
        );
      }
      await tester.pump(_step);
      final now = view.viewInsets.bottom;
      if (now != last) {
        last = now;
        still.reset();
      }
    }
    return last;
  }

  /// Search's view state, read only while Search shows: a read with it gone
  /// would build a controller of the suite's own.
  SearchViewState _state() {
    if (!_onSearch()) {
      throw TestFailure(
        "Search's view state read while Search is not shown: the read would "
        "build a controller of the suite's own",
      );
    }
    return container.read(searchScreenControllerProvider);
  }

  /// Whether Search shows, onstage.
  bool _onSearch() => find.byType(SearchScreen).evaluate().isNotEmpty;

  /// Whether Search shows with [query]'s search settled.
  bool _settledOn(String query) {
    if (!_onSearch()) return false;
    final state = _state();
    return state.query == query && state.settled;
  }

  /// The first of `SearchSteps`' packages, which Only one provider picks: its
  /// place in the picker, the view state's order (M11), and its section's id.
  ({int row, String id}) _pick() {
    final providers = _state().providers;
    final index = providers.indexWhere(
      (entry) =>
          entry.system == ExtensionSystem.skystream && entry.id != _failingId,
    );
    expect(
      index,
      isNonNegative,
      reason: "the picker lists SearchSteps' SkyStream packages",
    );
    // Row 0 is All providers.
    return (row: index + 1, id: providers[index].id);
  }

  /// The id of the one provider a search asks, or null for all.
  String? _onlyId() => _state().choice.only?.id;

  /// Expects the provider pill to read [label].
  void _expectPill(String label, String reason) => expect(
    find.descendant(of: findStop(_provider), matching: find.text(label)),
    findsOneWidget,
    reason: reason,
  );

  /// How many calls of Search's sources were [id]'s section's.
  int _callsOf(String id) => calls.where((call) => call == id).length;

  /// How many requests TMDB's stand-in has answered.
  int _tmdbRequests() => steps.debugTmdb.requests.length;

  /// The field's text controller: the screen's (Ruling 3G-9).
  TextEditingController _fieldController() => tester
      .widget<EditableText>(
        find.descendant(
          of: findStop(_field),
          matching: find.byType(EditableText),
        ),
      )
      .controller;

  /// Whether the field of the stop [stop] has focus.
  bool _editableFocused(String stop) {
    final editable = find.descendant(
      of: findStop(stop),
      matching: find.byType(EditableText),
    );
    if (editable.evaluate().isEmpty) return false;
    return tester.widget<EditableText>(editable.first).focusNode.hasFocus;
  }

  /// The focused stop when it is a card of the section group [group]:
  /// `<group>.<place>`. A provider's id holds dots, so the place is what
  /// follows the group.
  String? _focusedCardOf(String group) {
    final stop = focusedStopId();
    if (stop == null || !stop.startsWith('$group.')) return null;
    return int.tryParse(stop.substring(group.length + 1)) == null ? null : stop;
  }

  /// The text of the field of the stop [stop], its `EditableText`'s.
  String _textOf(String stop) => tester
      .widget<EditableText>(
        find.descendant(
          of: findStop(stop),
          matching: find.byType(EditableText),
        ),
      )
      .controller
      .text;

  /// Whether the panel lies over the held results on a TV (Ruling 3T-9): it
  /// shows, and the results' list stays built offstage under it, taking no
  /// focus.
  bool _panelOver() =>
      find.byType(SearchPanel).evaluate().isNotEmpty &&
      _list.evaluate().isEmpty &&
      _listOf(skipOffstage: false).evaluate().isNotEmpty;

  /// The panel's line a press [side] from the stop [stop] enters, as the
  /// engine picks it (`requestEntryNear`; Rulings 3T-5 and 3T-8): the line
  /// that lies that way, by the engine's own pick, else the line whose
  /// centre lies nearest the stop's; given as the stop the line is entered
  /// on ([_lineStop]). The host cases read it so (`_lineNear` in
  /// `search_u3_focus_test.dart`).
  String _lineNear(String stop, TraversalDirection side) {
    final lines = [
      for (final element
          in find
              .byWidgetPredicate(
                (widget) => widget is FocusGroup && _isPanelLine(widget.id),
              )
              .evaluate())
        (
          id: (element.widget as FocusGroup).id,
          rect: tester.getRect(find.byWidget(element.widget)),
        ),
    ];
    expect(lines, isNotEmpty, reason: "the panel's lines are built");
    final source = tester.getRect(findStop(stop));
    final boxes = [for (final line in lines) line.rect];
    final picked =
        pickInDirection(source, boxes, side) ?? _nearestCentre(source, boxes);
    return _lineStop(lines[picked].id);
  }

  /// The grid key a press of Left from the stop [stop] in the results column
  /// lands on (Ruling 3T-8), as the engine picks it (`requestEntryNear`): of
  /// the grid's keys ([_gridKeys]), the one that lies that way, by the
  /// engine's own pick, else the one whose centre lies nearest the stop's.
  /// The host cases read it so (`_keyAt` in `search_u3_focus_test.dart`).
  String _gridKeyNear(String stop) {
    final boxes = [
      for (final key in _gridKeys) tester.getRect(findStop(_gridKey(key))),
    ];
    final source = tester.getRect(findStop(stop));
    final picked =
        pickInDirection(source, boxes, TraversalDirection.left) ??
        _nearestCentre(source, boxes);
    return _gridKey(_gridKeys[picked]);
  }

  // -- Waiting ----------------------------------------------------------------
}

/// The panel's recent at [place]: `search-panel.recent.<place>`.
String _recent(int place) => 'search-panel.recent.$place';

/// The panel's suggestion at [place]: `search-panel.suggestion.<place>`.
String _suggestion(int place) => 'search-panel.suggestion.$place';

/// The card at [place] of [section]'s rail: `search-<id>.<place>`.
String _cardStop(SearchSection section, int place) =>
    '${searchSectionGroup(section.provider.id)}.$place';

/// The card after the card [stop] in its rail, cut at its last dot: a
/// provider's id holds dots.
String _nextCard(String stop) {
  final dot = stop.lastIndexOf('.');
  return '${stop.substring(0, dot)}.${int.parse(stop.substring(dot + 1)) + 1}';
}

/// The text the grid types on a TV: `SearchSteps.typed` lower-cased, "stand",
/// as the grid has lower case alone (`letterGridPresses`).
final _typedOnGrid = SearchSteps.typed.toLowerCase();

/// The stop of the grid's key [key], `search-grid.<key>`: a letter or a
/// digit, or `space`, `backspace`, `clear`, `keyboard` or `submit`.
String _gridKey(String key) => '$_grid.$key';

/// Every key of the grid, by its stop's last part, in the order the grid
/// builds them: its rows of letters and digits (`NfLetterGrid.letterRows`),
/// then the action row, left to right. The host cases list them so
/// (`_allKeys` in `search_u3_focus_test.dart`).
final List<String> _gridKeys = [
  for (final row in NfLetterGrid.letterRows) ...row.split(''),
  'space',
  'backspace',
  'clear',
  'keyboard',
  'submit',
];

/// The grid's top row's end-most key on a left-to-right page, f: the grid
/// lays itself out left to right in either direction (Ruling 3T-3), and end
/// from its end-most keys leaves it for the results column (Ruling 3T-8).
final _topEndKey =
    NfLetterGrid.letterRows.first[NfLetterGrid.letterRows.first.length - 1];

/// Whether [id] is the group of one of the panel's lines (Ruling 3T-9): a
/// recent's, `search-panel.recent-line.<i>`; on a TV the Clear row's,
/// `search-panel.clear-line`; or a suggestion's,
/// `search-panel.suggestion-line.<i>`.
bool _isPanelLine(String id) =>
    id.startsWith('search-panel.recent-line.') ||
    id == 'search-panel.clear-line' ||
    id.startsWith('search-panel.suggestion-line.');

/// The stop a panel line's group [line] is entered on from outside it,
/// nearest the press: its row, `search-panel.recent.<i>` or
/// `search-panel.suggestion.<i>`, or the Clear row's `search-panel.clear`
/// (Ruling 3T-9).
String _lineStop(String line) => line == 'search-panel.clear-line'
    ? _clear
    : line
          .replaceFirst('recent-line.', 'recent.')
          .replaceFirst('suggestion-line.', 'suggestion.');

/// The index in [boxes] of the one whose centre lies nearest [source]'s: the
/// engine's pick when none lies in the press's way.
int _nearestCentre(Rect source, List<Rect> boxes) {
  var best = 0;
  for (var i = 1; i < boxes.length; i++) {
    if ((boxes[i].center - source.center).distance <
        (boxes[best].center - source.center).distance) {
      best = i;
    }
  }
  return best;
}

/// How many files under the app's support folder hold TMDB's stand-in's
/// made-up key, sought in every file (`filesHolding`): the line's
/// `key_files`, counted in the suite's `finally`, whatever the run found,
/// before the clean-up takes the set off the app (lens A's M2). Null with no
/// app or no set started. It never throws, since a throw there would hide
/// the run's own failure: a count that fails is printed as a `PERF_SEARCH`
/// line, by its type alone, and gives null. It never names the key.
int? _keyFiles(ProviderContainer? app, SearchSteps? steps) {
  if (app == null || steps == null) return null;
  try {
    return filesHolding(
      app.read(appSupportDirectoryProvider),
      steps.debugTmdb.key,
    ).length;
  } on Object catch (error) {
    print(
      '$_undo could not count the files that hold the key '
      '(${error.runtimeType})',
    );
    return null;
  }
}

/// The SEARCH-SCREEN line's figures, `<name>=<value>` in its order, `null`
/// for a step not reached.
String _lineOf(Map<String, Object?> line) => [
  for (final MapEntry(:key, :value) in line.entries) '$key=${value ?? 'null'}',
].join(' ');

/// The real Back's counts (Ruling 3T-19's step 7), each heard by a listener
/// that takes nothing, all added by [attach] and removed by [detach]:
/// - [started]: `handleStartBackGesture` calls, heard as a
///   [WidgetsBindingObserver] that answers false, so the framework's path is
///   as it was: the binding keeps only the observers that answer true
///   (`binding.dart:1162-1184`);
/// - [keys]: `goBack` key-downs, heard by a [HardwareKeyboard] handler that
///   answers false: the keyboard asks every handler, and a key no handler
///   took goes on as before;
/// - [upCancelled]: `goBack` key-ups that carry Android's `FLAG_CANCELED`
///   (Ruling 3T-30), heard by a passive `RawKeyboard` listener, which can't
///   take a key. Flutter 3.50.1 gives Android's key flags only through that
///   API, deprecated since 3.18, so each line that names it carries its own
///   ignore of `deprecated_member_use`, and none is file-wide.
final class _BackCounts with WidgetsBindingObserver {
  /// The back gestures started.
  int started = 0;

  /// The `goBack` key-downs.
  int keys = 0;

  /// The `goBack` key-ups that Android marked cancelled.
  int upCancelled = 0;

  /// Starts each count's listening.
  void attach() {
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_keyDown);
    // ignore: deprecated_member_use
    RawKeyboard.instance.addListener(_rawKey);
  }

  /// Ends each count's listening: none is heard after it.
  void detach() {
    // ignore: deprecated_member_use
    RawKeyboard.instance.removeListener(_rawKey);
    HardwareKeyboard.instance.removeHandler(_keyDown);
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    started++;
    return false;
  }

  /// Counts a `goBack` key-down, and takes no key.
  bool _keyDown(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.goBack) {
      keys++;
    }
    return false;
  }

  /// Counts a `goBack` key-up that carries `FLAG_CANCELED`: the flags of
  /// Android's own `KeyEvent`, which the embedding passes on in the raw key
  /// message (TF§2.3). Another platform's key data carries no such flags, and
  /// is not counted.
  // ignore: deprecated_member_use
  void _rawKey(RawKeyEvent event) {
    // ignore: deprecated_member_use
    if (event is! RawKeyUpEvent ||
        event.logicalKey != LogicalKeyboardKey.goBack) {
      return;
    }
    final data = event.data;
    // ignore: deprecated_member_use
    if (data is RawKeyEventDataAndroid && data.flags & _flagCanceled != 0) {
      upCancelled++;
    }
  }
}

/// The package that fails by design (Ruling 3G-26), beside `SearchSteps'`
/// five: the synthetic set's one package under the stem `failing`
/// (`SyntheticSkyStream.serve(stem:)`), on a [TestHttpServer] of its own, so
/// it shares no plugin, repository or site with `SearchSteps`' set. Its site
/// answers its first search 503 (`failSearches: 1`), so the submit's search
/// of it fails, its script throwing on the status, and each later one,
/// its chip's Retry's among them, with `SearchSteps.searchItems` titles of
/// no poster (lens B's M3); its every other route, its repository, manifest
/// and archive among them, as the set serves them.
///
/// [install] installs it through SkyStream's catalog as the extension page
/// does, [remove] takes it back off the app (`takeBack`), and [close] stops
/// its server. Neither of the last two throws.
final class _Failing {
  _Failing._(this._server, this._sky);

  /// Serves the package and its site, its first search answering 503 and
  /// each later one with titles. A server that fails to start, or a set that
  /// fails to serve, fails it, the server stopped.
  static Future<_Failing> serve() async {
    final server = await TestHttpServer.start();
    try {
      final sky = SyntheticSkyStream.serve(
        server,
        batches: const [SkyStreamBatch(count: 1)],
        searchItems: SearchSteps.searchItems,
        stem: _failingStem,
        failSearches: 1,
      );
      return _Failing._(server, sky);
    } on Object {
      await server.close();
      rethrow;
    }
  }

  final TestHttpServer _server;
  final SyntheticSkyStream _sky;

  /// The app [install] was given, from the call on.
  ProviderContainer? _container;

  /// The repository's address as the catalog stored it, once added.
  String? _repository;

  /// Whether the install of the package began, so [remove] takes it back.
  var _begun = false;

  /// The site's origin, `host:port`, which the catalogs reach over http.
  String get origin => _server.base.authority;

  /// The package's plugin, `dev.skystream.test.failing00`.
  ExtensionId get plugin => _sky.plugin(0);

  /// How many searches the site was asked.
  int get searches =>
      _server.requests.where((request) => request.path == '/api/search').length;

  /// Adds the package's repository and installs the package through
  /// SkyStream's catalog, each call within `SearchSteps.callBound`, then
  /// drops the archive the set zipped.
  Future<void> install(ProviderContainer container) async {
    _container = container;
    final scope = CallScope();
    final view = await _within(
      _skyStreamCatalogOf(container)
          .addRepository(_sky.repositoryUrl, scope: scope),
      "the failing package's repository to be added",
      scope,
    );
    _repository = view.url;
    _begun = true;
    await _within(
      _skyStreamCatalogOf(container)
          .install(plugin, repositoryUrl: view.url, scope: scope),
      'the failing package to install',
      scope,
    );
    _sky.dropCaches();
  }

  /// Takes the package and its repository back off the app, each step within
  /// 10 s. It never throws: what could not be taken back is printed by its
  /// type alone.
  Future<void> remove() async {
    final container = _container;
    if (container == null) return;
    final repository = _repository;
    try {
      await takeBack(
        container,
        _skyStreamCatalogOf(container),
        plugins: [if (_begun) plugin],
        repositories: [?repository],
      );
    } on Object catch (error) {
      print(
        '$_undo could not take back the failing package (${error.runtimeType})',
      );
    }
  }

  /// Stops the server. It never throws: a failure is printed by its type.
  Future<void> close() async {
    try {
      await _server.close();
    } on Object catch (error) {
      print('$_undo could not stop the failing site (${error.runtimeType})');
    }
  }
}

/// SkyStream's catalog of [container], read as the extension page reads it.
ExtensionCatalog _skyStreamCatalogOf(ProviderContainer container) => container
    .read(extensionCatalogsProvider)
    .firstWhere((catalog) => catalog.system == ExtensionSystem.skystream);

/// [call], or a [TestFailure] that names [what] once `SearchSteps.callBound`
/// has passed, with [scope] cancelled, so nothing it started runs on.
Future<T> _within<T>(Future<T> call, String what, CallScope scope) =>
    call.timeout(
      SearchSteps.callBound,
      onTimeout: () {
        scope.cancel();
        throw TestFailure(
          'Timed out after ${SearchSteps.callBound.inSeconds} s waiting for '
          '$what.',
        );
      },
    );

/// Search's sources, the app's own (`searchSources`), with each call
/// recorded in [_calls] by its section's id: a SkyStream or CloudStream
/// provider's search by its id, Stremio's by `stremio`, TMDB's, Nuvio's
/// section, by its id. The rest goes through as it is.
final class _CountedSources implements SearchSources {
  _CountedSources(this._sources, this._calls);

  final SearchSources _sources;
  final List<String> _calls;

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) {
    _calls.add(provider.id);
    return _sources.search(provider, query, scope: scope, priority: priority);
  }

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) =>
      _sources.stremioCatalogs(addons);

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) {
    _calls.add('stremio');
    return _sources.searchStremio(
      query,
      addons: addons,
      scope: scope,
      pacer: pacer,
    );
  }

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) =>
      _sources.stremioHits(batch);

  @override
  bool get canSearchTmdb => _sources.canSearchTmdb;

  @override
  Future<List<SearchHit>> searchTmdb(String query, {required CallScope scope}) {
    _calls.add(kNuvioSectionId);
    return _sources.searchTmdb(query, scope: scope);
  }
}

/// `searchSourcesProvider` overridden with the app's own sources, the
/// provider's own body (`searchSources` in `search_sources.dart`) wrapped,
/// so a change to how the app builds them reaches the suite as it is; each
/// call is recorded in [calls] ([_CountedSources]).
Override _countedSources(List<String> calls) => searchSourcesProvider
    .overrideWith((Ref ref) => _CountedSources(searchSources(ref), calls));

/// The app's search history store, with each [add]'s query recorded in
/// [_adds] before it passes on to the store's own, unchanged (Ruling
/// 3G-134). A repeat's `add` replaces its row and only moves its time, and
/// the history's `recent()` gives the queries alone, so only a count of the
/// writes can tell that a step wrote none.
///
/// It is the store the app builds (`searchHistoryStore` in
/// `data_providers.dart`): over the app's database, at the store's own
/// defaults, so the rows, their rules and the warm-up at `dataReady` are the
/// app's.
final class _CountedHistory extends SearchHistoryStore {
  _CountedHistory(super.db, this._adds);

  final List<String> _adds;

  @override
  Future<void> add(String query) {
    _adds.add(query);
    return super.add(query);
  }
}

/// `searchHistoryStoreProvider` overridden with the app's own store, built
/// as the provider builds it, over the app's database (`appDatabaseProvider`),
/// with each write recorded in [adds] ([_CountedHistory]).
Override _countedHistory(List<String> adds) =>
    searchHistoryStoreProvider.overrideWith(
      (Ref ref) => _CountedHistory(ref.watch(appDatabaseProvider), adds),
    );

/// Takes the history rows the run wrote back off the app of [container],
/// whatever the run found: the ten recents and the query, which a submit
/// writes. With no app started, nothing was written.
///
/// Each removal is bounded at 10 s and never throws, since the suite calls it
/// in its `finally`, where a throw would hide the run's own failure: one that
/// fails is printed as a `PERF_SEARCH` line, by its type alone.
Future<void> _removeHistory(ProviderContainer? container) async {
  if (container == null) return;
  for (final row in [...SearchSteps.recents, SearchSteps.query]) {
    try {
      await container
          .read(searchHistoryStoreProvider)
          .remove(row)
          .timeout(const Duration(seconds: 10));
    } on Object catch (error) {
      print(
        '$_undo could not remove a history row it wrote '
        '(${error.runtimeType})',
      );
    }
  }
}

/// Starts the real app through bootstrap(), as Home's screen suite does, its
/// root mounted again with [overrides] and the catalogs reaching
/// [plainOrigins] over http, in `startApp`'s order ([withRootOverrides],
/// [plainCatalogFetcher]); waits for the shell and the first idle, and gives
/// the app's provider container, the shell's. `startApp` itself takes the
/// perf suites' `PerfBinding`, which `flutter drive` alone installs.
Future<ProviderContainer> _startApp(
  WidgetTester tester,
  Set<String> plainOrigins,
  List<Override> overrides,
) async {
  unawaited(
    bootstrap(
      BootstrapDeps(
        run: (root) =>
            // The root is bootstrap()'s ProviderScope, mounted again with more
            // overrides: a ProviderScope at the root still.
            // ignore: riverpod_lint/missing_provider_scope
            runApp(
              withRootOverrides(root, [
                ...overrides,
                plainCatalogFetcher(plainOrigins),
              ]),
            ),
      ),
    ),
  );
  await pumpUntil(
    tester,
    () => find.byType(AppShell).evaluate().isNotEmpty,
    reason: 'the shell',
    timeout: const Duration(seconds: 60),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  final timeline = container.read(startupTimelineProvider);
  await pumpUntil(
    tester,
    () => timeline[StartupMarks.firstIdle] != null,
    reason: 'first idle',
    timeout: const Duration(seconds: 30),
  );
  return container;
}
