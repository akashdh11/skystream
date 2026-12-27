import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        NfButton,
        NfButtonSize,
        NfContext,
        NfHero,
        NfHeroAction,
        NfHeroActionKind,
        NfHeroSlide,
        NfIcons;
import 'package:sky_core/sky_core.dart' show MultimediaContentType, TitleTarget;
import 'package:sky_data/sky_data.dart' show Bookmark;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_add.dart';
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/hero_held.dart';
import 'package:skystream/common/browse/listing_address.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/listed_titles.dart'
    show listedAs, listedTitlesProvider;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatchingItem;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/playback/other_player.dart'
    show otherPlayerProvider;
import 'package:skystream/common/widgets/hero_backdrop_scale.dart';
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/features/home/application/home_controller.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/features/home/presentation/home_header_layout.dart';
import 'package:skystream/features/profiles/profiles.dart'
    show showsProfilePicture;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The hero's focus group, and the prefix of its stops: the art
/// (`home-hero.art`, a TV's one stop, and Home's first focus there over rows),
/// the actions, and on a desktop previous, next, the queue's thumbnails and the
/// pause toggle.
const String _heroId = 'home-hero';

/// The header's provider pill, which Up on the art focuses (TVN-12, R3-10).
const String _pillStop = 'home-pill';

/// Where Home's page storage keeps the key of the slide shown (Ruling 3E-5).
const String _slideStorage = 'home.hero.slide';

/// The ids of a slide's actions, in their row (Ruling 3E-8): their stops are
/// `home-hero.<id>`.
const String _playId = 'play';
const String _bookmarkId = 'bookmark';
const String _infoId = 'info';

/// Home's hero (plan 3E, Ruling 3E-8; R3-13 to R3-17, HOME-01 to HOME-08): the
/// titles of [hero]'s section, one at a time, over the kit's `NfHero`, whose
/// frame, change, rotation and pauses are the kit's own (Ruling 3C-2 on).
///
/// ## Its slides
///
/// One for each of [hero]'s titles, in order: [homeHeroOf]'s first seven
/// with a backdrop, or, when none has one, its first seven with a poster
/// (R3-13). A slide
/// is keyed by the title's identity, its target's query without its name, so
/// it keeps its key from the snapshot to live, however the listing names the
/// title, and the hero keeps it shown across a landing (3C's carry). It shows
/// the title's backdrop and logo with the title's art headers, a blank
/// address being none. In a section whose pictures are wide ([HomeHero.wide])
/// a title with no backdrop shows its row's picture, which is no poster
/// (plan 3I, decision 24), as its own page does. Any other title with no
/// backdrop shows its poster (the owner, 26 December 2026: most providers give
/// nothing else), which the kit never stretches wide: `NfHeroSlide.posterUrl`.
/// With neither it shows over the kit's surface, with its logo or its title.
/// Nothing is written over the title or the logo: the provider stands in the meta
/// row (the owner, 26 December 2026). That row is [providerName] (HOME-03), the
/// type's word, none for a type that says nothing, then the year and the rating
/// where the provider's list sends them (plan 3S, H5). It has no genres: few lists
/// send any, and asking for them would load each title's page.
///
/// **3D's M13, recorded, not suppressed:** the snapshot keeps no art header,
/// so with a provider that sends them each slide's picture changes from none
/// to some at the step to live. The slide takes them, and its picture is
/// fetched again with them: one that failed for want of them gives way to
/// the kit's surface, and the real picture fades in as it lands. Counting
/// such a change as none would hold the failed picture for the slide's turn.
///
/// ## Its actions
///
/// None on a TV, where the art is the hero's one stop and OK opens the title
/// (plan 3S, decision 6). Elsewhere:
///
/// - **Play**, primary (HOME-04, R3-6): opens the title, asked to play as it
///   opens. It says "Resume" for a title of Continue watching that goes on
///   where it was left ([ContinueWatchingItem.resumes]), as the title's own
///   page does, unless the person's other player takes no place.
/// - **Bookmark**, a toggle (HOME-05, R3-15), for a title listed by an
///   address ([listingAddressOf]): its state is the newest bookmark made from
///   that address, as it changes (`bookmarkMadeFromProvider`, one for each
///   title, rule 8). A press adds the title through the bookmark toggle, made
///   from that address, its load under a scope of its own that the hero
///   cancels as it goes (rule 11), or removes the bookmark shown. While an
///   add runs its press is held, and a second adds nothing; the kit gives an
///   icon action no spinner, so it holds its place, and its focus. An add that
///   fails says so in a toast. An AniList title is listed by `anilist:<id>`,
///   so it has one (plan 3F, Ruling 3F-6); a title with no address, a blank
///   one, has no Bookmark (Task 3E-5).
/// - **More info** (HOME-06): opens the title.
///
/// On a desktop Bookmark and More info carry their words (H6), where the words'
/// room holds the three buttons whole; elsewhere they are glyphs, as on a phone
/// and a tablet. Bookmark says "Bookmark" whether or not the title has one, so
/// More info keeps its place: its glyph fills, and a screen reader hears
/// "Bookmark", on or off, as from the glyph alone.
///
/// A tap on the art and OK on it open the title too. Up on the art focuses
/// the header's pill (TVN-12, R3-10).
///
/// ## Its slide, kept
///
/// The key of the slide shown is written to the page's storage at each
/// change (Ruling 3E-5), the storage `TabMemory` keeps for Home's page, and
/// a hero built again starts on that slide while its title is still listed,
/// else on the first.
///
/// ## The kit's, left to it
///
/// The queue ("Up next"), with previous, next and the pause toggle at the end of
/// its heading, shows on a large window alone (plan 3S, decision 7; H9 and H10);
/// under Reduce Motion and a screen reader the
/// hero holds still with no toggle; the precache waits for the last slide's
/// release, so one backdrop is decoded at rest.
///
/// On a TV the hero spans the page from the rail's edge ([ShellInsets]), its
/// card a gutter in from both of its sides, as the skeleton's box is (Ruling
/// 3C-37); elsewhere the art runs from edge to edge of the window (plan 3S,
/// decision 1).
///
/// ## How large its backdrops are
///
/// The hero decodes its backdrops, and their precache, at the fraction of
/// their drawn width that [heroBackdropScaleOf] gives for the device and the
/// art's box (`NfHero.backdropDecodeScale`), the one rule Home's hero and
/// Explore's read (plan 3F, Ruling 3F-16): at ¾ on TV-low, by the device's
/// facts (`deviceFactsProvider`; plan 3E's lever 2, Ruling 3E-24), and on a
/// phone and a tablet no wider than 1,280 and 1,920 pixels (plan 3S, decision
/// 8).
///
/// ## Its route, read through a note
///
/// Up from the art focuses the header's pill on the hero's route, whose key
/// it reads through a note round the hero ([RouteNote]), never with its
/// own context: a page pushed over Home or popped builds the note alone, and
/// not the hero (Ruling 3E-58).
///
/// ## Clear of the pills
///
/// Off a TV the header lies over the art, with the shell's pill where that lies
/// at the top: the hero's words keep clear of both
/// ([HomeHeaderLayout.contentTopInset], the kit's `contentTopInset`), its parts
/// dropping in the kit's order, at any status bar and text size (Ruling
/// 3E-47(a); plan 3S, decision 9). The wordmark lies bare on the art, whose
/// shade reaches down to its foot ([HomeHeaderLayout.wordsAboveFoot]).
class HomeHeroView extends ConsumerStatefulWidget {
  /// The hero of [hero]'s titles, from the provider called [providerName].
  const HomeHeroView({
    super.key,
    required this.hero,
    required this.providerName,
  });

  /// The section and the titles it shows.
  final HomeHero hero;

  /// The provider's name: the meta row's first part.
  final String providerName;

  @override
  ConsumerState<HomeHeroView> createState() => _HomeHeroViewState();
}

class _HomeHeroViewState extends ConsumerState<HomeHeroView> {
  /// What every bookmark add of the hero runs under, each with a scope of its
  /// own made from it: cancelled as the hero goes, when its adds are no
  /// longer wanted (rule 11).
  final CallScope _adds = CallScope();

  /// The listing addresses whose add runs: each one's press is held until
  /// its add answers.
  final Set<String> _adding = {};

  /// The slides, and what they were made from: the hero, the provider's name
  /// and the strings. Made again only when one of those changes, so a build
  /// that changes none hands the kit the same list.
  List<NfHeroSlide> _slides = const [];
  HomeHero? _slidesHero;
  String? _slidesName;
  AppLocalizations? _slidesL10n;

  /// The key the focus memory names the hero's route by, as the note round
  /// the hero last heard it ([RouteNote]): read without depending on the
  /// route (Ruling 3E-58).
  Object? _routeKey;

  @override
  void dispose() {
    _adds.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hero = widget.hero;
    final items = hero.items;
    final slides = _slidesOf(l10n);
    final device = context.nf.device;
    // Each title's bookmark, made from where it was listed, one provider for
    // each title. A TV's hero has no Bookmark, and asks for no action.
    final marks = <Bookmark?>[
      if (device != DeviceClass.tv)
        for (final item in items)
          switch (listingAddressOf(item.target)) {
            null => null,
            final address => ref.watch(bookmarkMadeFromProvider(address)).value,
          },
    ];
    // Whether the person's other player takes a place; null where ours plays.
    final takesPlace = ref.watch(
      otherPlayerProvider.select((other) => other?.takesPlace),
    );
    // Whether each title goes on where it was left, one answer for each: the
    // hero is built again only as one of them changes.
    final listed = ref.watch(listedTitlesProvider).value ?? const {};
    final goOn = <bool>[
      if (device != DeviceClass.tv && takesPlace != false)
        for (final item in items)
          ref.watch(
            homeControllerProvider.select(
              (view) => _goesOn(
                item.target,
                view.continueWatching,
                listed: listed,
                isOurs: takesPlace == null,
              ),
            ),
          ),
    ];
    // Off a TV the header lies over the art, and the shell's pill with it: the
    // words keep clear of them (Ruling 3E-47(a)).
    final header = HomeHeaderLayout.of(
      context,
      hasPicture: showsProfilePicture(ref),
    );
    final topInset = header.contentTopInset;
    final art = Size(
      MediaQuery.sizeOf(context).width,
      NfHero.heightOf(context, contentTopInset: topInset),
    );
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // How large the backdrops decode, by the device's facts, through the one
    // rule both heroes read (plan 3F, Ruling 3F-16).
    final backdropScale = ref.watch(
      deviceFactsProvider.select(
        (facts) => heroBackdropScaleOf(
          facts,
          device: device,
          art: art,
          devicePixelRatio: pixelRatio,
        ),
      ),
    );
    final worded = device == DeviceClass.desktop && _wordsFit(l10n);
    final Widget view = NfHero(
      id: _heroId,
      slides: slides,
      positionLabel: l10n.homeSlidePosition,
      actionsFor: (index) => _actionsOf(
        items[index],
        marks[index],
        l10n,
        resumes: goOn.elementAtOrNull(index) ?? false,
        worded: worded,
      ),
      onOpen: (index) => _open(items[index]),
      onUp: _focusPill,
      onSlideChanged: (index) => _remember(slides[index]),
      initialSlide: _storedSlide(slides),
      onPausedChanged: (isHeld) =>
          ref.read(heroHeldProvider.notifier).remember(isHeld: isHeld),
      initiallyPaused: ref.read(heroHeldProvider),
      queueLabel: l10n.upNext,
      pauseLabel: l10n.homePauseSlideshow,
      playLabel: l10n.homePlaySlideshow,
      previousLabel: l10n.homePreviousSlide,
      nextLabel: l10n.homeNextSlide,
      contentTopInset: topInset,
      // Under the status too, where that lies beside the words.
      coveredTop: device == DeviceClass.tv
          ? null
          : math.max(topInset, header.extent),
      wordsAboveFoot: header.wordsAboveFoot,
      backdropDecodeScale: backdropScale,
    );
    return RouteNote(
      onRoute: (_, routeKey) => _routeKey = routeKey,
      child: device != DeviceClass.tv
          ? view
          // A TV's page starts at the rail's edge (Ruling 3C-37).
          : Padding(
              padding: EdgeInsetsDirectional.only(
                start: ShellInsets.of(context).start,
              ),
              child: view,
            ),
    );
  }

  /// The slides of the hero's titles, in [l10n]'s words: see the class doc.
  List<NfHeroSlide> _slidesOf(AppLocalizations l10n) {
    final hero = widget.hero;
    final name = widget.providerName;
    if (identical(l10n, _slidesL10n) &&
        name == _slidesName &&
        hero == _slidesHero) {
      return _slides;
    }
    _slidesHero = hero;
    _slidesName = name;
    _slidesL10n = l10n;
    return _slides = List.unmodifiable([
      for (final item in hero.items)
        NfHeroSlide(
          key: _keyOf(item.target),
          title: item.title,
          backdropUrl:
              _given(item.backdropUrl) ??
              (hero.wide ? _given(item.posterUrl) : null),
          backdropHeaders: item.artHeaders,
          posterUrl: hero.wide ? null : _given(item.posterUrl),
          posterHeaders: item.artHeaders,
          logoUrl: _given(item.logoUrl),
          logoHeaders: item.artHeaders,
          provider: name,
          type: _typeWordOf(item.type, l10n),
          year: switch (item.year) {
            null || 0 => null,
            final year => '$year',
          },
          rating: switch (item.score) {
            final score? when score > 0 => score.toStringAsFixed(1),
            _ => null,
          },
        ),
    ]);
  }

  /// Whether Play, Bookmark and More info fit side by side with their words in
  /// the room that the hero's words have: 520 dp, a medium window's, or the
  /// window between its gutters where that is less. Play counts as wide as
  /// "Resume" where that is wider, so all slides have the same buttons.
  bool _wordsFit(AppLocalizations l10n) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final room = math.min(
      520.0,
      MediaQuery.sizeOf(context).width - 2 * spacing.gutter,
    );
    double widthOf(String label) =>
        NfButton.widthOf(context, label, size: NfButtonSize.l) +
        tokens.sizes.buttonIconL +
        spacing.s8;
    final width =
        2 * spacing.s12 +
        math.max(widthOf(l10n.play), widthOf(l10n.resume)) +
        widthOf(l10n.bookmark) +
        widthOf(l10n.homeMoreInfo);
    return width <= room;
  }

  /// [item]'s actions, its bookmark [bookmark] made from where it was listed,
  /// or none: Play, which says "Resume" where the title [resumes], Bookmark
  /// where it has a listing address, then More info (Ruling 3E-8). These two
  /// say their words when [worded] (H6), and are glyphs when not.
  List<NfHeroAction> _actionsOf(
    BrowseItem item,
    Bookmark? bookmark,
    AppLocalizations l10n, {
    required bool resumes,
    required bool worded,
  }) {
    final address = listingAddressOf(item.target);
    final kind = worded ? NfHeroActionKind.secondary : NfHeroActionKind.icon;
    final does = bookmark == null
        ? l10n.addToBookmarks
        : l10n.removeFromBookmarks;
    return [
      NfHeroAction(
        id: _playId,
        label: resumes ? l10n.resume : l10n.play,
        kind: NfHeroActionKind.primary,
        icon: NfIcons.play,
        onPressed: () => _open(item, autoPlay: true),
      ),
      if (address != null)
        NfHeroAction(
          id: _bookmarkId,
          label: worded ? l10n.bookmark : does,
          name: l10n.bookmark,
          kind: kind,
          // A button with words has one glyph, a toggle's two.
          icon: worded && bookmark != null
              ? NfIcons.bookmarked
              : NfIcons.bookmark,
          selectedIcon: NfIcons.bookmarked,
          selected: bookmark != null,
          onPressed: () => _toggle(item, address, bookmark),
        ),
      NfHeroAction(
        id: _infoId,
        label: l10n.homeMoreInfo,
        kind: kind,
        icon: NfIcons.info,
        onPressed: () => _open(item),
      ),
    ];
  }

  /// Opens [item]'s title page, asked to play as it opens with [autoPlay]. The
  /// page is told that a wide section's picture is no poster, as by its row.
  void _open(BrowseItem item, {bool autoPlay = false}) => unawaited(
    ref
        .read(homeControllerProvider.notifier)
        .open(
          TitleSeed(widget.hero.wide ? item.inLandscape() : item),
          autoPlay: autoPlay,
        ),
  );

  /// Up on the art: focuses the header's pill, and says whether it did.
  bool _focusPill() {
    final routeKey = _routeKey;
    return routeKey != null &&
        FocusEngine.of(context).focusStop(routeKey, _pillStop);
  }

  /// Bookmark's press on [item], listed by [address], its bookmark
  /// [bookmark] as shown: removes it, or adds the title. Held while that
  /// title's add is written, so a second press adds nothing (HOME-05). The kit
  /// gives an icon action no spinner: it asserts one is never busy (plan 3C,
  /// Ruling 3C-56), so the action stays as it was, and keeps its focus.
  void _toggle(BrowseItem item, String address, Bookmark? bookmark) {
    if (_adding.contains(address)) return;
    if (bookmark != null) {
      unawaited(ref.read(bookmarkToggleProvider).remove(bookmark));
      return;
    }
    unawaited(_add(item, address));
  }

  /// Bookmarks [item]'s title, made from [address]: through the toggle, at once; a
  /// load that its key needs runs on until the hero goes. One
  /// that fails says so in a toast, while the hero is there: the one helper
  /// every browse surface adds through (`addBookmarkWithToast`, Ruling
  /// 3E-44, M3). The toggle's answer ends the hold; its bookmark then shows
  /// through the state.
  Future<void> _add(BrowseItem item, String address) async {
    _adding.add(address);
    try {
      await addBookmarkWithToast(
        context,
        ref.read(bookmarkToggleProvider),
        item,
        madeFrom: address,
        parent: _adds,
      );
    } finally {
      _adding.remove(address);
    }
  }

  /// Writes the key of [slide], which the hero now shows, to the page's
  /// storage (Ruling 3E-5).
  void _remember(NfHeroSlide slide) =>
      PageStorage.maybeOf(context)
          ?.writeState(context, slide.key, identifier: _slideStorage);

  /// The index among [slides] of the slide the page's storage keeps, else 0:
  /// where a hero built again starts.
  int _storedSlide(List<NfHeroSlide> slides) {
    final key = PageStorage.maybeOf(context)
        ?.readState(context, identifier: _slideStorage);
    if (key is! String) return 0;
    final at = slides.indexWhere((slide) => slide.key == key);
    return at < 0 ? 0 : at;
  }
}

/// Whether one of [watched], Continue watching's rows, is the title of [target]
/// and goes on where it was left: in our player, which [isOurs], or in the
/// person's other one.
bool _goesOn(
  TitleTarget target,
  List<ContinueWatchingItem> watched, {
  required Map<String, String> listed,
  required bool isOurs,
}) => watched.any(
  (item) =>
      (isOurs ? item.resumes : item.resumesHere) &&
      listedAs(target, item.target, listed),
);

/// A slide's key (Ruling 3E-8): the title's identity, [target]'s query
/// without its name, the same however a listing names the title.
String _keyOf(TitleTarget target) =>
    Uri(queryParameters: target.toQuery()..remove('name')).query;

/// [url], or null for none: a blank address is none, which the kit would
/// fetch.
String? _given(String? url) => url == null || url.trim().isEmpty ? null : url;

/// The word of [type] in the meta row, or none for a type that says nothing
/// (Ruling 3E-8).
String? _typeWordOf(MultimediaContentType? type, AppLocalizations l10n) =>
    switch (type) {
      MultimediaContentType.movie => l10n.movie,
      MultimediaContentType.series => l10n.series,
      MultimediaContentType.anime => l10n.anime,
      MultimediaContentType.livestream => l10n.searchTypeLive,
      MultimediaContentType.other || null => null,
    };
