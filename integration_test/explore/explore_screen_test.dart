/// Explore's screen on a device (plan 3F, Task 3F-17; Ruling 3F-28):
/// `EXPLORE-SCREEN`, the real app's Explore driven as a person drives it, by
/// touch on a phone and a tablet, by the pointer and keys on macOS, and by
/// the D-pad on a TV.
///
/// The real app starts through `bootstrap()`, as Search's screen suite starts
/// it (`integration_test/search/search_screen_test.dart`), so it runs on the
/// app's own data: its support folder, its database and its preferences.
/// Every site is the suite's own process's, on the device's loopback, and
/// every key is made up.
///
/// **Before anything** it fails at once, writing nothing, unless it runs as
/// the preview app (`expectPreviewApp`, by the app's own id: the production
/// app's data is never touched).
///
/// **The start,** on every target, on a fresh install of the preview app:
/// 1. **The servers:** `ExploreSteps.serve()` (Task 3F-15; Ruling 3F-26)
///    starts three on the loopback: TMDB's stand-in, with 60 films, 30
///    series and a made-up key that nothing prints; the poster server, with
///    105 posters, 8 backdrops and a logo, every one synthetic; and AniList's
///    stand-in, with 120 titles and ani.zip's mappings, its art on the
///    poster server.
/// 2. **The app:** `bootstrap()`'s root mounted again with `ExploreSteps`'
///    overrides (`withRootOverrides`): TMDB's client on its stand-in and the
///    poster server's art, and AniList's on its stand-in. The shell and the
///    first idle are waited for.
/// 3. **Explore:** on a TV, once Home is past its loading and its entry has
///    taken focus where it takes it (Ruling 3E-37(a)), focus on the rail's
///    Home item, Back from Home's page taking it there when it is not, as
///    Home's screen suite's start does
///    (`integration_test/home/home_screen_test.dart`), and never pressed
///    with focus on the rail, where on the default tab it would leave the
///    app; then Down to Explore's item, and OK. The rail lists Search first,
///    above Home, so Down from Home reaches Explore at once. Elsewhere, a tap
///    on Explore in the pill, or a click on macOS. Explore shows in TMDB
///    mode, its feed live (`ExploreFeedLive`), as a fresh install's does: an
///    install left in Anime mode fails here, naming it.
///
/// **Between the app and Explore,** on every target, the run fails, naming
/// the cause, unless motion is not reduced and no screen reader runs
/// ([_Run.expectMotionAndNoReader]), either of which holds the hero still
/// with no pause toggle (Ruling 3C-62), read as the hero reads them and as
/// `expectAnimationsOn` reads motion for the memory suites: an emulator
/// whose animation scales are 0, as one started with its animations off
/// has them, reads as Reduce Motion, and TalkBack or VoiceOver on as a
/// screen reader.
///
/// **Then, by form factor** (Ruling 3F-28), each step an `expect` with its
/// reason, the first that fails ending the run:
/// - **A TV, by the D-pad,** on TV-low or the mid class, a 4 GB TV, by its
///   facts (`deviceFactsProvider`), which it checks first and prints as
///   `tv_class`. Left and Right are pressed as a left-to-right page lays them
///   out, which it checks first too: the round runs in English. Back is
///   sky_test's `press`, as Home's screen suite presses it. Focus is judged
///   by stop ids, never by places:
///   1. first focus on the hero, `explore-hero.art`, once it shows, the page
///      at its top; Down to row 1's first card, `explore-tmdb.0.0`, the row
///      whole and the hero rotating above it; on TV-low, no row built past the
///      view (`built_past_view`);
///   2. Up through the hero to the header, on Search, `explore-search`; Right
///      to Filters; OK: the overlay as a side panel; a genre picked, then 7+
///      on Rating's tab; Back applies the draft once. Focus is back on
///      `explore-filters`, the count reads 2, no chip shows, as on any TV (plan
///      3S, decision 12), and each shown row asked once again;
///   3. OK on Filters again; Any rating on Rating's tab, and Back: the count 1;
///   4. Down through the hero to row 1's first card; Right along its 20
///      cards to its end tile; OK opens View all, whose grid shows the row's
///      list with its genre and the row's title; Back returns to the tile;
///   5. Up through the hero to the header, on Search; Left to the source; OK:
///      its picker as a side panel, on the source shown; Down to Anime, OK:
///      Anime mode, focus back on the source; Down through the hero to row 1's
///      first card; OK opens the card's title page: the stand-in's id 3, an
///      OVA, as its TMDB series with no AniList id (`open`: `kind` `series`,
///      `anilist` false; Ruling 3F-37); Back returns to the card;
///   6. focus moved off both defaults first (Ruling 3F-93): from row 1's
///      first card, Down twice and Right six times, to row 3's card 7,
///      `explore-anime.2.6`, the page's offset and the row's both past
///      their starts; then a switch to Library and back through the rail:
///      Anime mode, focus on that card, the remembered one, both offsets
///      as they were read, and no request to either stand-in (`return`);
///   7. Library again; a critical warning on the memory pressure bus
///      (`memoryPressureBusProvider`) drops the feed at once; Explore through
///      the rail comes back fresh at its top, focus on the hero, the mode, the
///      filters and the title language kept.
///
///   A switch through the rail is Back from Explore's page to the rail's
///   Explore item, the TV ladder's first rung, Down to Library and OK.
///   Library, with nothing in it, starts on its first tab; Back to its rail
///   item, Up to Explore and OK bring Explore back.
///
///   Each step mirrors the host case and the ruling it names (3G's device fix
///   2), each case green in a host run, under `test/features/explore/` unless
///   its path is given whole:
///
///   | Step | Host case | Ruling |
///   |---|---|---|
///   | 1. First focus, the top, nothing past the view | "first focus is the hero's art, the page at its top…" (`explore_tv_test.dart:367`); Task 3F-13a's "on TV-low the page builds no row past its view…" (`explore_screen_test.dart:924`) and "the hero asks once the page shows it" (`explore_screen_test.dart:1930`) | 3F-18, 3F-19, 3F-36 |
///   | 2. Up to the header, the overlay, Back applying, the rows asked again | Task 3F-14's "Up from row 1 enters the hero, and Up from the hero enters the header on Search…" (`explore_tv_test.dart:698`); Task 3F-10's "it opens as a sheet on a phone, a 560 dp dialog on a tablet and a desktop, and a 360 dp side panel on a TV…" (`explore_filters_test.dart:359`), "on a TV a tab is chosen after focus rests 150 ms, and OK or Down enters its list (IX-15)" (`explore_filters_test.dart:491`), "Done, Back, Esc and the scrim each apply the draft once" (`explore_filters_test.dart:946`) and "on a TV, focus comes back to explore-filters" (`explore_filters_test.dart:1081`); Task 3F-9's count case, "Filters shows its count above 0, heard as its active filters" (`explore_header_test.dart:362`); Task 3F-13a's "after an apply or a language change, every built row and the hero ask once again…" (`explore_screen_test.dart:1957`) | 3F-11, 3F-15, 3F-19, 3F-36 |
///   | 3. A filter taken off where it was set | Plan 3S's "on a TV no filter and no language brings a chip…" (`explore_screen_test.dart:1699`); Task 3F-10's "Done, Back, Esc and the scrim each apply the draft once" (`explore_filters_test.dart:946`) | 3F-11; plan 3S, decision 12 |
///   | 4. Row 1 to its end tile, View all, Back | Task 3F-14's "each row ends in its end tile…" (`explore_tv_test.dart:908`); Task 3F-12's View all case, "View all opens the row's grid with its filters, its language or title language, and its title" (`explore_rows_test.dart:1378`); Task 3F-4's sources, "page 0 asks the list's page 1 with the target's filters in en-US…" (`test/common/metadata/tmdb_list_grid_source_test.dart:177`), "the title is the target's name, else the row's title…" (`test/common/metadata/tmdb_list_grid_source_test.dart:295`) and "a TmdbListGrid's source is a TmdbListGridSource, equal for an equal target" (`test/common/browse/grid_sources_test.dart:731`) | 3F-3, 3F-4, 3F-17 |
///   | 5. Anime mode by the source's picker, a card opened | Plan 3S's "the header holds the source, Search and Filters…" (`explore_tv_test.dart:804`) and "on a TV the source keeps its focus node through the change of…" (`explore_screen_test.dart:1623`); Task 3F-5's "an AniList series linked to a TMDB series of two seasons opens with no AniList id, as that series opens from anywhere" (`test/common/extensions/title_service_metadata_test.dart:1713`) | 3F-5, 3F-10, 3F-19, 3F-37 |
///   | 6. Off both defaults, then the tab return | Task 3F-14's "a tab return lands on the remembered card, and after a drop on the hero at the top" (`explore_return_test.dart:1048`), whose moves to row 3's card 7 the step makes; Task 3F-13b's "a tab return keeps the mode, each mode's offset and the hero's slide, and asks nothing" (`explore_return_test.dart:481`) | 3F-13, 3F-18, 3F-93 |
///   | 7. The drop | Task 3F-13b's "after a drop Explore comes back fresh at its top…" (`explore_return_test.dart:778`) and "each of the three ways Explore's feed drops forgets it…" (`test/app/shell/current_tab_container_test.dart:1247`); Task 3F-6's "a critical warning while nothing listens drops the feed…" (`test/common/metadata/explore_feed_tmdb_test.dart:1114`) | 3F-12, 3F-18 |
///
/// - **A phone, held upright as Home's screen suite checks it, and a tablet,
///   by touch:**
///   1. Explore by its tab: TMDB mode, the hero on a slide with its backdrop
///      and logo, rows 1 and 2 with their posters;
///   2. a tap on Filters: the overlay, a sheet on a phone and a dialog on a
///      tablet, 560 dp wide; a genre, a year and 7+ picked; Done applies them
///      once; three chips, the count 3, each shown row asked once again. The
///      year is this year, the list's first after Any year;
///   3. a tap on the year chip's ×: the count 2;
///   4. Filters again, the Language tab, Hindi, a tap on the scrim: the
///      Language chip, the rows asked again in Hindi; then Clear, the chip
///      row's, removes genre and rating, and the Language chip stays;
///   5. TMDB's page moved down a little by a drag, the header still in reach,
///      so it has an offset of its own to come back to; a tap on the source,
///      then on Anime in its picker, a sheet on a phone and a popover on a
///      tablet: the Title Lang chip as text, AniList's rows with their covers,
///      the hero on a slide with its fanart;
///   6. a long press on row 1's first card, held as long as the device's
///      Touch and hold delay asks (`InputModality.longPressTimeout`) and
///      300 ms more, through `holdTouch`, which passes a device's pointer
///      events on while it holds (Ruling 3H-51): its menu, a sheet on a phone
///      and a popover on a tablet, with View details first; View details
///      opens the title page as its TMDB title, step 5's series with no
///      AniList id (`open`); Back closes it;
///   7. a tap on row 1's heading: the grid page, the section's titles; Back
///      closes it;
///   8. Anime's page at its top, and the hero turned, within 20 s, from the
///      slide step 5 ended on and from its first, which a hero built
///      afresh starts on; then the page dragged down until under half of
///      the hero shows, which holds its slide, neither of those; a tap on
///      Library, then on Explore: Anime mode, the offset and the hero's
///      slide kept, and no request to either stand-in;
///   9. a tap on the source, the header brought into view first, and on Movies
///      & Shows: TMDB mode at its own offset, step 5's, the Language chip still
///      shown;
///   10. on a phone alone, held upright: a scroll down Explore shrinks the
///      bottom pill, a scroll up restores it, and a sideways scroll of row 1
///      changes nothing (`pill`; HOME-28, R3-65; Ruling 3F-33, I7).
///
///   Back is the system's, `handlePopRoute()`, which the app takes. A drag
///   the suite measures by is held still before it lets go, so no fling
///   carries the page on.
/// - **macOS, by the pointer and keys,** at the app's default window,
///   1,280 × 720, a large one, Reduce Motion and VoiceOver off as on every
///   target:
///   1. the hero shows previous, next and its pause toggle, and no queue,
///      which is Home's;
///   2. a hover over row 1's first card shows its hover line, the type
///      word a film list's (`movie`; Ruling 3F-39, N11), the year and
///      the rating, `Movie · <year> · ★ <rating>`, and its ⋯;
///   3. a right click opens its menu at the pointer, View details first;
///      Esc, sent as 3G's `macEsc` sends it, closes it, and opens nothing;
///   4. Filters opens the overlay as a 560 dp dialog; a genre picked; Esc,
///      sent the same way, applies it;
///   5. a click on the source and on Anime in its popover, the page then
///      scrolled down by the wheel, so the offset kept is not the top; then a
///      click on Library and on Explore: Anime mode and the offset kept, and no
///      request.
///
///   Esc reaches the app as a Mac delivers it (Ruling 3G-136): the key, then,
///   when the framework leaves it to the platform with a field focused, the
///   `cancelOperation:` that macOS's text input sends that field ([macEsc];
///   Ruling 3F-33, M17).
///
///   Each touch and macOS step maps to a named host case too (Ruling 3F-33,
///   M11), under `test/features/explore/` unless its path is given whole:
///
///   | Step | Host case | Ruling |
///   |---|---|---|
///   | Touch 1. TMDB mode, the hero, rows 1 and 2 | Task 3F-13a's "the page is the hero with the header and the chips over it…" (`explore_screen_test.dart:629`) and "the hero asks once the page shows it" (`explore_screen_test.dart:1930`); Task 3F-11's TMDB slide case, "a TMDB slide shows its title in en-US, the backdrop, the details' logo…" (`explore_hero_test.dart:513`) | 3F-16, 3F-18, 3F-36 |
///   | Touch 2. Filters by a tap, Done, three chips, the rows asked again | Task 3F-10's "it opens as a sheet on a phone, a 560 dp dialog on a tablet and a desktop…" (`explore_filters_test.dart:359`) and "Done, Back, Esc and the scrim each apply the draft once" (`explore_filters_test.dart:946`); Task 3F-9's count case (`explore_header_test.dart:362`); Task 3F-13a's "after an apply or a language change, every built row and the hero ask once again…" (`explore_screen_test.dart:1957`) | 3F-11, 3F-15, 3F-36 |
///   | Touch 3. A chip's × | Task 3F-9's "a chip's × removes its filter and moves focus to the next chip…" (`explore_header_test.dart:755`) | 3F-15 |
///   | Touch 4. Hindi by the scrim, then Clear | Task 3F-10's "Done, Back, Esc and the scrim each apply the draft once" (`explore_filters_test.dart:946`) and "Clear empties the draft's genre, year and rating, never a language" (`explore_filters_test.dart:1039`); Task 3F-6's "setLanguage writes the preference, and another code is a new generation…" (`test/common/metadata/explore_feed_tmdb_test.dart:937`); Task 3F-13a's ask case (`explore_screen_test.dart:1957`); and for the chip row's Clear, which the step taps, Task 3F-9's "Clear shows while a filter is set, and leaves both languages" (`explore_header_test.dart:897`) and the controller's "clearFilters empties genre, year and rating and leaves both languages" (`explore_controller_test.dart:854`) | 3F-10, 3F-11, 3F-36 |
///   | Touch 5. Anime mode by a tap | Plan 3S's "a pick closes it and shows that source…" (`explore_source_picker_test.dart:185`); Task 3F-9's "the Title Lang chip is text…" (`explore_header_test.dart:843`); Task 3F-11's Anime slide case, "an Anime slide shows its title in the title language, the fanart else the banner…" (`explore_hero_test.dart:636`) | 3F-15, 3F-16; plan 3S, decision 10 |
///   | Touch 6. A long press, View details | Task 3F-12's "a card's menu offers View details and the bookmark…" (`explore_rows_test.dart:1184`); Task 3E-5's "showCardActions opens the kit's menu, at the pointer on a desktop and a tablet, as a sheet on a phone and a side panel on a TV…" (`test/common/browse/card_actions_test.dart:385`), its tablet arm, a popover, Task 3F-17's fix round's; Task 3E-5's grid page case, "a card's long press, right click and ⋯ open its menu: View details opens its title…" (`test/features/browse/grid_page_test.dart:3625`); Task 3F-5's two-season case (`test/common/extensions/title_service_metadata_test.dart:1713`) | 3F-5, 3F-6, 3F-37 |
///   | Touch 7. View all | Task 3F-12's "View all opens the row's grid with its filters, its language or title language, and its title" (`explore_rows_test.dart:1378`); Task 3F-4's sources, "page 0 asks the section's page 1 with the target's genre, year and minScore…" (`test/common/metadata/anilist_section_grid_source_test.dart:165`), "the title is the target's name, else the row's title…" (`test/common/metadata/anilist_section_grid_source_test.dart:292`) and "an AniListSectionGrid's source is an AniListSectionGridSource, equal for an equal target" (`test/common/browse/grid_sources_test.dart:824`) | 3F-4, 3F-17 |
///   | Touch 8. The hero turned, then the tab return | Task 3F-13b's "a tab return keeps the mode, each mode's offset and the hero's slide, and asks nothing" (`explore_return_test.dart:481`) | 3F-13, 3F-18 |
///   | Touch 9. TMDB mode at its own offset | Task 3F-13a's "each mode keeps its own offset, through a switch and back" (`explore_screen_test.dart:1482`) | 3F-18 |
///   | Touch 10. The pill, on a phone | Task 3F-13b's "phonePortrait: a scroll down Explore shrinks the bottom pill…" (`explore_screen_test.dart:2102`) | 3F-33 |
///   | macOS 1. Previous, next and the pause toggle | Plan 3S's "on a large window previous, next and the pause toggle show…" (`explore_hero_test.dart:1563`) | 3F-16 |
///   | macOS 2. The hover line and ⋯ | Task 3F-12's "on a desktop a TMDB card's hover line reads…" (`explore_rows_test.dart:1256`); Task 3F-17's fix round's "on a desktop a pointer over a TMDB card shows its ⋯, More options, with its hover line" (`explore_rows_test.dart:1340`) | 3F-17, 3F-20 |
///   | macOS 3. A right click's menu, closed by Esc | Task 3F-12's "a card's menu offers View details and the bookmark…" (`explore_rows_test.dart:1184`); Task 3E-5's "showCardActions opens the kit's menu, at the pointer on a desktop and a tablet…" (`test/common/browse/card_actions_test.dart:385`); Task 3E-5's grid page case, "a card's long press, right click and ⋯ open its menu…" (`test/features/browse/grid_page_test.dart:3625`) | 3F-17 |
///   | macOS 4. The dialog, applied by Esc | Task 3F-10's "it opens as a sheet on a phone, a 560 dp dialog on a tablet and a desktop…" (`explore_filters_test.dart:359`) and "Done, Back, Esc and the scrim each apply the draft once" (`explore_filters_test.dart:946`) | 3F-11 |
///   | macOS 5. Anime mode, then the return | Task 3F-13b's "a return after the other mode was chosen shows that mode, at its own offset" (`explore_return_test.dart:717`) and its tab return case (`explore_return_test.dart:481`) | 3F-13, 3F-18 |
///
/// **What a request is:** one that either stand-in received, TMDB's or
/// AniList's and ani.zip's (`ExploreSteps.requests`); the art is the poster
/// server's, and counts for nothing. A tab return asks for none: the feed
/// keeps what landed (Ruling 3F-13). "Each shown row asked once again" is
/// judged on TMDB's list requests since the apply, once every built row and
/// the hero have landed ([_Run._expectAskedAgain]): each is discover's with
/// the filters, in the Explore language's part, its titles in en-US; the
/// list of each built row is among them, by its path and its sort, but for
/// rows 2 and 5, which are gone while a filter or a language narrows the
/// page; so is each the hero reads (plan 3S, decisions 16 and 18); and there
/// are no more, as one request serves a row and the hero. A failure names the
/// paths and the sorts, never a query, which holds the key.
///
/// **The state is read to check, never to drive,** and only while Explore is
/// built: Explore's view (`exploreControllerProvider`), which a read with
/// Explore gone would build afresh, and its feed (`exploreFeedProvider`),
/// which the drop's step hears through a weak listener alone while Explore
/// is away, so that nothing the suite does keeps it. Every wait is bounded
/// and names what it waited for, with where focus stands, and each looks
/// again every 100 ms, pumping (`pumpUntil`).
///
/// **The key scan** (Rulings 3F-30 and 3H-47): in the `finally`, whatever the
/// run found, before the line prints and before the clean-up, the files under
/// the app's support folder that hold TMDB's stand-in's made-up key are
/// counted, every file read, executables included (`filesHolding`'s default,
/// `skipExecutables: false`), for the line's `key_files`. Nothing prints the
/// key, and nothing names a file that holds it.
///
/// **At the run's end,** on a run that passed its steps, the same count is
/// judged, as SEARCH-SCREEN's end judges it ([_Run._expectKeyInNoFile]):
/// any but 0 fails the run, its reason giving the count alone, never a
/// path, a match or the made-up key, and a count that fails fails it too,
/// with a reason of its own.
///
/// **The line,** printed in the `finally` as JSON, each figure recorded the
/// moment it is measured, null for a step not reached and `"na"` for a target
/// with no step for it (Ruling 3F-28):
///
/// ```
/// EXPLORE-SCREEN {"form":…,"tv_class":…,"tmdb":{"rows":…,"hero":…},"filters":{"count":…,"requests":…},"language":{"chip":…,"requests":…},"anime":{"rows":…,"title_lang":…},"open":{"kind":…,"anilist":…},"grid":{"items":…},"return":{"requests":…,"focus":…,"offset_kept":…,"fresh_after_drop":…},"pill":{"shrunk":…,"restored":…,"sideways_kept":…},"built_past_view":…,"key_files":…}
/// ```
///
/// - `form`: the target, `tv`, `phone`, `tablet` or `macos`;
/// - `tv_class`: a TV's RAM class by its facts, `low` or `mid`;
/// - `tmdb`: TMDB's rows shown as its first step ends, and the hero's slides,
///   5;
/// - `filters`: the count Filters reads as the apply lands, 2 on a TV, 3 by
///   touch and 1 on macOS, and TMDB's list requests the apply asked;
/// - `language`: by touch, whether the Language chip reads Hindi, and TMDB's
///   list requests the change asked;
/// - `anime`: Anime's rows shown as Anime mode is checked, and by touch
///   whether the Title Lang chip shows as text;
/// - `open`: the kind the Anime card opens as, `series`, and whether its item
///   holds an AniList id, false: false, not absent, so that null still means
///   a step not reached (Ruling 3F-37). On a TV and by touch;
/// - `grid`: the View all's grid's items, on a TV and by touch;
/// - `return`: the requests either stand-in received across the tab return,
///   0; on a TV the stop focus came back to, `explore-anime.2.6`, row 3's
///   card 7, where step 6 moved it (Ruling 3F-93); whether the offsets were
///   kept, on a TV the page's and row 3's, both, elsewhere the page's; and
///   on a TV whether Explore came back fresh after the drop;
/// - `pill`: on a phone alone, whether the scroll down shrank the bottom
///   pill, the scroll up restored it, and the sideways scroll kept the page
///   and the pill as they were (Ruling 3F-33, I7);
/// - `built_past_view`: on TV-low, the rows built past the view as the first
///   step ends, 0;
/// - `key_files`: the files that hold the made-up key, 0; null with no app or
///   no servers started, or when the count failed, which an `EXPLORE_SCREEN`
///   line names by its type.
///
/// **The end,** in a `finally`, whatever the run found (Ruling 3F-28): the
/// key's files counted, the line printed, then `ExploreSteps.reset`, which
/// writes Explore's mode, language and title language back to TMDB, en-US
/// and English, so that no later suite on the same install starts in Anime
/// mode, then `ExploreSteps.close`, which stops the servers. None throws:
/// what the suite could not count is printed as an `EXPLORE_SCREEN` line by
/// its type alone, and what `ExploreSteps` could not take back or stop as its
/// own `PERF_EXPLORE` line. Its timeout is 15 minutes.
///
/// **CI's smoke legs leave it out,** as they leave `integration_test/home/`
/// and `integration_test/search/` out (Rulings 3D-21, 3G-114 and 3F-28): it
/// needs a fresh install of the preview app, its own servers and the app's
/// own data, and those legs share one install, on desktops that
/// `expectPreviewApp` refuses besides. `.github/workflows/ci.yml`'s four
/// `find` lists name `integration_test/explore/` beside them, and
/// `test/platform/workflow_channels_test.dart` pins it.
///
/// **Running it,** as the exit's round runs it (Ruling 3F-32): on the final
/// tree, one target at a time, each on a fresh install of the preview app, on
/// a quiet host, every run under the round's watchdog
/// (`.superpowers/sdd/3d-home-data/guard-lib.sh`'s `guarded`, its stall
/// 240 s for `flutter test`), the logs kept in
/// `.superpowers/sdd/3f-explore/round/`. No define names a TMDB key: TMDB's
/// client is the stand-in's, with its made-up key. Every server is in the
/// suite's own process, so nothing is served from the Mac:
///
/// ```
/// D='--flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true'
/// ```
///
/// 1. **macOS** (`-d macos`), any preview app quit first, since a running
///    one's single-instance lock takes the run's start (OV3:1883), under the
///    preview-data guard, at the app's default window, Reduce Motion and
///    VoiceOver off, with neither the 1080p wrapper nor
///    `--keep-app-running`. The suite keeps the display awake while it runs
///    (`keepAwake`):
///
///    ```
///    flutter test integration_test/explore/explore_screen_test.dart -d macos $D
///    ```
///
/// 2. **The TV emulator** (`-d SERIAL`) at 1080p through
///    `tool/perf/at_1080p.sh`, with `--no-uninstall`, the preview app
///    uninstalled before the run and after it, as it boots, TV-low
///    (`"tv_class":"low"`), its animations on, at scale 1, and TalkBack
///    off: the window, transition and animator scales each 1, never 0, as
///    an emulator started with its animations off has them (`adb -s
///    SERIAL shell settings put global window_animation_scale 1`,
///    and the same for `transition_animation_scale` and
///    `animator_duration_scale`):
///
///    ```
///    adb -s SERIAL uninstall dev.akash.skystream.preview
///    bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/explore/explore_screen_test.dart -d SERIAL --no-uninstall $D
///    adb -s SERIAL uninstall dev.akash.skystream.preview
///    ```
///
/// 3. **The same TV as 4 GB,** booted with `-memory 4096`, the mid class,
///    its animations on, at scale 1, and TalkBack off, as in 2, the same
///    three lines (`"tv_class":"mid"`).
/// 4. **The tablet emulator,** then 5. **the phone emulator,** each alone,
///    its serial as `SERIAL`, its animations on, at scale 1, and
///    TalkBack off, as in 2, the same without the wrapper, the phone held
///    upright with auto-rotate off:
///
///    ```
///    adb -s SERIAL uninstall dev.akash.skystream.preview
///    flutter test integration_test/explore/explore_screen_test.dart -d SERIAL --no-uninstall $D
///    adb -s SERIAL uninstall dev.akash.skystream.preview
///    ```
///
/// `SKYSTREAM_NO_BACKGROUND_UPDATES` keeps the app's own update pass quiet.
///
/// **Opt-in steps for the device round** (Task 3F-18; Rulings 3F-95 and
/// 3F-96), each driven by one of the round's scripts, under
/// `.superpowers/sdd/3f-explore/`, and run only in a build that passes its
/// define. A run takes one at most: the start, then that step alone, in place
/// of the form factor's steps, then the run's end as ever, the line above
/// null where the step measures nothing. Both defines at once, or one on a
/// form it isn't for, fail the run as it starts, naming them:
///
/// | Define | Runs on | Script |
/// |---|---|---|
/// | `--dart-define=EXPLORE_SCREEN_COVERED_DROP=true` | a TV, a phone held upright | `device/covered-drop.sh` |
/// | `--dart-define=EXPLORE_SCREEN_CAPTURE=true` | a TV, left to right | `device/capture.sh` |
///
/// Each stage prints one line of counts, stop ids, offsets and flags alone,
/// then holds the screen for the round's screenshot and what the round does
/// next, 6 s in the covered drop and 3 s in the capture
/// (`integration_test/support/round_steps.dart`, shared with Home's suite).
///
/// - **The covered drop** (Rulings 3F-82 and 3F-85): a card's title page over
///   Explore, the one cover it takes (Ruling 3F-96), and the round's trim, a
///   critical memory warning, under it. On a TV the card is row 3's card 7,
///   `explore-tmdb.2.6`, reached as step 6 reaches Anime's; on a phone row 2's
///   first, `explore-tmdb.1.0`, the page dragged 300 dp down first. The suite
///   waits up to 120 s for the drop, and 30 s for each turn of the phone:
///
///   | Line | What the suite has checked | What the round does at it |
///   |---|---|---|
///   | `EXPLORE-SCREEN {"covered":"ready","focus":…,"cover":"title","requests":…}` | the title page is on top and loaded, and the feed is heard from here; `requests` is what both stand-ins have received | a screenshot; on a TV, `dumpsys meminfo`; then `am send-trim-memory dev.akash.skystream.preview RUNNING_CRITICAL`, again every 0.5 s while it is refused, never once it is taken |
///   | `EXPLORE-SCREEN {"covered":"dropped","cover":"title","requests":0}` | the feed dropped, and 3 s on the title page is still on top, Explore built afresh under it, and nothing asked: no row or hero heard past idle since the drop, and no request | on a TV, `dumpsys meminfo` and a screenshot; on a phone, a screenshot, then the phone turned on its side (`user_rotation 1`) |
///   | `EXPLORE-SCREEN {"covered":"turned","requests":0}` | on a phone, on its side: the title page still on top, and nothing asked | a screenshot, then the phone turned upright (`user_rotation 0`) |
///   | `EXPLORE-SCREEN {"covered":"upright","requests":0}` | on a phone, upright again: the same | a screenshot |
///   | `EXPLORE-SCREEN {"covered":"back","focus":…,"offset":…,"requests":…}` | nothing asked up to the suite's own Back; then Explore at its top, as Back first shows it and at rest (`offset`), its feed built again and row 1 asked afresh; on a TV alone `focus`, on `explore-hero.art`; `requests` counts from Back and isn't judged: 0 is what the app's HTTP cache gives, which answers what was asked before the drop | on a TV, `dumpsys meminfo` and a screenshot; on a phone, a screenshot |
///   | `EXPLORE-SCREEN {"covered":"return","focus":…,"offset_kept":true,"rail_kept":true,"requests":0}` | after a walk to row 3's card 5, on a phone another 300 dp, then Library and back: the page's offset kept and nothing asked, no state of the feed heard and no request; on a TV alone `focus`, on `explore-tmdb.2.4`, and `rail_kept`, row 3's offset | a screenshot |
///
/// - **The capture** (Ruling 3F-79), every row of TMDB mode landed, focus on
///   row 1's first card and the page at rest, each place in dp from the left
///   edge. The round takes a screenshot at each line, and the suite checks the
///   line's figures after its hold, so the screenshot shows a stage that fails
///   too:
///
///   | Line | What the suite checks |
///   |---|---|
///   | `EXPLORE-SCREEN {"capture":"rows","dir":"ltr","header_start":…,"title_start":…,"card_start":…,"pill_end":…}` | the header's source, row 1's title and its first card each start at 88, the card clear of the rail's pill |
///   | `EXPLORE-SCREEN {"capture":"scrolled","rail_offset":…,"card0_start":…,"card0_built":true}` | Right along row 1 until it scrolls: its first card, still built, starts under the pill |
///   | `EXPLORE-SCREEN {"capture":"hero","focus":…,"ring_start":…,"pill_end":…}` | Up from the row is the hero's art, `explore-hero.art`; where its focus ring starts is recorded for the owner's eye, not judged |
///
/// Each step mirrors these host cases, under `test/features/explore/` unless
/// its path is given whole, 3F-82's rulings I1 to I3 among them:
///
/// | Step | Host case |
/// |---|---|
/// | The covered drop, on a TV | "a title page pushed over Explore cuts its requests, and Back asks them again" (`explore_return_test.dart:559`); "after a drop under a title page, a covered resize and a covered text size ask nothing, and Back asks each row once" (`explore_return_test.dart:649`); "on a TV, after a drop under a title page and Back, a walk to a card, then a tab return: the card and the place kept" (`explore_return_test.dart:962`); "each of the three ways Explore's feed drops forgets it…" (`test/app/shell/current_tab_container_test.dart:1247`); "the levels: 10, 15, 60 and 80 are critical…" (`test/common/lifecycle/memory_pressure_test.dart:391`), 15 being `RUNNING_CRITICAL` |
/// | The covered drop, on a phone | "while a title page covers Explore, a resize and a new locale ask nothing, and Back asks only what the cover cut" (`explore_return_test.dart:604`); `explore_return_test.dart:624` again; "after a drop under a title page and Back, a tab return keeps the place reached after Back" (`explore_return_test.dart:875`) |
/// | The capture | "on a TV inside the shell's chrome, each row state's first stop sits on the header's line, in both directions" (`explore_screen_test.dart:774`); "Up from row 1 enters the hero…" (`explore_tv_test.dart:698`) |
// The printed line is the report, and what could not be counted is printed.
// ignore_for_file: avoid_print
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FormFactor,
        InputModality,
        NfArtwork,
        NfButton,
        NfDialogSurface,
        NfHero,
        NfHeroQueue,
        NfHeroSlide,
        NfIconButton,
        NfIcons,
        NfInputChip,
        NfInteractive,
        NfMenuRow,
        NfPagePill,
        NfPopoverSurface,
        NfPosterCard,
        NfPosterGrid,
        NfRail,
        NfSheetSurface,
        NfTvPanelSurface,
        WindowClass,
        tvPx;
import 'package:sky_core/sky_core.dart'
    show
        AniListSectionGrid,
        AniListTitle,
        GridTarget,
        MemoryPressureLevel,
        MultimediaContentType,
        RamClass,
        TmdbKind,
        TmdbListGrid;
import 'package:sky_data/sky_data.dart' show TmdbList;
import 'package:sky_test/sky_test.dart'
    show filesHolding, findStop, focusedStopId, press;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/title_service.dart' show TmdbOrigin;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show
        ExploreAniListItem,
        ExploreAniListSlide,
        ExploreFeedDropped,
        ExploreFeedLive,
        ExploreFeedState,
        ExploreHeroIdle,
        ExploreHeroLoading,
        ExploreHeroShown,
        ExploreRowEmpty,
        ExploreRowIdle,
        ExploreRowLoading,
        ExploreRowShown,
        exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart'
    show
        ExploreFilters,
        ExploreMode,
        exploreHasTmdbRow,
        kExploreAnimeRows,
        kExploreDefaultLanguage,
        kExploreLanguages,
        kExploreRowItems,
        kExploreTmdbRows;
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/features/explore/application/explore_view_state.dart'
    show ExplorePage, ExploreRowView;
import 'package:skystream/features/explore/explore.dart' show ExploreScreen;
import 'package:skystream/features/explore/presentation/explore_header.dart'
    show ExploreHeader;
import 'package:skystream/features/explore/presentation/explore_header_layout.dart'
    show exploreFiltersStop;
import 'package:skystream/features/explore/presentation/explore_hero.dart'
    show ExploreHero;
import 'package:skystream/features/explore/presentation/explore_rows.dart'
    show ExploreRowSlot;
import 'package:skystream/features/library/library.dart' show LibraryScreen;
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;
import 'package:skystream/features/title/title.dart'
    show TitleScreen, titlePageOf;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

import '../perf/support/explore_steps.dart' show ExploreSteps;
import '../support/device_steps.dart' show holdTouch, keepAwake;
import '../support/explore_suite_steps.dart';
import '../support/plain_app.dart' show expectPreviewApp;
import '../support/round_steps.dart' show CoveredDrop, TvCapture, expectOptIn;
import '../support/suite_steps.dart' show cornerGap, SuiteSteps;

/// What each line about what the suite could not count starts with.
const _undo = 'EXPLORE_SCREEN';

/// How long a wait looks before it looks again.
const _step = Duration(milliseconds: 100);

/// How long a step that must ask nothing waits once it has ended before the
/// requests are counted, and how long an apply's step waits once the page is
/// at rest before its requests are judged: a call started a microtask on is
/// well within it.
const _quiet = Duration(seconds: 3);

/// Two offsets, or two edges, are the same within this, in dp.
const _slack = 0.5;

/// How long focus is waited for after a press or a return.
const _focusBound = Duration(seconds: 10);

/// How long a mode's built rows and its hero are waited for, as
/// `ExploreSteps.landBound`.
const _landBound = Duration(seconds: 30);

/// How long the hero's art, and a title page's load, are waited for.
const _openBound = Duration(seconds: 60);

/// How long the hero is given to turn its slide: its dwell is 5 s, and a
/// turn waits for the incoming backdrop.
const _rotationBound = Duration(seconds: 20);

/// How long an offset, a page's or a rail's, must hold still to be read, and
/// how long that is waited for.
const _stillFor = Duration(milliseconds: 400);
const _stillBound = Duration(seconds: 10);

/// The most presses a move through the hero takes: its art, its action, and
/// the stop beyond.
const _heroPresses = 4;

/// The hero's one stop on a TV, its card's, where a TV enters Explore (plan
/// 3S, decisions 6 and 13).
const _heroStop = 'explore-hero.art';

/// The header's Search, where Up from the hero enters the header (plan 3S,
/// decision 13).
const _searchStop = 'explore-search';

/// Rating's row for 7+: Any rating, then 5+ to 9+ stars.
const _sevenPlus = 3;

/// The Anime card step 5 opens (Ruling 3F-37): AniList's stand-in's id 3, an
/// OVA, the first of trending's order, linked to a series of two seasons.
const _animeCard = 3;

/// How far TMDB's page is dragged before Anime mode is chosen by touch, in
/// dp: a drag less the touch slop moves the page, and the header's source
/// stays in reach.
const _nudge = 40.0;

/// The least room a tap on the scrim needs above the overlay, in dp: what a
/// dialog that fills its room leaves a tablet, whose status bar is 24 dp high
/// and whose dialogs keep 24 dp clear of it.
const _scrimRoom = 48.0;

/// How far past its middle a drag carries the hero above the view's top,
/// in dp, so that under half of it shows, less the touch slop.
const _pastHalf = 48.0;

/// How many half views a page or a list is scrolled on at most to build what
/// is sought.
const _scrollSteps = 20;

/// How far the wheel scrolls Anime's page on macOS, in dp.
const _wheelBy = 200.0;

/// What the line gives a figure its target has no step for: never null,
/// which is a step not reached.
const _notApplying = 'na';

/// The paths of TMDB's lists at its stand-in (`tmdb_lists.dart`, Ruling
/// 3A-15): discover's two and the five direct ones.
const _listPaths = {
  '/3/discover/movie',
  '/3/discover/tv',
  '/3/trending/all/day',
  '/3/trending/tv/week',
  '/3/movie/now_playing',
  '/3/tv/on_the_air',
  '/3/tv/airing_today',
};

/// The opt-in steps for the device round (the header's part of that name),
/// each off unless the build passes its define: a run takes one, the start
/// then that step, in the flow's place.
const _coveredDrop = bool.fromEnvironment('EXPLORE_SCREEN_COVERED_DROP');
const _capture = bool.fromEnvironment('EXPLORE_SCREEN_CAPTURE');

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    "Explore's screen: TMDB's and AniList's stand-ins, driven by a TV's "
    "D-pad, a phone's and a tablet's touch, and macOS's pointer and keys: "
    'the hero, the filters and their chips, a language, Anime mode and its '
    'Title Lang chip, a card opened, View all, a tab return that asks '
    "nothing, a drop that comes back fresh, and a phone's pill",
    (tester) async {
      // The EXPLORE-SCREEN line's figures, in its order: null for a step not
      // reached, "na" for one its target has no step for.
      final line = <String, Object?>{
        'form': null,
        'tv_class': null,
        'tmdb': <String, Object?>{'rows': null, 'hero': null},
        'filters': <String, Object?>{'count': null, 'requests': null},
        'language': <String, Object?>{'chip': null, 'requests': null},
        'anime': <String, Object?>{'rows': null, 'title_lang': null},
        'open': <String, Object?>{'kind': null, 'anilist': null},
        'grid': <String, Object?>{'items': null},
        'return': <String, Object?>{
          'requests': null,
          'focus': null,
          'offset_kept': null,
          'fresh_after_drop': null,
        },
        'pill': <String, Object?>{
          'shrunk': null,
          'restored': null,
          'sideways_kept': null,
        },
        'built_past_view': null,
        'key_files': null,
      };
      // bootstrap()'s error capture replaces both, and the binding checks
      // them as the test body ends, before any tear-down: they are put back
      // last.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      ExploreSteps? steps;
      ProviderContainer? app;
      keepAwake();
      try {
        // Before the app's own data is opened: the preview app's alone, never
        // the production app's.
        await expectPreviewApp();
        final served = steps = await ExploreSteps.serve();
        final container = app = await startRealApp(tester, served.overrides);
        await _Run(tester, container, served, line).run();
      } finally {
        // Counted before the line prints and before anything is taken back,
        // whatever the run found (Ruling 3F-30). None of these throws.
        line['key_files'] = _keyFilesOf(app, steps);
        print('EXPLORE-SCREEN ${jsonEncode(line)}');
        if (app != null) await steps?.reset(app);
        await steps?.close();
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

/// The run's steps, over the app's container and `ExploreSteps`' servers.
/// Each records its figures in the line the moment it measures them.
final class _Run with SuiteSteps, ExploreSuiteSteps {
  _Run(this.tester, this.container, this.steps, this.line);

  @override
  final WidgetTester tester;
  @override
  final ProviderContainer container;
  final ExploreSteps steps;

  /// The EXPLORE-SCREEN line.
  final Map<String, Object?> line;

  late final Map<String, Object?> _tmdbFigures = _partOf('tmdb');
  late final Map<String, Object?> _filtersFigures = _partOf('filters');
  late final Map<String, Object?> _languageFigures = _partOf('language');
  late final Map<String, Object?> _animeFigures = _partOf('anime');
  late final Map<String, Object?> _openFigures = _partOf('open');
  late final Map<String, Object?> _gridFigures = _partOf('grid');
  late final Map<String, Object?> _returnFigures = _partOf('return');
  late final Map<String, Object?> _pillFigures = _partOf('pill');

  /// The form factor the shell is laid out for, and so the driver.
  @override
  late final SuiteForm suiteForm;

  /// Whether the TV is TV-low (`DeviceFacts.isTvLow`), where the page builds
  /// nothing past its view; read on a TV alone ([_expectTvClass]).
  late final bool _tvLow;

  /// TMDB's offset as Anime mode was chosen by touch, which TMDB mode comes
  /// back at in step 9.
  double? _tmdbOffset;

  /// The slide Anime's hero showed as touch step 5 ended, which step 8 waits
  /// for it to turn from before its switch.
  String? _animeSlide;

  /// The app's strings, in the device's language: what the chips, the hero's
  /// queue, the hover line and the menus say.
  late final AppLocalizations _l10n = AppLocalizations.of(
    tester.element(find.byType(AppShell)),
  )!;

  /// The line's group of figures [name].
  Map<String, Object?> _partOf(String name) =>
      line[name]! as Map<String, Object?>;

  /// The start's last steps, then the form factor's, or in their place the
  /// opt-in step the build's define asks for; then, on a run that
  /// passed them, no file holding the made-up key ([_expectKeyInNoFile]).
  Future<void> run() async {
    suiteForm = formDriven();
    line['form'] = suiteForm.name;
    _markNotApplying();
    expectOptIn(
      'EXPLORE_SCREEN',
      coveredDrop: _coveredDrop,
      capture: _capture,
      form: suiteForm.name,
    );
    expectMotionAndNoReader();
    if (suiteForm == SuiteForm.tv) {
      _expectTvClass();
      _expectLeftToRight();
    }
    if (suiteForm == SuiteForm.phone) expectUpright();
    if (suiteForm == SuiteForm.macos) _expectLargeWindow();
    await openExplore();
    if (_coveredDrop) {
      if (suiteForm == SuiteForm.tv) {
        await _tvCoveredDrop();
      } else {
        await _phoneCoveredDrop();
      }
    } else if (_capture) {
      await _tvCapture();
    } else {
      switch (suiteForm) {
        case SuiteForm.tv:
          await _tv();
        case SuiteForm.phone:
        case SuiteForm.tablet:
          await _touch();
        case SuiteForm.macos:
          await _macos();
      }
    }
    _expectKeyInNoFile();
  }

  /// Writes "na" for each figure of the line that the target has no step for
  /// (Ruling 3F-28), so a null always reads as a step not reached: off a TV
  /// there is no class, no remembered card, no drop and no lever 1; the
  /// language is touch's step; the pill a phone's; macOS opens no card and no
  /// View all; and neither it nor a TV, which has no chips, reads a Title Lang
  /// chip.
  void _markNotApplying() {
    if (suiteForm != SuiteForm.tv) {
      line['tv_class'] = _notApplying;
      line['built_past_view'] = _notApplying;
      _returnFigures['focus'] = _notApplying;
      _returnFigures['fresh_after_drop'] = _notApplying;
    }
    if (suiteForm != SuiteForm.phone && suiteForm != SuiteForm.tablet) {
      _languageFigures['chip'] = _notApplying;
      _languageFigures['requests'] = _notApplying;
    }
    if (suiteForm != SuiteForm.phone) {
      _pillFigures['shrunk'] = _notApplying;
      _pillFigures['restored'] = _notApplying;
      _pillFigures['sideways_kept'] = _notApplying;
    }
    if (suiteForm == SuiteForm.tv || suiteForm == SuiteForm.macos) {
      _animeFigures['title_lang'] = _notApplying;
    }
    if (suiteForm == SuiteForm.macos) {
      _openFigures['kind'] = _notApplying;
      _openFigures['anilist'] = _notApplying;
      _gridFigures['items'] = _notApplying;
    }
  }

  /// A TV's steps are TV-low's or the mid class's, a 4 GB TV's, by the
  /// device's facts (Ruling 3F-32): the round runs the TV emulator as it
  /// boots, TV-low, and booted with `-memory 4096`, the mid class. The class
  /// goes in the line as `tv_class`, recorded before it is judged. Nothing
  /// past the view is TV-low's alone ([_tvLow]), so `built_past_view` is
  /// "na" on the mid class.
  void _expectTvClass() {
    final facts = container.read(deviceFactsProvider);
    line['tv_class'] = facts.ramClass.name;
    expect(
      facts.isTv &&
          (facts.ramClass == RamClass.low || facts.ramClass == RamClass.mid),
      isTrue,
      reason:
          "a TV's steps are TV-low's or the mid class's (Ruling 3F-32), and "
          'this TV is of the ${facts.ramClass.name} class, '
          '${facts.totalRamMb} MB: run on the TV emulator at 1080p, as it '
          'boots or booted with -memory 4096',
    );
    _tvLow = facts.isTvLow;
    if (!_tvLow) line['built_past_view'] = _notApplying;
  }

  /// A TV's steps press Left and Right as a left-to-right page lays them out:
  /// the round runs in English. An app that reads right to left fails here,
  /// before any press, naming it.
  void _expectLeftToRight() {
    expect(
      Directionality.of(tester.element(find.byType(AppShell))),
      TextDirection.ltr,
      reason:
          "a TV's steps press Left and Right as a left-to-right page lays "
          'them out: run the device in a left-to-right language, as the '
          "round's English",
    );
  }

  /// macOS's steps need the app's default window, a large one, where the
  /// hero shows previous, next and its pause toggle.
  void _expectLargeWindow() {
    final form = FormFactor.of(tester.element(find.byType(AppShell)));
    expect(
      form.window,
      WindowClass.large,
      reason:
          "the app's default window, 1,280 × 720 (desktop_window.dart), is a "
          'large one: ${form.windowSize}',
    );
  }

  // -- A TV -------------------------------------------------------------------

  /// A TV's steps, by the D-pad, on TV-low or the mid class
  /// ([_expectTvClass]), each mirroring the host case and the ruling the
  /// header's table names.
  Future<void> _tv() async {
    await _tvFirstFocus();
    await _tvFilters();
    await _tvFilterOff();
    await _tvViewAll();
    await _tvAnime();
    await _tvReturn();
    await _tvDrop();
  }

  /// Step 1: first focus on the hero once it shows a slide, the page at its top
  /// (plan 3S, decision 13); then Down to row 1's first card, which brings the
  /// row in whole and no further, the hero rotating above it (Rulings 3F-18 and
  /// 3F-19); on TV-low no row built past the view (lever 1).
  Future<void> _tvFirstFocus() async {
    const card = 'explore-tmdb.0.0';
    await until(
      () =>
          _heroShown(ExploreMode.tmdb) &&
          _shownSlide() != null &&
          focusedStopId() == _heroStop,
      "the hero's slides, asked once the page shows it (Ruling 3F-36), and "
      'first focus on it (plan 3S, decision 13)',
      within: _openBound,
    );
    await until(
      () => _rowShown(ExploreMode.tmdb, 0),
      "TMDB's row 1 shown under it",
    );
    expect(
      exploreOffset(ExploreMode.tmdb),
      moreOrLessEquals(0, epsilon: _slack),
      reason: 'focus on the hero keeps the page at its top (Ruling 3F-18)',
    );
    await move('D', card, "Down from the hero reaches row 1's first card");
    await _stillOffset(ExploreMode.tmdb);
    expect(
      tester.getRect(explorePage(ExploreMode.tmdb)).bottom -
          tester.getRect(_slot(ExploreMode.tmdb, 0)).bottom,
      moreOrLessEquals(tvPx(54), epsilon: _slack),
      reason:
          "row 1 comes in whole, its foot over the view's by the least that "
          'shows it, so the hero stays in view above it (plan 3S, decision 13)',
    );
    _recordTmdb();
    final first = _shownSlide()?.key;
    await settle(() => _shownSlide()?.key != first, _rotationBound);
    expect(
      _shownSlide()?.key,
      isNot(first),
      reason:
          "the hero rotates above row 1 while focus is on its first card "
          '(Ruling 3F-19): its slide held for ${_rotationBound.inSeconds} s',
    );
    expect(
      focusedStopId(),
      card,
      reason: 'the hero turns its slide and takes no focus',
    );
    if (_tvLow) {
      final past = _builtPastView(ExploreMode.tmdb);
      line['built_past_view'] = past.length;
      expect(
        past,
        isEmpty,
        reason:
            "on TV-low the page builds no row past its view (Ruling 3F-18; "
            "plan 3E's lever 1): rows ${[for (final row in past) row + 1]} "
            'are built past it',
      );
    }
  }

  /// Step 2: Up through the hero to the header on Search (TVN-12; plan 3S,
  /// decision 13), Right to Filters, and OK: the overlay as a TV's side panel
  /// (Ruling 3F-11). A genre, then 7+ on Rating's tab, each picked by OK; Back
  /// applies the draft once, and focus comes back to Filters
  /// ([_expectApplied]).
  Future<void> _tvFilters() async {
    await _tvThroughHero(
      'U',
      _searchStop,
      'Up from row 1 enters the hero, and Up from the hero enters the header '
          'on Search (TVN-12)',
    );
    await move('R', exploreFiltersStop, 'Right from Search reaches Filters');
    await press(tester, 'O');
    final panel = find.byType(NfTvPanelSurface);
    await until(
      () => opened(panel),
      "OK on Filters to open the overlay as a TV's side panel (Ruling 3F-11)",
    );
    await focusOn(
      'explore-filters-tabs.genre',
      'the overlay takes focus in, on its selected tab, Genre',
    );
    await until(
      () => findStop('explore-filters.genre.1').evaluate().isNotEmpty,
      "the Genre tab's genres, from TMDB's stand-in",
    );
    await move(
      'D',
      'explore-filters.genre.0',
      "Down on the Genre tab enters its list on the draft's row, Any genre "
          '(IX-15)',
    );
    await move(
      'D',
      'explore-filters.genre.1',
      "Down along the list reaches its first genre",
    );
    await press(tester, 'O');
    await until(
      () => _picked('explore-filters.genre.1'),
      'OK on the genre to pick it into the draft',
    );
    await move('U', 'explore-filters.genre.0', 'Up along the list');
    await move(
      'U',
      'explore-filters-tabs.genre',
      "Up from the list's first row leaves it for the tabs, on the shown one",
    );
    await move('R', 'explore-filters-tabs.year', 'Right along the tabs');
    await move(
      'R',
      'explore-filters-tabs.rating',
      'Right along the tabs reaches Rating',
    );
    await move(
      'D',
      'explore-filters.rating.0',
      "Down on Rating's tab chooses it and enters its list on the draft's "
          'row, Any rating (IX-15)',
    );
    for (var row = 1; row <= _sevenPlus; row++) {
      await move(
        'D',
        'explore-filters.rating.$row',
        "Down along Rating's list",
      );
    }
    await press(tester, 'O');
    await until(
      () => _picked('explore-filters.rating.$_sevenPlus'),
      'OK on 7+ to pick it into the draft',
    );
    final asked = steps.debugTmdb.requests.length;
    await press(tester, 'B');
    await until(() => panel.evaluate().isEmpty, 'the overlay to close on Back');
    await focusOn(
      exploreFiltersStop,
      'Back applies the draft and closes the overlay, and focus comes back to '
      'Filters (Ruling 3F-11)',
    );
    await _expectApplied(asked, [
      'genre',
      'rating',
    ], 'Back applying a genre and 7+');
  }

  /// Step 3: OK on Filters again, Any rating on Rating's tab, and Back. A TV
  /// shows no chip to press (plan 3S, decision 12), so a filter goes where it
  /// was set; Filters then counts the genre alone.
  Future<void> _tvFilterOff() async {
    final panel = find.byType(NfTvPanelSurface);
    await press(tester, 'O');
    await until(() => opened(panel), 'OK on Filters to open the panel again');
    await focusOn(
      'explore-filters-tabs.genre',
      'the overlay takes focus in, on its selected tab, Genre',
    );
    await move('R', 'explore-filters-tabs.year', 'Right along the tabs');
    await move(
      'R',
      'explore-filters-tabs.rating',
      'Right along the tabs reaches Rating',
    );
    await move(
      'D',
      'explore-filters.rating.$_sevenPlus',
      "Down on Rating's tab enters its list on the draft's row, 7+ (IX-15)",
    );
    for (var row = _sevenPlus - 1; row >= 0; row--) {
      await move('U', 'explore-filters.rating.$row', "Up along Rating's list");
    }
    await press(tester, 'O');
    await until(
      () => _picked('explore-filters.rating.0'),
      'OK on Any rating to pick it into the draft',
    );
    await press(tester, 'B');
    await until(() => panel.evaluate().isEmpty, 'the panel to close on Back');
    await focusOn(
      exploreFiltersStop,
      'Back applies the draft and brings focus back to Filters (Ruling 3F-11)',
    );
    await until(
      () => _filtersCount() == 1,
      'Filters to count the genre alone, the rating taken off',
    );
    expect(_chipKinds(), isEmpty, reason: 'a TV shows no chip');
  }

  /// Step 4: Down from Filters through the hero to row 1's first card,
  /// Right along its 20 cards to its end tile (TVN-10), and OK: View all's
  /// grid of the row's list with its genre and the row's title (Ruling
  /// 3F-17). Back returns to the tile.
  Future<void> _tvViewAll() async {
    const row = 'explore-tmdb.0';
    await _untilAtRest(ExploreMode.tmdb);
    await _tvThroughHero(
      'D',
      '$row.0',
      "Down from Filters through the hero reaches row 1's first card",
    );
    final items = _rowItems(ExploreMode.tmdb, 0);
    expect(
      items,
      kExploreRowItems,
      reason:
          "row 1 holds its 20 cards: 30 of the stand-in's films are of the "
          'genre',
    );
    for (var card = 1; card < items; card++) {
      await move(
        'R',
        '$row.$card',
        "Right moves along row 1's cards one at a time",
      );
    }
    await move(
      'R',
      '$row.end',
      "Right past the row's last card reaches its end tile (TVN-10)",
    );
    final title = _railTitle(row);
    final genre = exploreView().filters.genre?.id;
    final first = _firstTitle(ExploreMode.tmdb, 0);
    await press(tester, 'O');
    await _expectGrid(
      (target) =>
          target is TmdbListGrid &&
          target.list == kExploreTmdbRows.first.name &&
          target.genre == genre &&
          target.name == title,
      "row 1's list, ${kExploreTmdbRows.first.name}, with its genre, $genre, "
          'and its title, "$title"',
      first,
      'OK on the end tile',
    );
    await press(tester, 'B');
    await until(
      () => find.byType(GridPage).evaluate().isEmpty,
      'the grid page to close on Back',
    );
    await focusOn('$row.end', 'Back from View all returns to its end tile');
  }

  /// Step 5: Up through the hero to the header, on Search (TVN-12), Left to the
  /// source and OK: its picker as a TV's side panel, on the source shown. Down
  /// to Anime and OK: Anime mode, focus back on the source (plan 3S, decision
  /// 10). Down through the hero to row 1's first card; OK opens the card as its
  /// TMDB series with no AniList id (Ruling 3F-37), and Back returns to the
  /// card.
  Future<void> _tvAnime() async {
    const card = 'explore-anime.0.0';
    await _untilAtRest(ExploreMode.tmdb);
    await _tvThroughHero(
      'U',
      _searchStop,
      'Up from the end tile through the hero enters the header on Search '
          '(TVN-12)',
    );
    await move('L', kSourceStop, 'Left from Search reaches the source');
    await press(tester, 'O');
    await focusOn(
      sourceRow(ExploreMode.tmdb),
      "OK on the source opens its picker, focus on the source shown",
    );
    await move('D', sourceRow(ExploreMode.anime), 'Down reaches Anime');
    await press(tester, 'O');
    await until(
      () => modeShown() == ExploreMode.anime,
      'OK on Anime to choose Anime mode',
    );
    await focusOn(
      kSourceStop,
      'a pick closes the picker and gives focus back to the source',
    );
    await _untilAtRest(ExploreMode.anime);
    await until(
      () => _rowShown(ExploreMode.anime, 0) && _heroShown(ExploreMode.anime),
      "Anime's row 1 and its hero, which rides on it",
    );
    _recordAnime();
    await _tvThroughHero(
      'D',
      card,
      "Down from the header through the hero reaches row 1's first card",
    );
    _expectAnimeCard();
    await press(tester, 'O');
    await _expectOpensAsSeries('OK on the card');
    await press(tester, 'B');
    await until(
      () => find.byType(TitleScreen).evaluate().isEmpty,
      'the title page to close on Back',
    );
    await focusOn(card, 'Back from the title page returns to the card');
  }

  /// Step 6 (Ruling 3F-93): focus moved off both defaults first, as the host
  /// case moves it (`explore_return_test.dart:1048`): from row 1's first card,
  /// Down twice and Right six times, to row 3's card 7, `explore-anime.2.6`,
  /// the page's offset and row 3's both past their starts. Then a switch to
  /// Library and back through the rail: Anime mode, focus on that card, the
  /// remembered one (Ruling 3F-18), both offsets as they were read, and no
  /// request to either stand-in (Ruling 3F-13). Row 3, Top of the season,
  /// is this quarter's titles: 16 of AniList's stand-in's 120, with no
  /// filter set.
  Future<void> _tvReturn() async {
    const mode = ExploreMode.anime;
    const row = 'explore-anime.2';
    const card = '$row.6';
    await move(
      'D',
      'explore-anime.1.0',
      "Down from row 1's first card reaches row 2's first card",
    );
    await _untilAtRest(mode);
    await move('D', '$row.0', "Down again reaches row 3's first card");
    await _untilAtRest(mode);
    expect(
      _rowItems(mode, 2),
      greaterThanOrEqualTo(7),
      reason: 'row 3 holds a card 7 for focus to move to (Ruling 3F-93)',
    );
    for (var i = 1; i <= 6; i++) {
      await move('R', '$row.$i', 'Right along row 3 reaches its card ${i + 1}');
    }
    await _untilAtRest(mode);
    await dwell(_quiet);
    final page = await _stillOffset(mode);
    final rail = await _stillRailOffset(row);
    expect(
      [page, rail],
      everyElement(greaterThan(_slack)),
      reason:
          'focus off both defaults before the switch (Ruling 3F-93): the '
          "page's offset and row 3's past their starts, $page and $rail",
    );
    final asked = steps.requests;
    await _tvToLibrary();
    await _tvBackToExplore();
    await settle(() => focusedStopId() == card, _focusBound);
    _returnFigures['focus'] = focusedStopId();
    await dwell(_quiet);
    _returnFigures['requests'] = steps.requests - asked;
    final pageAfter = await _stillOffset(mode);
    // Row 3 built, as the page at its offset again builds it: a return
    // that lost the offset may have none to read.
    final railAfter = _railScroll(row).evaluate().isEmpty
        ? null
        : await _stillRailOffset(row);
    _returnFigures['offset_kept'] =
        (pageAfter - page).abs() <= _slack &&
        railAfter != null &&
        (railAfter - rail).abs() <= _slack;
    expect(
      modeShown(),
      mode,
      reason: 'a tab return keeps the mode (Ruling 3F-13)',
    );
    expect(
      _returnFigures['focus'],
      card,
      reason: 'a tab return lands on the remembered card (Ruling 3F-18)',
    );
    expect(
      _returnFigures['offset_kept'],
      isTrue,
      reason:
          "a tab return keeps the page's offset and row 3's: the page's "
          "$page, then $pageAfter; row 3's $rail, then "
          "${railAfter ?? 'none, the row not built'}",
    );
    expect(
      _returnFigures['requests'],
      0,
      reason:
          'a tab return asks nothing of either stand-in: the feed keeps what '
          'landed (Ruling 3F-13)',
    );
  }

  /// Step 7: Library again, and a critical warning on the app's memory
  /// pressure bus while Explore is away, which drops the feed at once (Ruling
  /// 3F-12), heard through a weak listener, which neither builds the feed nor
  /// keeps it. Explore through the rail comes back fresh: the feed built
  /// again, its row 1 asked again, the page at its top and focus on the hero,
  /// with the mode, both modes' filters, the language and the title language
  /// kept (Ruling 3F-18).
  Future<void> _tvDrop() async {
    final view = exploreView();
    final mode = view.mode;
    final language = view.language;
    final titleLanguage = view.titleLanguage;
    final live = _live();
    final tmdbFilters = live.tmdb.filters;
    final animeFilters = live.anime.filters;
    await _tvToLibrary();
    final heard = <ExploreFeedState>[];
    final weak = container.listen<ExploreFeedState>(
      exploreFeedProvider,
      (_, next) => heard.add(next),
      weak: true,
    );
    try {
      container
          .read(memoryPressureBusProvider)
          .emit(MemoryPressureLevel.critical, source: 'explore screen suite');
      await settle(
        () => heard.any((state) => state is ExploreFeedDropped),
        const Duration(seconds: 10),
      );
      final drop = heard.indexWhere((state) => state is ExploreFeedDropped);
      expect(
        drop,
        isNot(-1),
        reason:
            'a critical warning while another tab shows drops the feed at '
            'once (Ruling 3F-12)',
      );
      await _tvBackToExplore();
      await until(
        () => _rowShown(mode, 0) && focusedStopId() == _heroStop,
        'Explore back after the drop, its row 1 landed again, and focus on '
        'the hero',
        within: _openBound,
      );
      ExploreFeedLive? rebuilt;
      for (final state in heard.skip(drop + 1)) {
        if (state is ExploreFeedLive) {
          rebuilt = state;
          break;
        }
      }
      final offset = await _stillOffset(mode);
      _returnFigures['fresh_after_drop'] =
          rebuilt != null &&
          rebuilt.feedOf(mode).rows.first is! ExploreRowShown &&
          offset <= _slack &&
          focusedStopId() == _heroStop;
      expect(
        rebuilt != null && rebuilt.feedOf(mode).rows.first is! ExploreRowShown,
        isTrue,
        reason:
            'after the drop the feed is built again, its row 1 asked afresh, '
            'not kept (Ruling 3F-12): $rebuilt',
      );
      expect(
        offset,
        moreOrLessEquals(0, epsilon: _slack),
        reason: 'after a drop Explore comes back at its top (Ruling 3F-18)',
      );
      expect(
        focusedStopId(),
        _heroStop,
        reason: 'after a drop focus lands on the hero (Ruling 3F-18)',
      );
      final back = exploreView();
      expect(
        [back.mode, back.language, back.titleLanguage],
        [mode, language, titleLanguage],
        reason:
            'a drop keeps the mode, the language and the title language '
            '(Ruling 3F-12)',
      );
      expect(
        [_live().tmdb.filters, _live().anime.filters],
        [tmdbFilters, animeFilters],
        reason: "a drop keeps each mode's filters (Ruling 3F-12)",
      );
    } finally {
      weak.close();
    }
  }

  /// From Explore's page to Library through the rail: Back to the rail's
  /// Explore item, Down to Library, and OK. Library has nothing in it, so
  /// focus starts on its first tab, and Explore is released with its tab.
  Future<void> _tvToLibrary() async {
    await move(
      'B',
      'rail.explore',
      "Back from Explore's page moves focus to the rail's Explore item, the "
          "TV ladder's first rung",
    );
    await move('D', 'rail.library', 'Down on the rail reaches Library');
    await press(tester, 'O');
    await until(
      () => find.byType(LibraryScreen).evaluate().isNotEmpty && !exploreBuilt(),
      'Library, and Explore released with its tab',
    );
    await focusOn(
      'library-tabs.downloads',
      'Library has nothing in it, so focus starts on its first tab',
    );
  }

  /// From Library's first tab back to Explore: Back to the rail, Up to
  /// Explore's item, and OK.
  Future<void> _tvBackToExplore() async {
    await move(
      'B',
      'rail.library',
      "Back from Library moves focus to the rail's Library item",
    );
    await move('U', 'rail.explore', 'Up on the rail reaches Explore');
    await press(tester, 'O');
    await until(
      () => onExplore() && find.byType(LibraryScreen).evaluate().isEmpty,
      'Explore again, and Library released with its tab',
    );
  }

  /// Presses [key] on a TV, each press waited for until focus moves, until
  /// focus is on [target], through the hero: at most [_heroPresses] presses,
  /// every stop on the way the hero's, `explore-hero.*`, and at least one.
  /// Then expects it there, for [why].
  Future<void> _tvThroughHero(String key, String target, String why) async {
    final passed = <String?>[];
    for (var i = 0; i < _heroPresses && focusedStopId() != target; i++) {
      final from = focusedStopId();
      await press(tester, key);
      await settle(() => focusedStopId() != from, _focusBound);
      if (focusedStopId() != target) passed.add(focusedStopId());
    }
    expect(
      focusedStopId(),
      target,
      reason: '$why: focus is on ${focusedStopId()}, having passed $passed',
    );
    expect(
      passed.isNotEmpty &&
          passed.every((stop) => stop?.startsWith('explore-hero.') ?? false),
      isTrue,
      reason: '$why, through the hero alone: focus passed $passed',
    );
  }

  // -- A phone and a tablet ---------------------------------------------------

  /// The touch steps, on a phone held upright ([expectUpright]) and on a
  /// tablet; the pill's on a phone alone.
  Future<void> _touch() async {
    await _touchTmdb();
    await _touchFilters();
    await _touchChip();
    await _touchLanguage();
    await _touchAnime();
    await _touchMenu();
    await _touchViewAll();
    await _touchReturn();
    await _touchTmdbAgain();
    if (suiteForm == SuiteForm.phone) await _phonePill();
  }

  /// Step 1: TMDB mode, the hero on a slide with its backdrop and its logo
  /// drawn (Ruling 3F-16), and rows 1 and 2 with their posters; then the page
  /// put back at its top.
  Future<void> _touchTmdb() async {
    await until(
      () => _heroShown(ExploreMode.tmdb),
      "the hero's slides, asked once the page shows it (Ruling 3F-36)",
      within: _openBound,
    );
    await until(
      () => _heroDrawn(logo: true),
      'the hero on a slide with its backdrop and its logo drawn (Ruling '
      '3F-16)',
      within: _openBound,
    );
    await _expectPosters(ExploreMode.tmdb);
    _recordTmdb();
    await _toTop(ExploreMode.tmdb);
  }

  /// Step 2: a tap on Filters opens the overlay, a phone's sheet or a
  /// tablet's 560 dp dialog (Ruling 3F-11); a genre, this year and 7+ picked
  /// by taps; Done applies them once ([_expectApplied]).
  Future<void> _touchFilters() async {
    await hit(exploreFiltersStop);
    final surface = _formSurface();
    await until(
      () => opened(surface),
      "a tap on Filters to open the overlay, a phone's sheet or a tablet's "
      'dialog (Ruling 3F-11)',
    );
    if (suiteForm == SuiteForm.tablet) _expectDialogWidth(surface, 'a tablet');
    await until(
      () => findStop('explore-filters.genre.1').evaluate().isNotEmpty,
      "the Genre tab's genres, from TMDB's stand-in",
    );
    await _pick('explore-filters.genre.1', 'the first genre');
    await hit('explore-filters-tabs.year');
    await until(
      () => findStop('explore-filters.year.1').evaluate().isNotEmpty,
      "the Year tab's list",
    );
    final year = int.tryParse(_menuRow('explore-filters.year.1')?.label ?? '');
    expect(
      year,
      isNotNull,
      reason: "Year's first row after Any year is a year",
    );
    await _pick('explore-filters.year.1', 'this year');
    await hit('explore-filters-tabs.rating');
    await until(
      () =>
          findStop('explore-filters.rating.$_sevenPlus').evaluate().isNotEmpty,
      "the Rating tab's list",
    );
    await _pick('explore-filters.rating.$_sevenPlus', '7+');
    final asked = steps.debugTmdb.requests.length;
    await hit('explore-filters.done');
    await until(
      () => surface.evaluate().isEmpty,
      'a tap on Done to close the overlay',
    );
    await _expectApplied(asked, [
      'genre',
      'year',
      'rating',
    ], 'Done applying a genre, a year and 7+');
    expect(
      exploreView().filters.year,
      year,
      reason: 'the year chip is the year picked',
    );
  }

  /// Step 3: a tap on the year chip's × removes the year (Ruling 3F-15), and
  /// Filters counts the genre and 7+.
  Future<void> _touchChip() async {
    final chip = await revealStop('explore-chips.year', 'the year chip');
    final close = find.descendant(
      of: chip,
      matching: find.byIcon(NfIcons.close),
    );
    // The chip is one control: its ink lies above the × and takes the tap
    // there (1C Ruling 58), so the × itself is never hit-testable.
    await tester.tapAt(tester.getCenter(close));
    await tester.pump();
    await until(
      () => !_chipKinds().contains('year'),
      "a tap on the year chip's × to remove the year",
    );
    expect(
      _filtersCount(),
      2,
      reason:
          "a chip's × removes its filter: Filters counts the genre and 7+ "
          '(Ruling 3F-15)',
    );
  }

  /// Step 4: Filters again, the Language tab, Hindi, and a tap on the scrim,
  /// which applies the draft once (Ruling 3F-11): the Language chip, and the
  /// rows asked again in Hindi. Then the chip row's Clear removes the genre
  /// and 7+, and the Language chip stays (Ruling 3F-10).
  Future<void> _touchLanguage() async {
    await hit(exploreFiltersStop);
    final surface = _formSurface();
    await until(() => opened(surface), 'a tap on Filters, the overlay again');
    await hit('explore-filters-tabs.language');
    await until(
      () => findStop('explore-filters.language.0').evaluate().isNotEmpty,
      "the Language tab's list, on the draft's language, en-US",
    );
    final hindi = kExploreLanguages.indexWhere(
      (language) => language.code == 'hi-IN',
    );
    final stop = 'explore-filters.language.$hindi';
    await _scrollListUntilBuilt(surface, findStop(stop), 'Hindi');
    await _pick(stop, 'Hindi');
    final asked = steps.debugTmdb.requests.length;
    final box = tester.getRect(surface);
    expect(
      box.top,
      greaterThanOrEqualTo(_scrimRoom),
      reason: 'the overlay leaves room for a tap on the scrim above it: $box',
    );
    await tester.tapAt(Offset(box.center.dx, box.top / 2));
    await tester.pump();
    await until(
      () => surface.evaluate().isEmpty,
      'a tap on the scrim to close the overlay',
    );
    await until(
      () => _chipKinds().contains('language'),
      'the Language chip, the scrim having applied the draft',
    );
    final label = _chipLabel('language');
    _languageFigures['chip'] =
        label == _l10n.exploreLanguageChip(kExploreLanguages[hindi].name);
    expect(
      _languageFigures['chip'],
      isTrue,
      reason:
          'a tap on the scrim applies the draft once: the Language chip reads '
          'Hindi (Rulings 3F-10 and 3F-11): "$label"',
    );
    expect(
      exploreView().language,
      kExploreLanguages[hindi].code,
      reason: 'the Explore language is Hindi',
    );
    await _untilAtRest(ExploreMode.tmdb);
    await dwell(_quiet);
    _languageFigures['requests'] = _expectAskedAgain(
      asked,
      'the language changed to Hindi by the scrim',
    );
    await hit('explore-chips.clear');
    await until(
      () => _chipKinds().length == 1,
      'a tap on Clear to remove the genre and 7+',
    );
    expect(
      _chipKinds(),
      ['language'],
      reason:
          'Clear removes the genre and 7+, and the Language chip stays: Clear '
          'never clears a language (Ruling 3F-10)',
    );
    expect(
      exploreView().language,
      kExploreLanguages[hindi].code,
      reason: 'Clear leaves the Explore language',
    );
    expect(
      _filtersCount(),
      isNull,
      reason: 'with no filter left Filters shows no count',
    );
  }

  /// Step 5: TMDB's page moved down a little, held still, so it has an
  /// offset of its own for step 9, its header still in reach; a tap on the
  /// source and on Anime in its picker (R3-44; plan 3S, decision 10): Anime
  /// mode, the Title Lang chip as text (Ruling 3F-10), the hero on a slide with
  /// its fanart (Ruling 3F-16), and rows 1 and 2 with their covers.
  Future<void> _touchAnime() async {
    await heldDrag(explorePage(ExploreMode.tmdb), const Offset(0, -_nudge));
    await _stillOffset(ExploreMode.tmdb);
    await revealStop(kSourceStop, 'the source');
    // Read as the mode is left, the source in reach: what TMDB mode comes back
    // at in step 9.
    final offset = _tmdbOffset = await _stillOffset(ExploreMode.tmdb);
    expect(
      offset,
      greaterThan(_slack),
      reason:
          "TMDB's page moved down a little, an offset of its own, with the "
          'source in reach: $offset',
    );
    await chooseSource(ExploreMode.anime);
    _expectTitleLanguageText();
    await until(
      () => _heroShown(ExploreMode.anime),
      "Anime's hero, which rides on its row 1",
      within: _openBound,
    );
    final hero = _live().anime.hero;
    final fanarts = {
      if (hero is ExploreHeroShown)
        for (final slide in hero.slides)
          if (slide case ExploreAniListSlide(:final fanartUrl?)) fanartUrl,
    };
    await until(
      () => _heroDrawn(logo: false, backdrops: fanarts),
      'the hero on a slide with its fanart drawn (Ruling 3F-16)',
      within: _openBound,
    );
    await _expectPosters(ExploreMode.anime);
    _recordAnime();
    await _toTop(ExploreMode.anime);
    _animeSlide = _shownSlide()?.key;
    expect(
      _animeSlide,
      isNotNull,
      reason: "Anime's hero shows a slide as step 5 ends",
    );
  }

  /// Step 6: a long press on row 1's first card, held as long as the
  /// person's own Touch and hold delay asks and 300 ms more, through
  /// `holdTouch`: the card's menu, a sheet on a phone and a popover on a
  /// tablet, View details first. View details opens the card as its TMDB
  /// series with no AniList id (Ruling 3F-37); Back closes it.
  Future<void> _touchMenu() async {
    _expectAnimeCard();
    final card = await revealStop('explore-anime.0.0', "row 1's first card");
    await holdTouch(
      tester,
      card,
      hold:
          InputModality.of(tester.element(card)).longPressTimeout +
          const Duration(milliseconds: 300),
    );
    final surface = find.byType(
      suiteForm == SuiteForm.phone ? NfSheetSurface : NfPopoverSurface,
    );
    await until(() => opened(surface), "the card's menu, on a long press");
    _expectViewDetailsFirst(
      surface,
      "a long press on a card opens its menu, a phone's sheet or a tablet's "
      'popover',
    );
    await hit('menu.0');
    await _expectOpensAsSeries('View details');
    await back();
    await until(
      () => find.byType(TitleScreen).evaluate().isEmpty,
      'the title page to close on Back',
    );
  }

  /// Step 7: a tap on row 1's heading opens its grid page, the section's
  /// titles under the row's title (Ruling 3F-17); Back closes it.
  Future<void> _touchViewAll() async {
    const row = 'explore-anime.0';
    final title = _railTitle(row);
    final first = _firstTitle(ExploreMode.anime, 0);
    await hit('$row.viewAll');
    await _expectGrid(
      (target) =>
          target is AniListSectionGrid &&
          target.section == kExploreAnimeRows.first.name &&
          target.name == title,
      'the section, ${kExploreAnimeRows.first.name}, and its title, "$title"',
      first,
      "a tap on row 1's heading",
    );
    await back();
    await until(
      () => find.byType(GridPage).evaluate().isEmpty,
      'the grid page to close on Back',
    );
  }

  /// Step 8: Anime's page at its top, and the hero turned, within
  /// [_rotationBound], from the slide step 5 ended on and from its first,
  /// which a hero built afresh starts on (`explore_hero.dart`'s kept slide);
  /// then the page dragged down until under half of the hero shows, which
  /// holds its slide, neither of those; a tap on Library, then on Explore:
  /// Anime mode, the offset and the hero's slide kept, and no request to
  /// either stand-in (Ruling 3F-13). The two are one slide unless the hero
  /// turned in step 5.
  Future<void> _touchReturn() async {
    const mode = ExploreMode.anime;
    final ended = _animeSlide;
    await _toTop(mode);
    final first = _firstSlide();
    await until(
      () {
        final shown = _shownSlide()?.key;
        return shown != null && shown != ended && shown != first;
      },
      "the hero's rotation, a slide every 5 s (Ruling 3F-19): a slide past "
      "the one step 5 ended on and past its first, Anime's page at its top",
      within: _rotationBound,
    );
    await _hideHalfTheHero(mode);
    await _untilAtRest(mode);
    await dwell(_quiet);
    final before = await _stillOffset(mode);
    final slide = _shownSlide()?.key;
    expect(slide, isNotNull, reason: 'the hero shows a slide');
    expect(
      slide == ended || slide == first,
      isFalse,
      reason:
          'the hero, held by under half of it in view, shows neither the '
          'slide step 5 ended on nor its first, which a hero built afresh '
          'starts on, so the return can show it kept',
    );
    final asked = steps.requests;
    await hit('nav.library');
    await until(
      () => find.byType(LibraryScreen).evaluate().isNotEmpty && !exploreBuilt(),
      'Library, and Explore released with its tab',
    );
    await hit('nav.explore');
    await until(
      () => onExplore() && find.byType(LibraryScreen).evaluate().isEmpty,
      'Explore again, and Library released with its tab',
    );
    await dwell(_quiet);
    _returnFigures['requests'] = steps.requests - asked;
    final after = await _stillOffset(mode);
    _returnFigures['offset_kept'] = (after - before).abs() <= _slack;
    expect(
      modeShown(),
      mode,
      reason: 'a tab return keeps the mode (Ruling 3F-13)',
    );
    expect(
      _returnFigures['offset_kept'],
      isTrue,
      reason: "a tab return keeps the page's offset: $before, then $after",
    );
    expect(
      _shownSlide()?.key,
      slide,
      reason: "a tab return keeps the hero's slide (Ruling 3F-13)",
    );
    expect(
      _returnFigures['requests'],
      0,
      reason:
          'a tab return asks nothing of either stand-in: the feed keeps what '
          'landed (Ruling 3F-13)',
    );
  }

  /// Step 9: the source again, the header brought into view first, and Movies &
  /// Shows: TMDB mode at its own offset, the one it was left at in step 5
  /// (Ruling 3F-18), and the Language chip still shown.
  Future<void> _touchTmdbAgain() async {
    final left = _tmdbOffset;
    // A tablet's header scrolled past the view is none of the page's onstage
    // widgets: Anime's page goes back to its top first.
    await _toTop(ExploreMode.anime);
    await chooseSource(ExploreMode.tmdb);
    final offset = await _stillOffset(ExploreMode.tmdb);
    expect(
      left != null && (offset - left).abs() <= _slack,
      isTrue,
      reason:
          'TMDB mode comes back at its own offset, where it was left (Ruling '
          '3F-18): $left, then $offset',
    );
    expect(
      _chipKinds(),
      contains('language'),
      reason: 'the Language chip still shows: the language is kept',
    );
  }

  /// Step 10, on a phone held upright (Ruling 3F-33, I7): from Explore's top,
  /// the bottom pill at full size, a scroll down shrinks it and a scroll up
  /// restores it (HOME-28, R3-65), each a drag held still before it lets go;
  /// then a sideways scroll of row 1 changes neither the page's offset nor
  /// the pill.
  Future<void> _phonePill() async {
    const mode = ExploreMode.tmdb;
    final page = explorePage(mode);
    // Not by a drag: on iOS a page dragged past its top is still far above it
    // as the next touch lands, and a scroll up there shrinks nothing.
    await _toTop(mode);
    await until(
      () => exploreOffset(mode).abs() <= _slack && !bottomPill().compact,
      'Explore at its top, the bottom pill at full size',
    );
    await heldDrag(page, const Offset(0, -240));
    await settle(() => bottomPill().compact, const Duration(seconds: 5));
    _pillFigures['shrunk'] = bottomPill().compact;
    expect(
      _pillFigures['shrunk'],
      isTrue,
      reason: 'a scroll down Explore shrinks the bottom pill (HOME-28, R3-65)',
    );
    await heldDrag(page, const Offset(0, 60));
    await settle(() => !bottomPill().compact, const Duration(seconds: 5));
    _pillFigures['restored'] = !bottomPill().compact;
    expect(
      _pillFigures['restored'],
      isTrue,
      reason: 'a scroll up Explore restores the bottom pill (HOME-28, R3-65)',
    );
    final card = await revealStop('explore-tmdb.0.0', "row 1's first card");
    final offset = await _stillOffset(mode);
    final compact = bottomPill().compact;
    await heldDrag(card, const Offset(-200, 0));
    await dwell(const Duration(milliseconds: 500));
    final after = await _stillOffset(mode);
    _pillFigures['sideways_kept'] =
        (after - offset).abs() <= _slack && bottomPill().compact == compact;
    expect(
      _pillFigures['sideways_kept'],
      isTrue,
      reason:
          "a sideways scroll of row 1 moves the row alone: the page's offset "
          '$offset, then $after; the pill compact $compact, then '
          '${bottomPill().compact}',
    );
  }

  // -- macOS ------------------------------------------------------------------

  /// macOS's steps, by the pointer and keys, at the app's default window
  /// ([_expectLargeWindow]).
  Future<void> _macos() async {
    await _macosHero();
    await _macosCard();
    await _macosFilters();
    await _macosReturn();
  }

  /// Step 1: at a large window the hero shows previous, next and its pause
  /// toggle, and no queue, which is Home's (plan 3S, decision 7).
  Future<void> _macosHero() async {
    final buttons = [
      for (final part in ['previous', 'next', 'pause'])
        findStop('explore-hero.$part'),
    ];
    await until(
      () => buttons.every((button) => button.evaluate().isNotEmpty),
      "the hero's previous, next and pause toggle, at a large window",
      within: _openBound,
    );
    expect(
      find.byType(NfHeroQueue),
      findsNothing,
      reason: "the queue is Home's alone (plan 3S, H10)",
    );
    await until(
      () => _rowShown(ExploreMode.tmdb, 0) && _heroShown(ExploreMode.tmdb),
      "TMDB's row 1 and its hero",
    );
    _recordTmdb();
  }

  /// Steps 2 and 3, by one mouse: a hover over row 1's first card shows its
  /// hover line, `Movie · <year> · ★ <rating>` (Ruling 3F-39, N11; SRCH-28),
  /// and its ⋯; a right click opens its menu at the pointer, View details
  /// first; Esc, sent as a Mac delivers it ([macEsc]), closes it and opens
  /// nothing.
  Future<void> _macosCard() async {
    final card = await revealStop('explore-tmdb.0.0', "row 1's first card");
    final item = _rowsOf(ExploreMode.tmdb)[0].items.first;
    final year = item.year;
    final score = item.score;
    expect(
      item.type == MultimediaContentType.movie &&
          year != null &&
          year != 0 &&
          score != null &&
          score != 0,
      isTrue,
      reason:
          "row 1's first card is a film with a year and a rating, as a film "
          "list's are (Ruling 3F-39, N11)",
    );
    final hover =
        '${_l10n.movie} · $year · '
        '${_l10n.exploreRated(score!.toStringAsFixed(1))}';
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    try {
      await mouse.addPointer(location: Offset.zero);
      final at = tester.getCenter(card);
      await mouse.moveTo(at);
      final lineShown = find.descendant(of: card, matching: find.text(hover));
      await settle(
        () => lineShown.evaluate().isNotEmpty && moreOn(card),
        const Duration(seconds: 5),
      );
      expect(
        lineShown,
        findsOneWidget,
        reason:
            "a hover over a TMDB card on a desktop shows its hover line, the "
            "type word a film list's: \"$hover\" (Ruling 3F-39, N11; SRCH-28)",
      );
      expect(
        moreOn(card),
        isTrue,
        reason: 'a hover over a card shows its ⋯, More options',
      );

      await mouse.down(at);
      await mouse.up();
      final menu = find.byType(NfPopoverSurface);
      await until(() => opened(menu), "a right click to open the card's menu");
      final box = tester.getRect(menu);
      expect(
        cornerGap(box, at),
        lessThan(2),
        reason:
            "a right click opens the card's menu at the pointer, a corner of "
            'it there: the pointer at $at, the menu $box',
      );
      _expectViewDetailsFirst(menu, 'a right click on a card opens its menu');
      await macEsc();
      await until(() => menu.evaluate().isEmpty, 'Esc to close the menu');
      await dwell(const Duration(milliseconds: 500));
      expect(
        find.byType(TitleScreen),
        findsNothing,
        reason: 'Esc closes the menu and opens nothing',
      );
    } finally {
      await mouse.removePointer();
    }
  }

  /// Step 4: a click on Filters opens the overlay as the 560 dp dialog
  /// (Ruling 3F-11); a genre picked by a click; Esc, sent as a Mac delivers
  /// it, closes the dialog and applies it ([_expectApplied]).
  Future<void> _macosFilters() async {
    await hit(exploreFiltersStop);
    final dialog = find.byType(NfDialogSurface);
    await until(
      () => opened(dialog),
      'a click on Filters to open the overlay as a dialog (Ruling 3F-11)',
    );
    _expectDialogWidth(dialog, 'a desktop');
    await until(
      () => findStop('explore-filters.genre.1').evaluate().isNotEmpty,
      "the Genre tab's genres, from TMDB's stand-in",
    );
    await _pick('explore-filters.genre.1', 'the first genre');
    final asked = steps.debugTmdb.requests.length;
    await macEsc();
    await until(
      () => dialog.evaluate().isEmpty,
      'Esc to close the overlay, applying its draft',
    );
    await _expectApplied(asked, ['genre'], 'Esc applying a genre');
  }

  /// Step 5: a click on the source and on Anime, then Anime's page scrolled
  /// down by the wheel, so the offset kept is not its top; a click on Library
  /// and on Explore: Anime mode and the offset kept, and no request to either
  /// stand-in (Ruling 3F-13).
  Future<void> _macosReturn() async {
    const mode = ExploreMode.anime;
    await chooseSource(mode);
    await until(() => _rowShown(mode, 0), "Anime's row 1 shown");
    _recordAnime();
    await wheel(tester.getCenter(explorePage(mode)), _wheelBy);
    await _untilAtRest(mode);
    await dwell(_quiet);
    final before = await _stillOffset(mode);
    expect(
      before,
      greaterThan(_slack),
      reason: "the wheel scrolls Anime's page down",
    );
    final asked = steps.requests;
    await hit('nav.library');
    await until(
      () => find.byType(LibraryScreen).evaluate().isNotEmpty && !exploreBuilt(),
      'Library, and Explore released with its tab',
    );
    await hit('nav.explore');
    await until(
      () => onExplore() && find.byType(LibraryScreen).evaluate().isEmpty,
      'Explore again, and Library released with its tab',
    );
    await dwell(_quiet);
    _returnFigures['requests'] = steps.requests - asked;
    final after = await _stillOffset(mode);
    _returnFigures['offset_kept'] = (after - before).abs() <= _slack;
    expect(
      modeShown(),
      mode,
      reason:
          'a return after the other mode was chosen shows that mode (Ruling '
          '3F-13)',
    );
    expect(
      _returnFigures['offset_kept'],
      isTrue,
      reason:
          'a return shows the mode at its own offset (Ruling 3F-18): $before, '
          'then $after',
    );
    expect(
      _returnFigures['requests'],
      0,
      reason:
          'a tab return asks nothing of either stand-in: the feed keeps what '
          'landed (Ruling 3F-13)',
    );
  }

  // -- The device round's opt-in steps ----------------------------------------

  /// The covered drop over Explore, in TMDB mode, both stand-ins' requests
  /// counted. The feed has asked once it holds a row or a hero past idle, in
  /// either mode.
  late final _covered = CoveredDrop<ExploreFeedState, ExploreFeedDropped>(
    tester,
    container,
    exploreFeedProvider,
    suite: 'EXPLORE-SCREEN',
    screen: ExploreScreen,
    hasAsked: (state) =>
        state is ExploreFeedLive &&
        [state.tmdb, state.anime].any(
          (feed) =>
              feed.hero is! ExploreHeroIdle ||
              feed.rows.any((row) => row is! ExploreRowIdle),
        ),
    requests: () => steps.requests,
  );

  /// The covered drop on a TV (Rulings 3F-82 and 3F-95): from first focus, row
  /// 3's card 7 opens its title page, and the round's trim drops the feed
  /// under it. Back shows Explore fresh, focus on the hero; then row 3's card
  /// 5 and both offsets are kept through Library and back.
  Future<void> _tvCoveredDrop() async {
    const card = 'explore-tmdb.2.4';
    await _tvFirstFocus();
    await _tvToRowThree(6);
    try {
      await press(tester, 'O');
      await _covered.ready(loaded: true);
      await _covered.dropped();
      await _covered.pressBack(() => press(tester, 'B'));
      final first = await _expectFresh();
      await focusOn(
        _heroStop,
        'after the drop focus lands on the hero (Ruling 3F-18)',
      );
      await _untilAtRest(ExploreMode.tmdb);
      await _covered.back(
        first: first,
        atRest: await _stillOffset(ExploreMode.tmdb),
        entry: _heroStop,
      );

      await move(
        'D',
        'explore-tmdb.0.0',
        "Down from the hero reaches row 1's first card",
      );
      await _tvToRowThree(4);
      _covered.left(await _rowThreeOffsets());
      await _tvToLibrary();
      await _tvBackToExplore();
      await focusOn(
        card,
        'a tab return lands on the remembered card (Ruling 3F-18)',
      );
      await dwell(_quiet);
      await _covered.returned(after: await _rowThreeOffsets(), card: card);
    } finally {
      _covered.close();
    }
  }

  /// The covered drop on a phone (Rulings 3F-82 and 3F-95): the page dragged
  /// down, row 2's first card opens its title page, and under it the round
  /// drops the feed, then turns the phone on its side and upright again. Back
  /// shows Explore fresh; then a dragged page's offset is kept through Library
  /// and back.
  Future<void> _phoneCoveredDrop() async {
    await _dragDown();
    await hit('explore-tmdb.1.0');
    try {
      await _covered.ready(loaded: true);
      await _covered.dropped();
      await _covered.turned();
      await _covered.upright();
      await _covered.pressBack(back);
      final first = await _expectFresh();
      await _untilAtRest(ExploreMode.tmdb);
      await _covered.back(
        first: first,
        atRest: await _stillOffset(ExploreMode.tmdb),
      );

      _covered.left([await _dragDown()]);
      await hit('nav.library');
      await until(
        () =>
            find.byType(LibraryScreen).evaluate().isNotEmpty && !exploreBuilt(),
        'Library, and Explore released with its tab',
      );
      await hit('nav.explore');
      await until(
        () => onExplore() && find.byType(LibraryScreen).evaluate().isEmpty,
        'Explore again, and Library released with its tab',
      );
      await dwell(_quiet);
      await _covered.returned(after: [await _stillOffset(ExploreMode.tmdb)]);
    } finally {
      _covered.close();
    }
  }

  /// The capture on a TV (Rulings 3F-79 and 3F-95): every row landed and focus
  /// on row 1's first card, the header, the row's title and that card start on
  /// one line, clear of the rail's pill; along the row the card slides under
  /// the pill; and Up from the row is the hero's art, its ring for the owner's
  /// eye.
  Future<void> _tvCapture() async {
    const mode = ExploreMode.tmdb;
    await ExploreSteps.landRows(tester, container, mode);
    await focusOn(_heroStop, 'first focus lands on the hero (plan 3S)');
    await move(
      'D',
      'explore-tmdb.0.0',
      "Down from the hero reaches row 1's first card",
    );
    await _untilAtRest(mode);
    await dwell(_quiet);
    final capture = TvCapture(
      tester,
      suite: 'EXPLORE-SCREEN',
      rail: 'explore-tmdb.0',
    );
    await capture.rows(headerStart: tester.getRect(findStop(kSourceStop)).left);
    await capture.scrolled();
    await capture.hero(_heroStop);
  }

  /// From row 1's first card, Down to row 3's first, the page at rest at each
  /// row, then Right to its card [card], as step 6 walks Anime's page.
  Future<void> _tvToRowThree(int card) async {
    for (var row = 1; row <= 2; row++) {
      await move(
        'D',
        'explore-tmdb.$row.0',
        "Down reaches row ${row + 1}'s first card",
      );
      await _untilAtRest(ExploreMode.tmdb);
    }
    for (var i = 1; i <= card; i++) {
      await move(
        'R',
        'explore-tmdb.2.$i',
        'Right along row 3 reaches its card ${i + 1}',
      );
    }
    await _untilAtRest(ExploreMode.tmdb);
    await dwell(_quiet);
  }

  /// TMDB's page's offset, then row 3's along it.
  Future<List<double>> _rowThreeOffsets() async => [
    await _stillOffset(ExploreMode.tmdb),
    await _stillRailOffset('explore-tmdb.2'),
  ];

  /// TMDB's page dragged 300 dp down, held still, and at rest: its offset,
  /// past its top.
  Future<double> _dragDown() async {
    const mode = ExploreMode.tmdb;
    await _untilAtRest(mode);
    await heldDrag(explorePage(mode), const Offset(0, -300));
    await _untilAtRest(mode);
    await dwell(_quiet);
    final offset = await _stillOffset(mode);
    expect(
      offset,
      greaterThan(_slack),
      reason: "a drag moves TMDB's page past its top",
    );
    return offset;
  }

  /// Waits for Back to close the title page and row 1 to land under it, then
  /// expects the feed built again after the drop, its row 1 asked afresh, not
  /// kept (Ruling 3F-12). Nothing reads the feed before the title page is
  /// gone. Gives the page's offset as Back first shows it, under the title
  /// page as it closes.
  Future<double> _expectFresh() async {
    const mode = ExploreMode.tmdb;
    await until(
      () => explorePage(mode).evaluate().isNotEmpty,
      "Explore's page to show again on Back",
    );
    final offset = exploreOffset(mode);
    await until(
      () => find.byType(TitleScreen).evaluate().isEmpty && _rowShown(mode, 0),
      'the title page to close on Back, and row 1 landed again under it',
      within: _openBound,
    );
    final rebuilt = _covered.sinceDrop.whereType<ExploreFeedLive>().firstOrNull;
    final row = rebuilt?.feedOf(mode).rows.first;
    expect(
      row != null && row is! ExploreRowShown,
      isTrue,
      reason:
          'after the drop the feed is built again, its row 1 asked afresh, '
          'not kept (Ruling 3F-12): row 1 first read '
          "${row?.runtimeType ?? 'nothing, the feed not built again'}",
    );
    return offset;
  }

  // -- The end ----------------------------------------------------------------

  /// No file under the app's support folder holds TMDB's stand-in's made-up
  /// key, on a run that passed its steps, as SEARCH-SCREEN's end expects:
  /// counted as the line's `key_files` is ([_keyFilesOf]; Ruling 3F-30).
  /// A failure gives the count alone, never a path, a match or the key.
  /// A count that fails fails it too, with its own reason: its cause is
  /// printed above it as an `EXPLORE_SCREEN` line, by its type alone.
  void _expectKeyInNoFile() {
    final count = _keyFilesOf(container, steps);
    expect(
      count,
      isNotNull,
      reason:
          "the files under the app's support folder that hold TMDB's "
          "stand-in's made-up key could not be counted: the EXPLORE_SCREEN "
          'line above gives why, by its type (Ruling 3F-30)',
    );
    expect(
      count,
      0,
      reason:
          "no file under the app's support folder may hold TMDB's stand-in's "
          'made-up key (Ruling 3F-30; Ruling 3H-47): $count do',
    );
  }

  // -- Shared checks ----------------------------------------------------------

  /// The apply [what] did, once it lands: the chips of the kinds [chips], in
  /// the row's order, but none on a TV (plan 3S, decision 12), Filters' count,
  /// and each shown row asked once again ([_expectAskedAgain]), judged once the
  /// page is at rest. The count and the requests go in the line, each as it is
  /// measured. The overlay was left with TMDB's stand-in at [asked] requests.
  Future<void> _expectApplied(
    int asked,
    List<String> chips,
    String what,
  ) async {
    await until(
      () => exploreView().filters.count == chips.length,
      '$what: the filters ${chips.join(', ')}',
    );
    await tester.pump();
    expect(
      _chipKinds(),
      suiteForm == SuiteForm.tv ? isEmpty : chips,
      reason: '$what: a chip a filter, and none on a TV',
    );
    final count = _filtersCount();
    _filtersFigures['count'] = count;
    expect(
      count,
      chips.length,
      reason: '$what: Filters counts the filters applied (Ruling 3F-15)',
    );
    await _untilAtRest(ExploreMode.tmdb);
    await dwell(_quiet);
    _filtersFigures['requests'] = _expectAskedAgain(asked, what);
  }

  /// TMDB's list requests since [asked] requests, once [what] has landed and
  /// the page is at rest, judged as Ruling 3F-36 has the page ask after a new
  /// generation, every built row and the hero once again with the view's
  /// filters, one at least, its titles in en-US and filtered by the Explore
  /// language's part:
  /// - each is discover's with them ([_carries]);
  /// - the list of each built row is among them, by its path and its sort,
  ///   but for a row that is gone while the page is narrowed; and so is each
  ///   the hero reads, rows 1's and 3's, and when both came back empty, rows
  ///   4's and 8's too (plan 3S, decisions 16 and 18);
  /// - there are no more: one request serves a row and the hero.
  ///
  /// It gives how many there were, the line's figure. A failure names the
  /// paths and the sorts, never a query, which holds the key.
  int _expectAskedAgain(int asked, String what) {
    final view = exploreView();
    final filters = view.filters;
    final language = view.language;
    final requests = [
      for (final request in steps.debugTmdb.requests.skip(asked))
        if (_listPaths.contains(request.path)) request,
    ];
    final off = <String>[];
    final asks = <String>{};
    for (final request in requests) {
      final query = request.query;
      if (!_carries(request.path, query, filters, language)) {
        off.add(request.path);
        continue;
      }
      asks.add('${request.path} ${query['sort_by']}');
    }
    expect(
      off,
      isEmpty,
      reason:
          '$what: every built row and the hero ask again with the filters, '
          '$filters, filtered by $language (Ruling 3F-36), and these list '
          'requests did not',
    );
    final rows = _live().tmdb.rows;
    final due = {
      for (final row in _builtRows(ExploreMode.tmdb))
        if (exploreHasTmdbRow(row, narrowed: view.narrowed)) row,
      0,
      2,
      if (rows[0] is ExploreRowEmpty && rows[2] is ExploreRowEmpty) ...[3, 7],
    }.toList()..sort();
    final missing = [
      for (final row in due)
        if (!asks.contains(_askOf(kExploreTmdbRows[row]))) row + 1,
    ];
    expect(
      missing,
      isEmpty,
      reason:
          '$what: every built row and the hero ask once again (Ruling 3F-36), '
          'and the lists of rows $missing of '
          '${[for (final row in due) row + 1]} were not asked; asked: $asks',
    );
    expect(
      requests.length,
      lessThanOrEqualTo(due.length),
      reason:
          '$what: each list is asked once, for its row and the hero, '
          '${due.length} list requests at most',
    );
    return requests.length;
  }

  /// The View all's grid page, once it is on top and its grid shows, opened
  /// by [how]: its target is the row's, [expected] by [matches], and it shows
  /// the row's titles, [first] first (Ruling 3F-17). Its items go in the
  /// line.
  Future<void> _expectGrid(
    bool Function(GridTarget target) matches,
    String expected,
    String first,
    String how,
  ) async {
    final page = find.byType(GridPage);
    final grid = find.descendant(of: page, matching: find.byType(NfPosterGrid));
    await until(
      () => opened(page) && _gridTitle(grid) != null,
      "$how: View all's grid page and its first card",
      within: _openBound,
    );
    final target = tester.widget<GridPage>(page).target;
    expect(
      matches(target),
      isTrue,
      reason: "$how opens the row's grid: $expected; it opened $target",
    );
    final items = tester.widget<NfPosterGrid>(grid).itemCount;
    _gridFigures['items'] = items;
    expect(
      items,
      greaterThanOrEqualTo(kExploreRowItems),
      reason: "$how: the grid shows the row's list, a page of 20 at least",
    );
    expect(
      _gridTitle(grid),
      first,
      reason: "$how: the grid shows the row's titles, its first first",
    );
  }

  /// The title page [how] opened, of row 1's first card in Anime mode: the
  /// stand-in's id 3, an OVA, opens as its TMDB series, ani.zip's link, with
  /// no AniList id, since its two regular seasons fail 3K's gate (Rulings
  /// 3F-5 and 3F-37). Its kind and whether it holds an AniList id go in the
  /// line: false, not absent.
  Future<void> _expectOpensAsSeries(String how) async {
    final title = find.byType(TitleScreen);
    await until(() => opened(title), '$how: the title page');
    final target = tester.widget<TitleScreen>(title).target;
    expect(
      target is AniListTitle && target.id == _animeCard,
      isTrue,
      reason: "$how opens row 1's first card, AniList's id 3: $target",
    );
    final page = titlePageOf(tester.element(title));
    TitleLoaded? loaded() {
      final state = container.read(page.load);
      return state is TitleLoaded ? state : null;
    }

    await until(
      () => loaded() != null,
      '$how: the title page loaded',
      within: _openBound,
    );
    final shown = loaded()!.title;
    final origin = shown.origin;
    _openFigures['kind'] = switch (origin) {
      TmdbOrigin(kind: TmdbKind.tv) => 'series',
      TmdbOrigin(kind: TmdbKind.movie) => 'movie',
      _ => origin.runtimeType.toString(),
    };
    _openFigures['anilist'] = shown.item.syncData?['anilist'] != null;
    expect(
      origin is TmdbOrigin &&
          origin.kind == TmdbKind.tv &&
          origin.id == ExploreSteps.tmdbIdOf(_animeCard),
      isTrue,
      reason:
          '$how opens the OVA as the TMDB series ani.zip links it to, '
          '${ExploreSteps.tmdbIdOf(_animeCard)} (Ruling 3F-37): $origin',
    );
    expect(
      _openFigures['anilist'],
      isFalse,
      reason:
          "$how opens it with no AniList id: a series of two regular seasons "
          "fails 3K's gate (Rulings 3F-5 and 3F-37)",
    );
  }

  /// Row 1's first card in Anime mode is the stand-in's id 3, an OVA: trending
  /// puts the newest quarter first, then the highest score (Ruling 3F-37).
  void _expectAnimeCard() {
    final row = _live().anime.rows.first;
    final item = row is ExploreRowShown && row.items.isNotEmpty
        ? row.items.first
        : null;
    expect(
      item is ExploreAniListItem &&
          item.media.id == _animeCard &&
          item.media.format == 'OVA',
      isTrue,
      reason:
          "row 1's first card in Anime mode is AniList's stand-in's id 3, an "
          "OVA, by trending's order (Ruling 3F-37): $item",
    );
  }

  /// In Anime mode the Title Lang chip shows the title language, English, as
  /// text: no stop and no × (Ruling 3F-10). Whether it does goes in the line.
  void _expectTitleLanguageText() {
    final label = _l10n.exploreTitleLanguageChip(_l10n.english);
    final chips = [
      for (final element
          in find.byType(NfInputChip, skipOffstage: false).evaluate())
        if (element.widget case final NfInputChip chip when chip.label == label)
          chip,
    ];
    final chip = chips.length == 1 ? chips.single : null;
    final text = chip != null && chip.stopId == null && chip.onRemove == null;
    _animeFigures['title_lang'] = text;
    expect(
      text,
      isTrue,
      reason:
          'in Anime mode the Title Lang chip shows English as text, with no '
          'stop and no × (Ruling 3F-10): $chip',
    );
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
      reason: '$how, View details first (Ruling 3F-17): $rows',
    );
  }

  /// The overlay [surface] is the 560 dp dialog on [what] (Ruling 3F-11).
  void _expectDialogWidth(Finder surface, String what) {
    expect(
      tester.getSize(surface).width,
      moreOrLessEquals(560, epsilon: _slack),
      reason: 'the overlay opens as a 560 dp dialog on $what (Ruling 3F-11)',
    );
  }

  /// Rows 1 and 2 of [mode], each shown with its first card's art drawn:
  /// posters in TMDB mode, covers in Anime mode. The page is scrolled on, a
  /// half view at a time, until a row is built ([_scrollUntilBuilt]).
  Future<void> _expectPosters(ExploreMode mode) async {
    for (var row = 0; row < 2; row++) {
      await _scrollUntilBuilt(mode, _slot(mode, row), 'row ${row + 1}');
      await until(() => _rowShown(mode, row), 'row ${row + 1} shown');
      final card = await revealStop(
        'explore-${mode.name}.$row.0',
        "row ${row + 1}'s first card",
      );
      await until(
        () => _holdsImage(card),
        "row ${row + 1}'s first card's art drawn",
      );
    }
  }

  /// TMDB's figures as they are measured: its rows shown, and the hero's
  /// slides.
  void _recordTmdb() {
    final feed = _live().tmdb;
    _tmdbFigures['rows'] = feed.rows.whereType<ExploreRowShown>().length;
    final hero = feed.hero;
    _tmdbFigures['hero'] = hero is ExploreHeroShown ? hero.slides.length : 0;
  }

  /// Anime's rows shown, as they are measured.
  void _recordAnime() {
    _animeFigures['rows'] = _live().anime.rows
        .whereType<ExploreRowShown>()
        .length;
  }

  // -- Driving ----------------------------------------------------------------

  /// Taps or clicks the overlay's row [stop], [what], and waits for the
  /// draft to hold it.
  Future<void> _pick(String stop, String what) async {
    await hit(stop);
    await until(() => _picked(stop), '$what picked into the draft');
  }

  /// Scrolls [mode]'s page down, half its view at a time, until [target] is
  /// built, onstage or off; it fails, naming [what], at the page's end
  /// without it. The page builds a row only near its view, and the suite
  /// moves it itself, so no fling carries it past a row it then lets go.
  Future<void> _scrollUntilBuilt(
    ExploreMode mode,
    Finder target,
    String what,
  ) async {
    for (var i = 0; i < _scrollSteps && target.evaluate().isEmpty; i++) {
      final position = explorePosition(mode);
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
      reason: "Explore's ${mode.name} page, scrolled down, builds $what",
    );
  }

  /// Scrolls the overlay [surface]'s list down, half its view at a time,
  /// until [target] is built; it fails, naming [what], at the list's end
  /// without it.
  Future<void> _scrollListUntilBuilt(
    Finder surface,
    Finder target,
    String what,
  ) async {
    for (var i = 0; i < _scrollSteps && target.evaluate().isEmpty; i++) {
      final position = _listIn(surface);
      if (position == null ||
          position.pixels >= position.maxScrollExtent - _slack) {
        break;
      }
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
      reason: "the overlay's list, scrolled down, builds $what",
    );
  }

  /// [mode]'s page put back at its top, by the suite itself, and held still.
  Future<void> _toTop(ExploreMode mode) async {
    explorePosition(mode).jumpTo(0);
    await tester.pump();
    await _stillOffset(mode);
  }

  /// Drags [mode]'s page down, each drag held still before it lets go, until
  /// under half of the hero shows, which holds its slide: the hero pauses
  /// with under half of it in view (Ruling 3C-5). At most four drags.
  Future<void> _hideHalfTheHero(ExploreMode mode) async {
    await _toTop(mode);
    for (var i = 0; i < 4 && _heroInView(mode) >= 0.5; i++) {
      final hero = tester.getRect(find.byType(ExploreHero));
      final view = tester.getRect(explorePage(mode));
      final by = hero.center.dy - view.top + _pastHalf;
      await heldDrag(explorePage(mode), Offset(0, -by));
      await _stillOffset(mode);
    }
    expect(
      _heroInView(mode),
      lessThan(0.5),
      reason: "Anime's page dragged down until under half of the hero shows",
    );
    expect(
      find.byType(ExploreHero),
      findsOneWidget,
      reason: 'the hero still shows, in part',
    );
  }

  // -- Reading ----------------------------------------------------------------

  /// [mode]'s rows as Explore's view shows them.
  List<ExploreRowView> _rowsOf(ExploreMode mode) {
    final view = exploreView();
    final body = view.body;
    expect(
      view.mode == mode && body is ExplorePage,
      isTrue,
      reason: "Explore shows ${mode.name}'s page",
    );
    return (body as ExplorePage).rows;
  }

  /// The title of [mode]'s row [row]'s first card, as the view shows it.
  String _firstTitle(ExploreMode mode, int row) =>
      _rowsOf(mode)[row].items.first.title;

  /// Explore's feed, read while Explore shows: live, as its controller
  /// listens to it.
  ExploreFeedLive _live() {
    final state = container.read(exploreFeedProvider);
    if (state is ExploreFeedLive) return state;
    fail("Explore's feed reads $state while Explore shows, not live");
  }

  /// Whether [mode]'s row [row] reads shown in the feed.
  bool _rowShown(ExploreMode mode, int row) {
    final state = container.read(exploreFeedProvider);
    return state is ExploreFeedLive &&
        state.feedOf(mode).rows[row] is ExploreRowShown;
  }

  /// How many titles [mode]'s row [row] shows, by the feed.
  int _rowItems(ExploreMode mode, int row) {
    final load = _live().feedOf(mode).rows[row];
    return load is ExploreRowShown ? load.items.length : 0;
  }

  /// Whether [mode]'s hero reads shown in the feed.
  bool _heroShown(ExploreMode mode) {
    final state = container.read(exploreFeedProvider);
    return state is ExploreFeedLive &&
        state.feedOf(mode).hero is ExploreHeroShown;
  }

  /// Whether [mode]'s page is at rest: Explore built in [mode], its hero,
  /// while built, landed, and each built row landed, shown, empty or failed,
  /// but for a row that is gone while TMDB's page is narrowed, which nothing
  /// asks (plan 3S, decision 18).
  bool _atRest(ExploreMode mode) {
    if (!exploreBuilt()) return false;
    final state = container.read(exploreFeedProvider);
    if (state is! ExploreFeedLive || state.mode != mode) return false;
    final feed = state.feedOf(mode);
    final hero = feed.hero;
    if (find.byType(ExploreHero, skipOffstage: false).evaluate().isNotEmpty &&
        (hero is ExploreHeroIdle || hero is ExploreHeroLoading)) {
      return false;
    }
    final narrowed = exploreView().narrowed;
    for (final row in _builtRows(mode)) {
      if (narrowed && !exploreHasTmdbRow(row, narrowed: true)) continue;
      final load = feed.rows[row];
      if (load is ExploreRowIdle || load is ExploreRowLoading) return false;
    }
    return true;
  }

  /// The places of [mode]'s rows the page has built, onstage or not.
  List<int> _builtRows(ExploreMode mode) => [
    for (final element
        in find.byType(ExploreRowSlot, skipOffstage: false).evaluate())
      if ((element.widget as ExploreRowSlot).mode == mode)
        (element.widget as ExploreRowSlot).index,
  ];

  /// The places of [mode]'s rows built wholly past the page's view, above or
  /// below it.
  List<int> _builtPastView(ExploreMode mode) {
    final view = tester.getRect(explorePage(mode));
    final past = <int>[];
    for (final element
        in find.byType(ExploreRowSlot, skipOffstage: false).evaluate()) {
      final slot = element.widget as ExploreRowSlot;
      final box = element.renderObject;
      if (slot.mode != mode ||
          box is! RenderBox ||
          !box.hasSize ||
          !box.attached) {
        continue;
      }
      final rect = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      if (rect.top >= view.bottom + _slack ||
          rect.bottom <= view.top - _slack) {
        past.add(slot.index);
      }
    }
    return past;
  }

  /// [mode]'s row [row]'s slot.
  Finder _slot(ExploreMode mode, int row) => find.byWidgetPredicate(
    (widget) =>
        widget is ExploreRowSlot && widget.mode == mode && widget.index == row,
    description: '${mode.name} row ${row + 1}',
  );

  /// [mode]'s page's offset once it has held still 400 ms, the page built
  /// first: a scroll the step's last move may still animate.
  Future<double> _stillOffset(ExploreMode mode) async {
    await until(
      () => explorePage(mode).evaluate().isNotEmpty,
      "Explore's ${mode.name} page built",
    );
    return _readStill(() => exploreOffset(mode), "Explore's ${mode.name} page");
  }

  /// The offset along the rail [id], `explore-<mode>.<k>`, once it has held
  /// still 400 ms, the rail built first: a scroll along it that the step's
  /// last press may still animate.
  Future<double> _stillRailOffset(String id) async {
    await until(
      () => _railScroll(id).evaluate().isNotEmpty,
      'the rail $id built',
    );
    return _readStill(() => _railOffset(id), 'the rail $id');
  }

  /// What [read] reads once it has held still 400 ms, read every 100 ms,
  /// pumping. At 10 s it fails, naming [what] and its last reading.
  Future<double> _readStill(double Function() read, String what) async {
    final clock = Stopwatch()..start();
    final still = Stopwatch()..start();
    var last = read();
    while (still.elapsed < _stillFor) {
      if (clock.elapsed >= _stillBound) {
        throw TestFailure(
          'Timed out after ${_stillBound.inSeconds} s waiting for $what to '
          'hold still: $last.',
        );
      }
      await tester.pump(_step);
      final now = read();
      if ((now - last).abs() > _slack) {
        last = now;
        still.reset();
      }
    }
    return last;
  }

  /// How much of the hero shows in [mode]'s page's view, from 0 to 1.
  double _heroInView(ExploreMode mode) {
    final hero = find.byType(ExploreHero);
    if (hero.evaluate().isEmpty) return 0;
    final box = tester.getRect(hero);
    final seen = box.intersect(tester.getRect(explorePage(mode)));
    if (box.height <= 0 || seen.height <= 0 || seen.width <= 0) return 0;
    return seen.height / box.height;
  }

  /// The key of the hero's first slide, which a hero built afresh starts on
  /// when its kept slide is gone (`explore_hero.dart`); else null.
  String? _firstSlide() {
    final heroes = find.byType(NfHero).evaluate();
    if (heroes.isEmpty) return null;
    final slides = (heroes.first.widget as NfHero).slides;
    return slides.isEmpty ? null : slides.first.key;
  }

  /// The slide the hero shows: the one its art is named for,
  /// `'<semanticLabel ?? title>, <position>'` (Ruling 3C-8); else null.
  NfHeroSlide? _shownSlide() {
    final heroes = find.byType(NfHero).evaluate();
    final arts = find
        .byWidgetPredicate(
          (widget) => widget is NfInteractive && widget.stopId == _heroStop,
        )
        .evaluate();
    if (heroes.isEmpty || arts.isEmpty) return null;
    final hero = heroes.first.widget as NfHero;
    final label = (arts.first.widget as NfInteractive).semanticLabel;
    final slides = hero.slides;
    for (var i = 0; i < slides.length; i++) {
      final slide = slides[i];
      if (label ==
          '${slide.semanticLabel ?? slide.title}, '
              '${hero.positionLabel(i + 1, slides.length)}') {
        return slide;
      }
    }
    return null;
  }

  /// Whether the hero shows a slide with its backdrop drawn in its art, one
  /// of [backdrops] when they are given, and with [logo] its logo drawn in
  /// its title's box too.
  bool _heroDrawn({required bool logo, Set<String>? backdrops}) {
    final slide = _shownSlide();
    final backdrop = slide?.backdropUrl;
    if (slide == null || backdrop == null) return false;
    if (backdrops != null && !backdrops.contains(backdrop)) return false;
    if (!_drawnIn(
      find.byKey(const ValueKey<String>('nf.hero.art')),
      backdrop,
    )) {
      return false;
    }
    if (!logo) return true;
    final mark = slide.logoUrl;
    return mark != null &&
        _drawnIn(find.byKey(const ValueKey<String>('nf.hero.title')), mark);
  }

  /// Whether an `NfArtwork` of [url] under [within] has its picture decoded
  /// and drawn.
  bool _drawnIn(Finder within, String url) {
    final artworks = find.descendant(
      of: within,
      matching: find.byWidgetPredicate(
        (widget) => widget is NfArtwork && widget.url == url,
      ),
    );
    return artworks.evaluate().any(_holdsPicture);
  }

  /// Whether [finder]'s widget holds a picture decoded and drawn.
  bool _holdsImage(Finder finder) => finder.evaluate().any(_holdsPicture);

  /// Whether [element] holds a `RawImage` with its picture decoded.
  static bool _holdsPicture(Element element) {
    var found = false;
    void visit(Element child) {
      if (found) return;
      final widget = child.widget;
      if (widget is RawImage && widget.image != null) {
        found = true;
        return;
      }
      child.visitChildren(visit);
    }

    element.visitChildren(visit);
    return found;
  }

  /// The kinds of the chips with a × in the chip row, in its order:
  /// `genre`, `year`, `rating` and `language` (`explore-chips.<kind>`).
  List<String> _chipKinds() => [
    for (final element
        in find.byType(NfInputChip, skipOffstage: false).evaluate())
      if ((element.widget as NfInputChip).stopId case final stop?
          when stop.startsWith('explore-chips.'))
        stop.substring('explore-chips.'.length),
  ];

  /// What the chip of [kind] says.
  String? _chipLabel(String kind) {
    for (final element
        in find.byType(NfInputChip, skipOffstage: false).evaluate()) {
      final chip = element.widget as NfInputChip;
      if (chip.stopId == 'explore-chips.$kind') return chip.label;
    }
    return null;
  }

  /// Filters' count, null for none (Ruling 3F-15): a disc's on a phone held
  /// upright, a button's on a TV, and in the page's own pill elsewhere.
  int? _filtersCount() {
    for (final element in find.byType(NfPagePill).evaluate()) {
      for (final action in (element.widget as NfPagePill).actions) {
        if (action.stopId == exploreFiltersStop) return action.count;
      }
    }
    for (final element in find.byType(ExploreHeader).evaluate()) {
      int? count;
      var found = false;
      void visit(Element child) {
        switch (child.widget) {
          case NfButton(stopId: exploreFiltersStop, count: final shown) ||
              NfIconButton(stopId: exploreFiltersStop, count: final shown):
            count = shown;
            found = true;
          default:
            if (!found) child.visitChildren(visit);
        }
      }

      element.visitChildren(visit);
      if (found) return count;
    }
    return null;
  }

  /// The overlay's row [stop], as built, or null.
  NfMenuRow? _menuRow(String stop) {
    final found = find
        .byWidgetPredicate(
          (widget) => widget is NfMenuRow && widget.stopId == stop,
        )
        .evaluate();
    return found.isEmpty ? null : found.first.widget as NfMenuRow;
  }

  /// Whether the overlay's row [stop] is the draft's.
  bool _picked(String stop) => _menuRow(stop)?.selected ?? false;

  /// The overlay, as a touch device opens it: a phone's sheet, a tablet's
  /// dialog (Ruling 3F-11).
  Finder _formSurface() => find.byType(
    suiteForm == SuiteForm.phone ? NfSheetSurface : NfDialogSurface,
  );

  /// The overlay [surface]'s list's scroll position: its vertical
  /// scrollable, under the tabs.
  ScrollPosition? _listIn(Finder surface) {
    for (final element
        in find
            .descendant(of: surface, matching: find.byType(Scrollable))
            .evaluate()) {
      if (element is StatefulElement) {
        final state = element.state;
        if (state is ScrollableState && state.position.axis == Axis.vertical) {
          return state.position;
        }
      }
    }
    return null;
  }

  /// What scrolls under the rail [id], `explore-<mode>.<k>`, in view or not:
  /// the rail's own scrollable first, and nothing while the rail isn't built,
  /// where a finder that ended in `first` would throw.
  Finder _railScroll(String id) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is NfRail && widget.id == id,
      skipOffstage: false,
    ),
    matching: find.byType(Scrollable, skipOffstage: false),
    skipOffstage: false,
  );

  /// The offset along the rail [id], built.
  double _railOffset(String id) =>
      tester.state<ScrollableState>(_railScroll(id).first).position.pixels;

  /// The title of the rail [id], `explore-<mode>.<k>`.
  String _railTitle(String id) => tester
      .widget<NfRail>(
        find.byWidgetPredicate(
          (widget) => widget is NfRail && widget.id == id,
          skipOffstage: false,
        ),
      )
      .title;

  /// The title of [grid]'s first card, or null before one is built.
  String? _gridTitle(Finder grid) {
    final cards = find
        .descendant(of: grid, matching: find.byType(NfPosterCard))
        .evaluate();
    return cards.isEmpty ? null : (cards.first.widget as NfPosterCard).title;
  }

  // -- Waiting ----------------------------------------------------------------

  /// Waits until every built row of [mode] and its hero have landed
  /// ([_atRest]).
  Future<void> _untilAtRest(ExploreMode mode) => until(
    () => _atRest(mode),
    "Explore's ${mode.name} page at rest, its hero and each built row "
    'landed',
    within: _landBound,
  );
}

/// The list request [list] asks once a filter is set, by its path at TMDB's
/// stand-in and its sort: discover's, as `tmdb_lists.dart`'s table gives them
/// (Ruling 3A-15).
String _askOf(TmdbList list) => switch (list) {
  TmdbList.trendingAll ||
  TmdbList.popularMovies => '/3/discover/movie popularity.desc',
  TmdbList.trendingTv ||
  TmdbList.popularTv ||
  TmdbList.onTheAirTv => '/3/discover/tv popularity.desc',
  TmdbList.nowPlayingMovies => '/3/discover/movie release_date.desc',
  TmdbList.topRatedMovies => '/3/discover/movie vote_average.desc',
  TmdbList.topRatedTv => '/3/discover/tv vote_average.desc',
  TmdbList.airingTodayTv => '/3/discover/tv first_air_date.desc',
};

/// Whether the request at [path] with [query] is discover's with [filters],
/// its titles in en-US, filtered by the Explore language [language]'s part
/// (Rulings 3F-9 and 3F-12): each filter's own parameter, and none for a
/// filter not set. It reads those parameters alone, never the key's.
bool _carries(
  String path,
  Map<String, String> query,
  ExploreFilters filters,
  String language,
) {
  if (!path.startsWith('/3/discover/')) return false;
  final films = path == '/3/discover/movie';
  final year = filters.year;
  final rating = filters.rating;
  final part = language == kExploreDefaultLanguage
      ? null
      : language.split('-').first;
  return query['language'] == kExploreDefaultLanguage &&
      query['with_genres'] == filters.genre?.id &&
      query[films ? 'primary_release_year' : 'first_air_date_year'] ==
          (year == null ? null : '$year') &&
      query['vote_average.gte'] ==
          (rating == null ? null : '${rating.toDouble()}') &&
      query['with_original_language'] == part;
}

/// How many files under the app's support folder hold TMDB's stand-in's
/// made-up key, sought in every file, executables included (`filesHolding`'s
/// default; Rulings 3F-30 and 3H-47): the line's `key_files`, counted in the
/// suite's `finally`, whatever the run found, before anything is taken back.
/// Null with no app or no servers started. It never throws, since a throw
/// there would hide the run's own failure: a count that fails is printed as
/// an `EXPLORE_SCREEN` line, by its type alone, and gives null. It never
/// names the key, nor a file that holds it.
int? _keyFilesOf(ProviderContainer? app, ExploreSteps? steps) {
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
