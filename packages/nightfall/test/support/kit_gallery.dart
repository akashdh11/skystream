import 'package:material_ui/material_ui.dart';
// The barrel only: this file can name what the app can import and no more.
import 'package:nightfall/nightfall.dart';

/// One specimen of every public component of the kit, at rest, on one scrolling
/// page: what the kit gate (`kit_gate_test.dart`) pumps to prove that the whole
/// kit schedules no frame while nothing happens, and animates no transform
/// under Reduce Motion.
///
/// It imports the barrel and nothing else of the kit, so it can only draw what
/// the app can import: a component that is missing from the barrel is a compile
/// error here, and one that the barrel withholds cannot be drawn.
///
/// ## What is drawn
///
/// Each component once, and again where a state builds something else:
/// disabled, danger, selected, busy, in error, with a dot or a progress bar.
///
/// - Controls: buttons, icon buttons, chips and text fields; the picker pill,
///   an input chip that removes and one that is text, the status chip in its
///   four kinds, and a count badge; tabs with a count, and segments; the round
///   check, off, on and mixed.
///   An icon button with a count, a picker pill with a glyph, a button shaped
///   like a text field, and a row of tabs, one with a dot, and one of segments
///   that do not fit their box.
/// - The letter grid, with its Keyboard key, in a section of its own: its
///   labels are made-up words, since the kit takes no app string. Its keys
///   draw nothing new until one has focus.
/// - Feedback: spinners, skeletons, a section reveal and empty states.
/// - A title's parts: its facts in a row, a badge with a glyph among them, its
///   tags, and the card of what is still to come: a label alone, a time with
///   its date, and all of it on one line.
/// - A page that a pull refreshes, at rest: it draws nothing of its own.
/// - Headers, cards and rails, and the interaction primitives with the focus
///   ring in each place it can sit. The cards include card badges, a live one
///   among them, a ⋯ and a hover line, which a pointer shows; the rails a
///   one-line rail and one whose end is the header's text button. A row of
///   cells stands by itself.
/// - The frame of a row that has no rail: one that failed, with two buttons,
///   and one that loads.
/// - Media rows under their toolbar: a download with its bar, one with a
///   labelled action, an open show and an episode of it; and while several are
///   picked, a ticked row, a partly ticked show and an episode that isn't.
/// - A pushed page's header with a subtitle, and a poster grid of six cards in
///   a `CustomScrollView` of its own, as high as its rows: the page scrolls,
///   and the grid's own scroll view never does.
/// - Between that header and the grid, a header with a labelled button and an
///   icon button at its end, each in an `NfPageHeaderPart`.
/// - The hero, of three slides, with a line above its title,
///   every part of its meta row and three actions, and no backdrop or logo: the
///   gate gives no `NfArtworkScope`. It is drawn across the page, which gives
///   it the window's width off a TV and its own width on a TV, in from the
///   rail. Then the hero's queue on its own, of three slides with no backdrop,
///   on the page's gutters: a hero shows it on large windows alone, and the
///   gate draws it on every preset.
/// - Settings rows: a caption over a group of four, a page's, a toggle that is
///   on, one that is off and disabled, and a fact, each in its place in the
///   card; a row that leaves the app, a danger one and a busy one, each alone; a
///   note; a QR code and a code to type; a page of long text; and the switch on
///   its own, which a page draws only in a row.
/// - The glyph catalogue.
/// - The header of an add-on's catalog, an icon before its subtitle, and a grid
///   of six landscape cards, under the pushed page's header and poster grid.
/// - The six overlay surfaces, drawn statically as the goldens draw them (no
///   route is opened), an alert in a dialog, and a menu's rows in a popover.
/// - The toast host, with no toast up, and one `NfToastClearance` of the
///   gallery's own with every edge zero, so that it owns no edge and counts
///   nothing twice: it is the specimen of the clearance on every preset. The
///   sheet, side sheet and TV panel specimens are drawn inline and register
///   none (1C Ruling 147), and the bottom pill registers its own.
/// - The chrome that belongs to the device (`NavChrome`): the bottom pill in a
///   compact window, a top pill in a wider one and the rail on a TV. Off a TV
///   the rail is drawn in the page as well, so every preset draws it. The two
///   pills share the focus group `nav`, so one device shows only one of them.
///
/// Not drawn: the tokens and the theme (`pumpKit` installs them),
/// `NfOverlayRoute` and the `showNf*` presenters (they push routes), `NfToasts`
/// (an interface), and the values `NfNavItem`, `NfNavBadge`, `NfAction`,
/// `NfMenuAction` and `NfTab`, which the specimens are built from, and
/// `NfPickerOption`, which `showNfPicker` takes.
///
/// ## What is muted
///
/// Two things in the kit loop for as long as their ticker is on: `NfSpinner`,
/// and an `NfDownloadRing` whose progress nobody knows, which sits muted beside
/// the others. Three kinds of specimen hold one, and each sits in
/// `TickerMode(enabled: false)`, which is how a page under another one stops it
/// in the app (nf_spinner.dart): the four spinners themselves, the busy
/// `NfButton`s, and the `NfTextField` that is `validating`. A busy `NfRow` holds
/// a spinner too, and is told to keep it still (`NfRow.stillSpinner`), and so
/// is an extension's row (`NfExtensionControl.spins`). Nothing
/// else is muted, `NfSkeleton` included, which is static by design.
///
/// ## What it asks of the page
///
/// It fills the window it is given, as a page does, and scrolls: it is taller
/// than any preset, and nothing overflows in any of them, at 200 % text
/// included.
///
/// ## Where focus starts
///
/// An arrow key that finds nothing focused lands on the first stop in the tree,
/// the filled Play button. Which stop that is does not matter to the gate: a
/// tooltip that is showing holds a frame callback that asks for no frame
/// (`OverlayPortal` registers it with `scheduleNewFrame: false`), and the gate
/// reads `hasScheduledFrame` and not the callback count (1C Ruling 145).
///
/// On a TV the empty state's primary button takes focus once the first frame is
/// done, because an empty state starts focus there (FB-EMPTY-STATE), through
/// `InitialFocus` and never `autofocus` (1C Ruling 151): it is revealed, so the
/// page starts scrolled to it, and the first arrow key moves from it.
///
/// ## Its toasts
///
/// The gallery's toast host shows [toasts] when it is given one, which a test
/// keeps to show and dismiss toasts with, and else a controller of its own. It
/// never disposes one it was given.
Widget kitGallery({NfToastController? toasts}) => _KitGallery(toasts: toasts);

/// The key of the gallery's scroll view, the page: what a test finds to scroll
/// it or to read where it is.
const ValueKey<String> kitGalleryPage = ValueKey<String>('kit.gallery.page');

/// A press that does nothing: the specimens are controls at rest.
void _noop() {}
void _open(BuildContext _) {}

void _noSelect(String id) {}

void _noSubmit(String text) {}

void _noChoice(bool selected) {}

void _noNumber(int value) {}

void _noStep(int direction, {required bool held}) {}

String _percent(int value) => '$value%';

void _noOptions(Offset? at) {}

void _noOpen(int slide) {}

Future<void> _noRefresh() async {}

String _heroPosition(int number, int count) => '$number of $count';

/// The hero specimen's three actions: Play, More info and Bookmark, one of
/// each kind.
List<NfHeroAction> _heroActions(int slide) => const [
  NfHeroAction(
    id: 'play',
    label: 'Play',
    onPressed: _noop,
    kind: NfHeroActionKind.primary,
    icon: NfIcons.play,
  ),
  NfHeroAction(
    id: 'info',
    label: 'More info',
    onPressed: _noop,
    icon: NfIcons.info,
  ),
  NfHeroAction(
    id: 'bookmark',
    label: 'Bookmark',
    onPressed: _noop,
    kind: NfHeroActionKind.icon,
    icon: NfIcons.bookmark,
    selectedIcon: NfIcons.bookmarked,
  ),
];

const NfNavItem _search = NfNavItem(
  id: 'search',
  icon: NfIcons.search,
  label: 'Search',
);
const List<NfNavItem> _destinations = [
  NfNavItem(id: 'home', icon: NfIcons.home, label: 'Home'),
  NfNavItem(id: 'explore', icon: NfIcons.explore, label: 'Explore'),
  NfNavItem(id: 'library', icon: NfIcons.library, label: 'Library'),
  NfNavItem(
    id: 'settings',
    icon: NfIcons.settings,
    label: 'Settings',
    badge: NfNavBadge(semanticLabel: 'Settings, needs attention'),
  ),
];

/// What the menu specimen offers: a choice, with one destructive row last and
/// one that cannot be picked.
const List<NfMenuAction<String>> _menu = [
  NfMenuAction(label: 'View details', value: 'details', icon: NfIcons.info),
  NfMenuAction(label: 'Mark watched', value: 'watched', current: true),
  NfMenuAction(label: 'Download', value: 'download', enabled: false),
  NfMenuAction(
    label: 'Remove from history',
    value: 'remove',
    danger: true,
    icon: NfIcons.trash,
  ),
];

class _KitGallery extends StatefulWidget {
  const _KitGallery({this.toasts});

  /// The controller the toast host shows, or null for the gallery's own.
  final NfToastController? toasts;

  @override
  State<_KitGallery> createState() => _KitGalleryState();
}

class _KitGalleryState extends State<_KitGallery> {
  final ValueNotifier<bool> _suppressed = ValueNotifier<bool>(false);

  /// The gallery's own controller, made when it is given none.
  NfToastController? _own;

  NfToastController get _toasts =>
      widget.toasts ?? (_own ??= NfToastController());
  final TextEditingController _empty = TextEditingController();
  final TextEditingController _typed = TextEditingController(
    text: 'Interstellar',
  );
  final TextEditingController _invalid = TextEditingController(text: 'sky://');
  final TextEditingController _secret = TextEditingController(text: 'hunter2');
  final TextEditingController _locked = TextEditingController(text: 'Locked');
  final TextEditingController _checking = TextEditingController(text: 'abc');

  /// What the letter grid types into.
  final TextEditingController _gridText = TextEditingController();

  /// The text of the form's field.
  final TextEditingController _formText = TextEditingController();

  @override
  void dispose() {
    _suppressed.dispose();
    _own?.dispose();
    for (final controller in [
      _empty,
      _typed,
      _invalid,
      _secret,
      _locked,
      _checking,
      _gridText,
      _formText,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final chrome = FormFactor.of(context).navChrome;
    final tv = chrome == NavChrome.tvRail;
    final top = switch (chrome) {
      NavChrome.landscapeTopPill ||
      NavChrome.iconTopPill ||
      NavChrome.labelledTopPill => _topRoom,
      NavChrome.bottomPill || NavChrome.tvRail => 0.0,
    };
    final bottom = chrome == NavChrome.bottomPill ? _bottomRoom : 0.0;
    // The page makes room for its chrome, as the shell's pages do.
    final start = tv
        ? tokens.sizes.tvRailInset + tokens.sizes.tvRailWidth
        : 0.0;
    return NfToastHost(
      suppressed: _suppressed,
      controller: _toasts,
      // The one clearance of the gallery's own owns no edge, whatever else is
      // drawn: the specimen of the component, and nothing counted twice.
      child: NfToastClearance(
        // The page of an app is a `Material`, which gives its bare text the
        // theme's style and not the debug one.
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: SingleChildScrollView(
                  key: kitGalleryPage,
                  padding: EdgeInsetsDirectional.only(
                    start: start,
                    top: top + tokens.spacing.s16,
                    bottom: bottom + tokens.spacing.s24,
                  ),
                  child: _body(context, tv: tv),
                ),
              ),
              // The chrome registers the edges it owns with the toast host
              // itself (1C Rulings 142 and 147).
              Positioned.fill(child: _chrome(chrome)),
            ],
          ),
        ),
      ),
    );
  }

  /// The room a top pill takes at the top of the page.
  static const double _topRoom = 64;

  /// The room the page leaves for the bottom pill: 8 dp of lift, 60 of pill
  /// and some air.
  static const double _bottomRoom = 96;

  Widget _chrome(NavChrome chrome) => switch (chrome) {
    NavChrome.bottomPill => const NfBottomPill(
      items: _destinations,
      currentId: 'home',
      onSelect: _noSelect,
      search: _search,
    ),
    NavChrome.landscapeTopPill => _topPill(NfTopPillStyle.landscape),
    NavChrome.iconTopPill => _topPill(NfTopPillStyle.icon),
    NavChrome.labelledTopPill => _topPill(NfTopPillStyle.labelled),
    NavChrome.tvRail => const NfTvRail(
      items: [_search, ..._destinations],
      currentId: 'home',
      onSelect: _noSelect,
    ),
  };

  Widget _topPill(NfTopPillStyle style) => Align(
    alignment: AlignmentDirectional.topCenter,
    child: NfTopPill(
      items: _destinations,
      currentId: 'home',
      onSelect: _noSelect,
      search: _search,
      style: style,
    ),
  );

  /// The pill of a page's own controls, which stands beside a top pill: whole,
  /// and with its signs alone.
  Widget _pagePill() => const _Section(
    'The page\'s pill',
    children: [
      _Row([
        NfPagePill(
          most: 400,
          actions: [
            NfPillAction(
              icon: NfIcons.search,
              label: 'Search titles',
              stopId: 'gallery.pagePill.search',
              onPressed: _noop,
            ),
            NfPillAction(
              icon: NfIcons.filter,
              label: 'Filters',
              count: 2,
              stopId: 'gallery.pagePill.filters',
              onPressed: _noop,
            ),
          ],
          picker: NfPillPicker(
            label: 'Movies',
            icon: NfIcons.film,
            leads: true,
            stopId: 'gallery.pagePill.source',
            onPressed: _open,
          ),
        ),
        NfPagePill(
          most: 160,
          order: 3,
          actions: [
            NfPillAction(
              icon: NfIcons.refresh,
              label: 'Refresh',
              stopId: 'gallery.pagePill.refresh',
              onPressed: _noop,
            ),
          ],
          picker: NfPillPicker(
            label: 'A provider with a long name',
            icon: NfIcons.puzzle,
            stopId: 'gallery.pagePill.provider',
            onPressed: _open,
          ),
        ),
      ]),
    ],
  );

  Widget _body(BuildContext context, {required bool tv}) {
    final spacing = context.nf.spacing;
    final sections = <Widget>[
      _controls(context),
      if (FormFactor.of(context).navChrome
          case NavChrome.iconTopPill ||
              NavChrome.labelledTopPill ||
              NavChrome.landscapeTopPill)
        _pagePill(),
      _fields(context),
      _letterGrid(),
      _feedback(context),
      _titleParts(),
      _headersAndCards(context),
      _mediaRows(context),
      _rails(),
      _pageHeaderAndGrid(),
      _hero(),
      _heroQueue(),
      _settingsRows(),
      _primitives(context),
      _glyphs(context),
      _surfaces(context),
      // A rail of the TV is a chrome there, drawn beside the page.
      if (!tv) _tvRail(context),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in sections) ...[
          section,
          SizedBox(height: spacing.s32),
        ],
      ],
    );
  }

  // ---- Controls ---------------------------------------------------------

  Widget _controls(BuildContext context) {
    return _Section(
      'Buttons, icon buttons and chips',
      children: [
        const _Row([
          // The first stop in the tree: the arrow key that finds nothing
          // focused lands here.
          NfButton(
            label: 'Play',
            style: NfButtonStyle.filled,
            size: NfButtonSize.l,
            icon: NfIcons.play,
            stopId: 'gallery.play',
            onPressed: _noop,
          ),
          NfButton(
            label: 'Delete',
            danger: true,
            icon: NfIcons.trash,
            stopId: 'gallery.delete',
            onPressed: _noop,
          ),
          NfButton(label: 'Unavailable', onPressed: null),
        ]),
        _Row([
          for (final style in NfButtonStyle.values)
            for (final size in NfButtonSize.values)
              NfButton(
                label: '${style.name} ${size.name}',
                style: style,
                size: size,
                stopId: 'gallery.button.${style.name}.${size.name}',
                onPressed: _noop,
              ),
        ]),
        _Row([
          for (final style in NfIconButtonStyle.values)
            for (final size in NfButtonSize.values)
              NfIconButton(
                icon: NfIcons.more,
                tooltip: 'More, ${style.name} ${size.name}',
                style: style,
                size: size,
                stopId: 'gallery.iconButton.${style.name}.${size.name}',
                onPressed: _noop,
              ),
          const NfIconButton(
            icon: NfIcons.bookmark,
            selectedIcon: NfIcons.bookmarked,
            selected: true,
            tooltip: 'Saved',
            style: NfIconButtonStyle.tonal,
            stopId: 'gallery.iconButton.toggle',
            onPressed: _noop,
          ),
          const NfIconButton(
            icon: NfIcons.download,
            tooltip: 'Download, with an update',
            style: NfIconButtonStyle.floating,
            dot: true,
            stopId: 'gallery.iconButton.dot',
            onPressed: _noop,
          ),
          const NfIconButton(
            icon: NfIcons.filter,
            tooltip: 'Filters',
            name: 'Filters, 3 set',
            style: NfIconButtonStyle.floating,
            count: 3,
            stopId: 'gallery.iconButton.count',
            onPressed: _noop,
          ),
          const NfIconButton(
            icon: NfIcons.trash,
            tooltip: 'Remove',
            danger: true,
            stopId: 'gallery.iconButton.danger',
            onPressed: _noop,
          ),
          const NfIconButton(
            icon: NfIcons.close,
            tooltip: 'Close, unavailable',
            onPressed: null,
          ),
        ]),
        const _Row([
          NfChip(
            label: 'All',
            selected: true,
            onSelected: _noChoice,
            stopId: 'gallery.chip.all',
          ),
          NfChip(
            label: 'Movies',
            onSelected: _noChoice,
            stopId: 'gallery.chip.movies',
          ),
          NfChip(
            label: 'Series',
            icon: NfIcons.film,
            onSelected: _noChoice,
            stopId: 'gallery.chip.series',
          ),
          NfChip(label: 'Unavailable', enabled: false),
        ]),
        // The picker pill, a phone's title that opens a picker, Search's
        // chips and a count: an input chip that
        // removes and one that is text, the status chip in its four kinds,
        // the failed one with Retry, which is a stop.
        const _Row([
          NfPickerPill(
            label: 'Nimbus',
            stopId: 'gallery.pill',
            onPressed: _noop,
          ),
          NfPickerPill(
            label: 'Movies',
            icon: NfIcons.film,
            stopId: 'gallery.pill.glyph',
            onPressed: _noop,
          ),
          NfPickerTitle(
            title: 'Movies',
            eyebrow: 'Explore',
            icon: NfIcons.film,
            stopId: 'gallery.title',
            onPressed: _noop,
          ),
          NfInputChip(
            label: 'Action',
            onRemove: _noop,
            removeLabel: 'Remove',
            stopId: 'gallery.inputChip',
          ),
          NfInputChip(label: 'Title Lang: Romaji'),
          NfStatusChip(
            label: 'Lumen',
            kind: NfStatusChipKind.pending,
            value: '…',
          ),
          NfStatusChip(
            label: 'Nimbus',
            kind: NfStatusChipKind.answered,
            value: '8',
            onPressed: _noop,
            stopId: 'gallery.statusChip.jump',
          ),
          NfStatusChip(
            label: 'Orbit',
            kind: NfStatusChipKind.empty,
            value: '· none',
          ),
          NfStatusChip(
            label: 'Kestrel',
            kind: NfStatusChipKind.failed,
            value: 'failed · Retry',
            onPressed: _noop,
            stopId: 'gallery.statusChip.retry',
          ),
          NfCountBadge(count: 3),
          NfCountBadge.quiet(label: '128'),
          NfBadge(label: '1080p', tone: NfBadgeTone.outlined, caps: false),
          NfBadge(label: 'Cached'),
          NfBadge(label: 'Down', tone: NfBadgeTone.danger),
        ]),
        // Tabs with a count, and segments, each with one selected.
        const _Row([
          NfTabs(
            id: 'gallery.tabs',
            tabs: [
              NfTab(id: 'downloads', label: 'Downloads', count: 3),
              NfTab(id: 'bookmarks', label: 'Bookmarks'),
            ],
            selected: 'downloads',
            onSelected: _noSelect,
          ),
          NfTabs(
            id: 'gallery.segments',
            style: NfTabsStyle.segmented,
            tabs: [
              NfTab(id: 'tmdb', label: 'TMDB'),
              NfTab(id: 'anime', label: 'Anime'),
              NfTab(id: 'stremio', label: 'Stremio'),
            ],
            selected: 'tmdb',
            onSelected: _noSelect,
          ),
        ]),
        // Rows that don't fit their box: tabs, one with a dot, and segments.
        const _Row([
          SizedBox(
            width: 240,
            child: NfTabs(
              id: 'gallery.tabs.narrow',
              tabs: [
                NfTab(id: 'genre', label: 'Genre', dotLabel: 'filter set'),
                NfTab(id: 'year', label: 'Year'),
                NfTab(id: 'rating', label: 'Rating'),
                NfTab(id: 'language', label: 'Title language'),
              ],
              selected: 'genre',
              onSelected: _noSelect,
            ),
          ),
          SizedBox(
            width: 240,
            child: NfTabs(
              id: 'gallery.segments.narrow',
              style: NfTabsStyle.segmented,
              tabs: [
                NfTab(id: 'tmdb', label: 'Movies & Shows'),
                NfTab(id: 'anime', label: 'Anime'),
              ],
              selected: 'tmdb',
              onSelected: _noSelect,
            ),
          ),
        ]),
        _Row([for (final value in NfCheckValue.values) NfCheck(value: value)]),
        for (final value in const [false, true])
          NfCheckRow(
            label: "I understand this can't be undone",
            value: value,
            onChanged: (_) {},
          ),
        const _Row([
          NfDownloadRing(icon: NfIcons.download),
          NfDownloadRing(
            icon: NfIcons.download,
            ring: NfRing(progress: 0.37, text: '37%'),
          ),
          NfDownloadRing(icon: NfIcons.pause, ring: NfRing(progress: 0.37)),
          NfDownloadRing(
            icon: NfIcons.check,
            ring: NfRing(tone: NfRingTone.success),
          ),
          NfDownloadRing(
            icon: NfIcons.alert,
            ring: NfRing(tone: NfRingTone.danger),
          ),
          NfIconButton(
            icon: NfIcons.download,
            ring: NfRing(progress: 0.37, text: '37%'),
            tooltip: 'Downloading',
            stopId: 'gallery.iconButton.ring',
            onPressed: _noop,
          ),
          NfButton(
            label: '37%',
            icon: NfIcons.download,
            ring: NfRing(progress: 0.37),
            stopId: 'gallery.button.ring',
            onPressed: _noop,
          ),
        ]),
        // The specimens that hold something that turns, muted: see kitGallery.
        TickerMode(
          enabled: false,
          child: _Row([
            for (final size in NfSpinnerSize.values) NfSpinner(size: size),
            const NfSpinner(
              size: NfSpinnerSize.s,
              onWhite: true,
              semanticLabel: 'Loading',
            ),
            const NfDownloadRing(
              icon: NfIcons.download,
              ring: NfRing(progress: null),
            ),
            const NfButton(
              label: 'Saving',
              busy: true,
              icon: NfIcons.download,
              stopId: 'gallery.button.busy',
              onPressed: _noop,
            ),
            const NfButton(
              label: 'Checking',
              busy: true,
              size: NfButtonSize.s,
              stopId: 'gallery.button.busyLabel',
              onPressed: _noop,
            ),
          ]),
        ),
        const NfProgressBar(value: 0.37),
      ],
    );
  }

  Widget _fields(BuildContext context) {
    return _Section(
      'Text fields',
      children: [
        _Column([
          NfTextField(
            controller: _empty,
            label: 'Search',
            hint: 'Titles and people',
            helper: 'Press Search to start',
            leading: NfIcons.search,
            search: true,
            clearLabel: 'Clear',
            stopId: 'gallery.field.search',
          ),
          NfTextField(
            controller: _typed,
            label: 'Title',
            clearLabel: 'Clear',
            stopId: 'gallery.field.typed',
          ),
          NfTextField(
            controller: _invalid,
            label: 'Address',
            error: 'That address is not valid',
            keyboardType: TextInputType.url,
            stopId: 'gallery.field.invalid',
          ),
          NfTextField(
            controller: _secret,
            label: 'Password',
            obscure: true,
            revealLabel: 'Show password',
            stopId: 'gallery.field.secret',
          ),
          NfTextField(
            controller: _locked,
            label: 'Version',
            enabled: false,
            stopId: 'gallery.field.locked',
          ),
          // Muted: it holds a spinner (kitGallery).
          TickerMode(
            enabled: false,
            child: NfTextField(
              controller: _checking,
              label: 'Code',
              validating: true,
              stopId: 'gallery.field.checking',
            ),
          ),
          const NfFieldButton(
            hint: 'Search titles',
            stopId: 'gallery.field.button',
            onPressed: _noop,
          ),
        ]),
      ],
    );
  }

  // ---- The letter grid -------------------------------------------------

  Widget _letterGrid() {
    return _Section(
      'The letter grid',
      children: [
        // At its own size, on the page's start.
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: NfLetterGrid(
            id: 'gallery.grid',
            controller: _gridText,
            // Made-up words: the kit takes no app string.
            labels: const NfLetterGridLabels(
              space: 'Gap',
              backspace: 'Rub out',
              clear: 'Wipe',
              keyboard: 'Keys',
              submit: 'Seek',
            ),
            onSubmit: _noSubmit,
            onKeyboard: _noop,
          ),
        ),
      ],
    );
  }

  // ---- Feedback ---------------------------------------------------------

  Widget _feedback(BuildContext context) {
    final colors = context.nf.colors;
    return _Section(
      'Skeletons, reveals and empty states',
      children: [
        _Row([
          const NfSkeleton.box(width: 112, height: 168),
          const NfSkeleton.text(width: 160),
          const NfSkeleton.text(width: 120, caption: true),
          const NfSkeleton.circle(size: 40),
          // Loading, so the skeleton shows, and loaded, so the content does.
          NfSectionReveal(
            loading: true,
            skeleton: const NfSkeleton.box(width: 96, height: 56),
            child: Text('Loaded', style: _label(context, colors.text1)),
          ),
          NfSectionReveal(
            loading: false,
            skeleton: const NfSkeleton.box(width: 96, height: 56),
            child: Text('Loaded', style: _label(context, colors.text1)),
          ),
        ]),
        SizedBox(
          height: 96,
          child: NfPullToRefresh(
            onRefresh: _noRefresh,
            child: ListView(
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Text('Pull to refresh', style: _label(context, colors.text1)),
              ],
            ),
          ),
        ),
        const Center(
          child: NfEmptyState(
            icon: NfIcons.film,
            title: 'Nothing here yet',
            body: 'Titles you save are kept here.',
            primary: NfAction(
              label: 'Browse',
              icon: NfIcons.explore,
              stopId: 'gallery.empty.primary',
              onPressed: _noop,
            ),
            secondary: NfAction(
              label: 'Import',
              stopId: 'gallery.empty.secondary',
              onPressed: _noop,
            ),
          ),
        ),
        const Center(
          child: NfEmptyState(
            icon: NfIcons.cloudOff,
            title: 'Cannot reach the service',
            error: true,
          ),
        ),
      ],
    );
  }

  // ---- Headers and cards ------------------------------------------------

  Widget _headersAndCards(BuildContext context) {
    return _Section(
      'Headers and cards',
      padded: false,
      children: [
        const NfSectionHeader(
          title: 'Continue watching',
          maxLines: 1,
          opens: NfAction(
            label: 'View all',
            stopId: 'gallery.header.viewAll',
            onPressed: _noop,
          ),
        ),
        const NfSectionHeader(
          title: 'History',
          action: NfAction(
            label: 'Clear all',
            stopId: 'gallery.header.clear',
            onPressed: _noop,
          ),
        ),
        const NfSectionHeader(title: 'Plain header'),
        Padding(
          padding: _gutter(context),
          child: _Row([
            NfPosterCard(
              artwork: _art(context),
              title: 'Poster card',
              subtitle: 'Movie · 2024',
              progress: 0.4,
              stopId: 'gallery.card.poster',
              onTap: _noop,
              onOptions: _noOptions,
            ),
            NfWideCard(
              artwork: _art(context),
              title: 'Wide card',
              subtitle: 'Series · S1E3',
              stopId: 'gallery.card.wide',
              onTap: _noop,
              onOptions: _noOptions,
            ),
            NfWideCard(
              artwork: _art(context),
              title: 'Continue watching',
              subtitle: 'Series · S2E5',
              size: NfWideCardSize.continueWatching,
              progress: 0.7,
              stopId: 'gallery.card.continue',
              onTap: _noop,
              onOptions: _noOptions,
            ),
            // Badges, the ⋯ of a pointer and a hover line, which a pointer
            // shows; at rest, the badges alone.
            NfPosterCard(
              artwork: _art(context),
              title: 'With badges',
              subtitle: 'Movie · 2025',
              hoverLine: 'Movie · 2025 · ★ 7.4',
              badges: const [
                NfCardBadge(label: 'New'),
                NfCardBadge(label: '4K'),
              ],
              moreLabel: 'More options',
              stopId: 'gallery.card.badges',
              onTap: _noop,
              onOptions: _noOptions,
            ),
            NfWideCard(
              artwork: _art(context),
              title: 'Live channel',
              subtitle: 'Lumen',
              badges: const [
                NfCardBadge(label: 'Live', tone: NfCardBadgeTone.live),
              ],
              moreLabel: 'More options',
              stopId: 'gallery.card.live',
              onTap: _noop,
              onOptions: _noOptions,
            ),
          ]),
        ),
      ],
    );
  }

  // ---- Media rows and their toolbar --------------------------------------

  Widget _mediaRows(BuildContext context) {
    final tokens = context.nf;
    const options = NfMediaRowAction.more(order: 2, label: 'More options');
    return _Section(
      'Media rows and their toolbar',
      padded: false,
      children: [
        Padding(
          // A row's own padding lies past the page's gutters.
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacing.gutter - tokens.sizes.mediaRowPadding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const NfToolbar(
                id: 'gallery.toolbar',
                icon: NfIcons.library,
                title: 'Download queue',
                actions: [
                  NfToolbarAction(
                    id: 'pause',
                    icon: NfIcons.pause,
                    label: 'Pause all',
                    glyphIsEnough: true,
                    onPressed: _noop,
                  ),
                  NfToolbarAction(
                    id: 'select',
                    icon: NfIcons.select,
                    label: 'Select',
                    onPressed: _noop,
                  ),
                ],
              ),
              NfMediaRow(
                art: _art(context),
                title: 'Tidewater',
                subtitle: 'S1 E5: Slack Water',
                status: const NfMediaRowStatus(
                  icon: NfIcons.download,
                  text: 'Downloading',
                ),
                progress: const NfMediaRowProgress(
                  value: 0.63,
                  caption: '1.1 of 1.8 GB',
                  percent: '63%',
                ),
                actions: const [
                  NfMediaRowAction(
                    id: 'pause',
                    order: 1,
                    icon: NfIcons.pause,
                    label: 'Pause',
                    onPressed: _noop,
                  ),
                  options,
                ],
                stopId: 'gallery.row.running',
                onTap: _noop,
                onOptions: _noOptions,
              ),
              NfMediaRow(
                art: _art(context),
                title: 'Lantern Hill',
                status: const NfMediaRowStatus(
                  icon: NfIcons.alert,
                  text: 'Failed',
                  tone: NfMediaRowTone.danger,
                  detail: 'Out of space',
                ),
                actions: const [
                  NfMediaRowAction(
                    id: 'retry',
                    order: 1,
                    icon: NfIcons.refresh,
                    label: 'Retry',
                    showLabel: true,
                    onPressed: _noop,
                  ),
                  options,
                ],
                stopId: 'gallery.row.failed',
                onTap: _noop,
                onOptions: _noOptions,
              ),
              NfMediaRow(
                art: _art(context),
                title: 'Night Tide',
                status: const NfMediaRowStatus(text: '1 of 3 done'),
                note: '4.1 GB',
                actions: const [options],
                expanded: true,
                onExpand: _noop,
                expandLabel: 'Hide the episodes',
                stopId: 'gallery.row.show',
                onTap: _noop,
                onOptions: _noOptions,
              ),
              const NfMediaRow.compact(
                title: 'S2 E4: The Ash Road',
                status: NfMediaRowStatus(
                  icon: NfIcons.check,
                  text: 'Completed',
                  tone: NfMediaRowTone.success,
                  detail: '1.9 GB',
                ),
                actions: [options],
                stopId: 'gallery.row.episode',
                onTap: _noop,
                onOptions: _noOptions,
              ),
              const NfDock(
                child: NfToolbar.selecting(
                  id: 'gallery.stacked',
                  count: '3 selected',
                  closeLabel: 'Stop selecting',
                  onClose: _noop,
                  stacked: true,
                  actions: [
                    NfToolbarAction(
                      id: 'all',
                      icon: NfIcons.select,
                      label: 'All 2,400',
                      keepsLabel: true,
                      onPressed: _noop,
                    ),
                    NfToolbarAction(
                      id: 'watched',
                      icon: NfIcons.eye,
                      label: 'Watched',
                      onPressed: _noop,
                    ),
                    NfToolbarAction(
                      id: 'unwatched',
                      icon: NfIcons.eyeOff,
                      label: 'Unwatched',
                      onPressed: null,
                    ),
                    NfToolbarAction(
                      id: 'download',
                      icon: NfIcons.download,
                      label: 'Download',
                      glyphIsEnough: true,
                      onPressed: _noop,
                    ),
                  ],
                ),
              ),
              const NfToolbar.selecting(
                id: 'gallery.selecting',
                count: '1 selected',
                closeLabel: 'Stop selecting',
                onClose: _noop,
                actions: [
                  NfToolbarAction(
                    id: 'delete',
                    icon: NfIcons.trash,
                    label: 'Delete',
                    danger: true,
                    glyphIsEnough: true,
                    onPressed: _noop,
                  ),
                ],
              ),
              NfMediaRow(
                art: _art(context),
                title: 'Glass Harbor',
                check: NfCheckValue.on,
                stopId: 'gallery.row.ticked',
                onTap: _noop,
                onOptions: _noOptions,
              ),
              NfMediaRow(
                art: _art(context),
                title: 'Night Tide',
                check: NfCheckValue.mixed,
                expanded: false,
                onExpand: _noop,
                expandLabel: 'Show the episodes',
                stopId: 'gallery.row.partly',
                onTap: _noop,
                onOptions: _noOptions,
              ),
              const NfMediaRow.compact(
                title: 'S2 E5: Slack Water',
                check: NfCheckValue.off,
                stopId: 'gallery.row.unticked',
                onTap: _noop,
                onOptions: _noOptions,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---- Rails --------------------------------------------------------------

  Widget _rails() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _rail(
          'posters',
          'Trending',
          NfRailArt.poster,
          end: const NfRailEnd(label: 'View all', onPressed: _noop),
        ),
        _rail('wide', 'New episodes', NfRailArt.wide),
        _rail('continue', 'Pick up where you left', NfRailArt.continueWatching),
        // One caption line: its posters' subtitles are not drawn.
        _rail('oneLine', 'Because you watched', NfRailArt.poster, lines: 1),
        // The end as the header's text button; the end tile on a TV.
        _rail(
          'history',
          'History',
          NfRailArt.continueWatching,
          end: const NfRailEnd(
            label: 'Clear all',
            onPressed: _noop,
            isPage: false,
          ),
        ),
        const _RailFrames(),
        // A rail's row by itself, of cells of a size of their own.
        const _Cells(),
        // No picture: the gate gives no NfArtworkScope.
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: NfSourceCard(
            title: 'Low Orbit: Extended',
            source: 'Nimbus',
            posterUrl: null,
            onTap: _noop,
            onOptions: _noOptions,
            moreLabel: 'More options',
            stopId: 'gallery.sourceCard',
          ),
        ),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            NfSeasonTile(
              name: 'Season 1',
              count: '12 Episodes',
              posterUrl: null,
              selected: true,
              onTap: _noop,
              stopId: 'gallery.seasonTile.0',
              order: 0,
            ),
            NfSeasonTile(
              name: 'Specials',
              posterUrl: null,
              selected: false,
              onTap: _noop,
              stopId: 'gallery.seasonTile.1',
              order: 1,
            ),
          ],
        ),
      ],
    );
  }

  Widget _rail(
    String id,
    String title,
    NfRailArt art, {
    NfRailEnd? end,
    int lines = 2,
  }) {
    return NfRail(
      id: 'gallery.rail.$id',
      title: title,
      itemCount: 8,
      art: art,
      end: end,
      captionLines: lines,
      itemBuilder: (context, i) {
        final stopId = 'gallery.rail.$id.$i';
        return switch (art) {
          NfRailArt.poster => NfPosterCard(
            artwork: _art(context),
            title: 'Title $i',
            subtitle: 'Movie',
            stopId: stopId,
            order: i,
            onTap: _noop,
          ),
          NfRailArt.wide => NfWideCard(
            artwork: _art(context),
            title: 'Title $i',
            stopId: stopId,
            order: i,
            onTap: _noop,
          ),
          NfRailArt.continueWatching => NfWideCard(
            artwork: _art(context),
            title: 'Title $i',
            size: NfWideCardSize.continueWatching,
            progress: (i + 1) / 10,
            stopId: stopId,
            order: i,
            onTap: _noop,
          ),
        };
      },
    );
  }

  // ---- A title's facts, its tags and what is still to come --------------

  Widget _titleParts() {
    return const _Section(
      "A title's parts",
      children: [
        NfFactsRow(
          children: [
            NfFact('2026'),
            NfFact('Ongoing'),
            NfFact('48 min', semanticLabel: '48 minutes'),
            NfFact('7.8', icon: NfIcons.starFilled, strong: true),
            NfFact('Nimbus', aside: true),
          ],
        ),
        NfTags(['Mystery', 'Slow burn', 'Based on a book']),
        SizedBox(
          width: 100,
          child: NfFitLine(least: .5, child: Text('Available sources')),
        ),
        _Column([
          NfUpcoming(label: 'Coming soon'),
          NfUpcoming(
            label: 'Episode 9 in',
            time: '2 days 14:06:31',
            date: 'Fri · 21:00',
            icon: NfIcons.timer,
          ),
          NfUpcoming(
            label: 'Episode 9 in',
            time: '05:12:44',
            date: 'Fri · 21:00',
            icon: NfIcons.timer,
            oneLine: true,
          ),
        ]),
      ],
    );
  }

  // ---- A pushed page's header and the poster grid -----------------------

  Widget _pageHeaderAndGrid() {
    return _Section(
      'Page header and poster grid',
      padded: false,
      children: [
        // A TV draws no Back: the remote has one.
        const NfPageHeader(
          title: 'Trending on Nimbus',
          subtitle: 'Cinemeta',
          onBack: _noop,
          backLabel: 'Back',
          backStopId: 'gallery.pageHeader.back',
        ),
        // The header of an add-on's catalog: its icon before its name.
        NfPageHeader(
          title: 'Popular · Series',
          subtitle: 'Cinemeta',
          subtitleIcon: Builder(builder: _art),
          onBack: _noop,
          backLabel: 'Back',
          backStopId: 'gallery.catalogHeader.back',
        ),
        const NfPageHeader(
          title: 'Nimbus',
          onBack: _noop,
          backLabel: 'Back',
          backStopId: 'gallery.pageHeaderEnd.back',
          end: [
            NfPageHeaderPart(
              NfButton(
                label: 'Update',
                size: NfButtonSize.m,
                style: NfButtonStyle.tonal,
                stopId: 'gallery.pageHeaderEnd.update',
                onPressed: _noop,
              ),
            ),
            NfPageHeaderPart.iconButton(
              NfIconButton(
                icon: NfIcons.more,
                tooltip: 'More',
                stopId: 'gallery.pageHeaderEnd.more',
                onPressed: _noop,
              ),
            ),
          ],
        ),
        for (final hasPoster in [true, false])
          NfTitleHero(
            art: const ColoredBox(color: Color(0xFF6B2D3E)),
            artHeight: 330,
            poster: hasPoster
                ? const NfSkeleton.box(width: 100, height: 150)
                : null,
            name: const Text('Hollow Peak'),
            facts: const NfFactsRow(
              children: [NfFact('2026'), NfFact('Nimbus', aside: true)],
            ),
            story: const Text('A rescue pilot and a mountain guide.'),
            gutter: const EdgeInsetsDirectional.symmetric(horizontal: 20),
          ),
        SizedBox(height: 200, child: _Backdrop()),
        // The grid is a sliver, so it has a scroll view of its own, as high as
        // its rows and never scrolled: the page is what scrolls.
        CustomScrollView(
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          slivers: [
            NfPosterGrid(
              id: 'gallery.grid',
              itemCount: 6,
              itemBuilder: (context, i, width) => NfPosterCard(
                width: width,
                artwork: _art(context),
                title: 'Title $i',
                subtitle: 'Movie',
                stopId: 'gallery.grid.$i',
                order: i,
                onTap: _noop,
              ),
            ),
          ],
        ),
        // The same grid of landscape cards.
        CustomScrollView(
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          slivers: [
            NfPosterGrid(
              id: 'gallery.wideGrid',
              itemCount: 6,
              landscape: true,
              itemBuilder: (context, i, width) => NfWideCard(
                width: width,
                artwork: _art(context),
                title: 'Title $i',
                subtitle: '2021–2024',
                stopId: 'gallery.wideGrid.$i',
                order: i,
                onTap: _noop,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---- The hero -----------------------------------------------------------

  Widget _hero() {
    return const _Section(
      'The hero',
      // The hero's frame is the window's off a TV, and on a TV the width the
      // page gives it, so it carries its own gutters (Ruling 3C-37).
      padded: false,
      children: [
        // No backdrop and no logo: the gate provides no NfArtworkScope. With
        // three slides, a large window shows the queue, and previous, next and
        // the pause toggle over it.
        NfHero(
          id: 'gallery.hero',
          slides: [
            NfHeroSlide(
              key: 'glass-harbor',
              title: 'Glass Harbor',
              provider: 'Nimbus',
              type: 'Movie',
              genres: 'Sci-Fi · Drama',
              year: '2024',
              rating: '7.9',
            ),
            NfHeroSlide(key: 'lumen', title: 'Lumen'),
            NfHeroSlide(key: 'night-tide', title: 'Night Tide'),
          ],
          positionLabel: _heroPosition,
          actionsFor: _heroActions,
          onOpen: _noOpen,
          queueLabel: 'Up next',
          pauseLabel: 'Pause slideshow',
          playLabel: 'Play slideshow',
          previousLabel: 'Previous slide',
          nextLabel: 'Next slide',
        ),
      ],
    );
  }

  // ---- The hero's queue ---------------------------------------------------

  Widget _heroQueue() {
    return const _Section(
      "The hero's queue",
      children: [
        // Three slides with no backdrop: the gate provides no NfArtworkScope.
        // The queue shows the two after the first, and where the hero is.
        NfHeroQueue(
          id: 'gallery.queue',
          slides: [
            NfHeroSlide(key: 'glass-harbor', title: 'Glass Harbor'),
            NfHeroSlide(key: 'lumen', title: 'Lumen'),
            NfHeroSlide(key: 'night-tide', title: 'Night Tide'),
          ],
          current: 0,
          label: 'Up next',
          positionLabel: _heroPosition,
          onSelect: _noOpen,
        ),
      ],
    );
  }

  // ---- Settings rows ------------------------------------------------------

  Widget _settingsRows() {
    return const _Section(
      'Settings rows',
      children: [
        _Column([
          // One group, laid as a page lays it: a caption, and a row for each
          // place of the group's card.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NfRowCaption('Appearance'),
              NfRow(
                title: 'Language',
                line: 'English',
                icon: NfIcons.globe,
                end: NfRowEnd.chevron,
                place: NfRowPlace.first,
                stopId: 'gallery.row.page',
                onTap: _noop,
              ),
              NfRow.toggle(
                title: 'Full screen',
                line: 'Enabled',
                lineIsState: true,
                icon: NfIcons.monitor,
                value: true,
                place: NfRowPlace.middle,
                stopId: 'gallery.row.toggle',
                onChanged: _noChoice,
              ),
              NfRow.toggle(
                title: 'Titles over posters',
                icon: NfIcons.poster,
                value: false,
                enabled: false,
                place: NfRowPlace.middle,
                onChanged: _noChoice,
              ),
              NfRow.fact(
                title: 'Version',
                value: '3.0.0',
                icon: NfIcons.info,
                place: NfRowPlace.last,
              ),
            ],
          ),
          NfRow(
            title: 'Community',
            icon: NfIcons.chat,
            end: NfRowEnd.external,
            stopId: 'gallery.row.external',
            onTap: _noop,
          ),
          NfRow(
            title: 'Reset the app',
            line: 'Everything you set goes back',
            icon: NfIcons.trash,
            danger: true,
            stopId: 'gallery.row.danger',
            onTap: _noop,
          ),
          // Busy, with a spinner that the row itself holds still.
          NfRow(
            title: 'Clear the cache',
            line: 'Clearing',
            end: NfRowEnd.busy,
            stillSpinner: true,
            stopId: 'gallery.row.busy',
            onTap: _noop,
          ),
          // An extension at work, and a repository, in one card.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NfExtensionRow(
                name: 'Nimbus',
                version: 'v3.2.0',
                badges: [NfExtensionBadge('Beta'), NfExtensionBadge('New')],
                monogram: 'N',
                line: NfExtensionLine('Nimbus Official · Films · EN'),
                note: NfExtensionLine('Installing', tone: NfExtensionTone.work),
                control: NfExtensionControl.busy(
                  name: 'Installing Nimbus',
                  spins: false,
                ),
                place: NfRowPlace.first,
                stopId: 'gallery.extension',
                onTap: _noop,
              ),
              NfExtensionRow(
                name: 'Orbit Anime',
                line: NfExtensionLine('3 providers · 1 installed'),
                count: '2 new',
                chevron: true,
                control: NfExtensionControl(
                  label: 'Retry',
                  name: 'Retry Orbit Anime',
                  icon: NfIcons.refresh,
                  onPressed: _noop,
                ),
                place: NfRowPlace.last,
                stopId: 'gallery.repository',
                onTap: _noop,
              ),
            ],
          ),
          // One that is there from the start: on or off is all there is to it.
          NfExtensionRow(
            name: 'Orbit Films',
            version: 'v1.4',
            badges: [NfExtensionBadge('Limited')],
            monogram: 'O',
            line: NfExtensionLine('Orbit · Films · EN'),
            note: NfExtensionLine('8 sources · up to 1080p'),
            control: NfExtensionControl.toggle(
              name: 'Orbit Films',
              value: true,
              onChanged: _noChoice,
            ),
            stopId: 'gallery.scraper',
            onTap: _noop,
          ),
          NfFactList([
            (label: 'Version', value: '3.2.0'),
            (label: 'Languages', value: 'English, Hindi'),
          ]),
          NfInfoNote('Takes effect the next time the app starts.'),
          // A colour's row, and the two ways to set a number: a slider, and a
          // TV's stepper.
          NfRow(
            title: 'Text colour',
            line: 'Yellow',
            swatch: Color(0xFFFFEB3B),
            stopId: 'gallery.row.colour',
            onTap: _noop,
          ),
          NfSlider(
            value: 50,
            min: 10,
            max: 100,
            step: 10,
            onChanged: _noNumber,
            label: 'Background opacity',
            describe: _percent,
            stopId: 'gallery.slider',
          ),
          NfStepperRow(
            title: 'Text colour',
            value: 'Yellow',
            swatch: Color(0xFFFFEB3B),
            expected: ['White', 'Yellow', 'Cyan'],
            increased: 'Cyan',
            decreased: 'White',
            onStep: _noStep,
            onOpen: _noop,
            stopId: 'gallery.stepper',
          ),
          // What signs a TV in: a code for a phone's camera, and one to type.
          _Row([
            NfQrCode(
              data: 'https://example.com/pin',
              size: 160,
              semanticLabel: 'QR code for this address',
            ),
            NfCodeBox(code: 'EXAMPLE'),
            // Muted: it holds a spinner (kitGallery).
            TickerMode(
              enabled: false,
              child: NfCodeBox.waiting(waitingLabel: 'Asking for a code…'),
            ),
            NfCodeBox(
              code: 'EXAMPLE',
              copyLabel: 'Copy code',
              onCopy: _noop,
              stopId: 'gallery.code',
            ),
          ]),
          // The pictures of the profiles.
          _Row([
            NfFace(NfFaceLook.smile, size: 64),
            NfFace(NfFaceLook.laugh, size: 64),
            NfFace(NfFaceLook.shades, size: 64),
            NfFace(NfFaceLook.surprise, size: 64),
            NfFace(NfFaceLook.squint, size: 64),
            NfFace(NfFaceLook.wink, size: 64),
            NfFace(NfFaceLook.sleep, size: 64),
            NfFace(NfFaceLook.tongue, size: 64),
          ]),
          // A log: a page fills its room, here a low one.
          SizedBox(
            height: 160,
            child: NfTextPage(
              label: 'Logs',
              mono: true,
              stopId: 'gallery.text',
              parts: [
                NfTextPart('22 December 2026', tone: NfTextTone.heading),
                NfTextPart('Warning: no answer', tone: NfTextTone.warning),
                NfTextPart('Error: no route', tone: NfTextTone.error),
                NfTextPart('Another text begins here', divided: true),
                NfTextPart('and goes on, set in by a step', indent: 1),
              ],
            ),
          ),
          _Row([
            NfSwitch(true),
            NfSwitch(false),
            NfSwitch(true, enabled: false),
            NfSwitch(false, enabled: false),
          ]),
        ]),
      ],
    );
  }

  // ---- The primitives ---------------------------------------------------

  Widget _primitives(BuildContext context) {
    final colors = context.nf.colors;
    final radius = context.nf.radii.card;
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(radius)),
    );
    Widget face(String label) => DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface3,
        borderRadius: BorderRadius.all(Radius.circular(radius)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(label, style: _label(context, colors.text1)),
      ),
    );
    return _Section(
      'Interaction and focus rings',
      children: [
        _Row([
          for (final kind in NfInteractionKind.values)
            NfInteractive(
              kind: kind,
              shape: rounded,
              stopId: 'gallery.interactive.${kind.name}',
              tooltip: kind.name,
              semanticLabel: kind.name,
              onTap: _noop,
              onOptions: _noOptions,
              builder: (context, state) =>
                  face('${kind.name}${state.selected ? ' · on' : ''}'),
            ),
          NfInteractive(
            kind: NfInteractionKind.control,
            danger: true,
            transport: true,
            hoverScale: 1.05,
            selected: false,
            shape: rounded,
            stopId: 'gallery.interactive.transport',
            semanticLabel: 'transport',
            onTap: _noop,
            builder: (context, state) => face('transport'),
          ),
          NfInteractive(
            kind: NfInteractionKind.row,
            enabled: false,
            shape: rounded,
            semanticLabel: 'disabled',
            onTap: _noop,
            builder: (context, state) => face('disabled'),
          ),
        ]),
        // Rings that are on: one for each placement, grown in by the first
        // frames and still after that.
        _Row([
          for (final placement in NfRingPlacement.values)
            Padding(
              padding: const EdgeInsets.all(8),
              child: NfFocusRing(
                visible: true,
                shape: rounded,
                placement: placement,
                child: SizedBox(
                  width: 96,
                  height: 48,
                  child: face(placement.name),
                ),
              ),
            ),
        ]),
      ],
    );
  }

  Widget _glyphs(BuildContext context) {
    final colors = context.nf.colors;
    return _Section(
      'Glyphs',
      children: [
        _Row([
          for (final glyph in NfIcons.all.values)
            Icon(glyph, size: 24, color: colors.text1),
        ]),
      ],
    );
  }

  // ---- Surfaces ---------------------------------------------------------

  Widget _surfaces(BuildContext context) {
    final tokens = context.nf;
    Widget buttons(String name) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.spacing.s8,
      children: [
        NfButton(label: 'One', stopId: 'gallery.$name.one', onPressed: _noop),
        NfButton(label: 'Two', stopId: 'gallery.$name.two', onPressed: _noop),
      ],
    );
    return _Section(
      'Overlay surfaces and a menu',
      children: [
        Wrap(
          spacing: tokens.spacing.s16,
          runSpacing: tokens.spacing.s16,
          children: [
            // The six surfaces as an open overlay holds them, without its
            // route, its scrim or its transition.
            _Cell(
              child: Align(
                alignment: AlignmentDirectional.bottomCenter,
                child: NfSheetSurface(
                  title: 'Select provider',
                  child: buttons('sheet'),
                ),
              ),
            ),
            _Cell(
              child: Center(
                child: NfDialogSurface(
                  title: 'Add repository',
                  child: buttons('dialog'),
                ),
              ),
            ),
            // An alert, as `confirmNf` sets one in the dialog.
            _Cell(
              child: Center(
                child: NfDialogSurface(
                  title: 'Delete download?',
                  width: tokens.sizes.alertWidth,
                  padding: tokens.sizes.alertPadding,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: tokens.spacing.s8,
                    children: const [
                      NfButton(
                        label: 'Cancel',
                        style: NfButtonStyle.text,
                        stopId: 'gallery.alert.cancel',
                        onPressed: _noop,
                      ),
                      NfButton(
                        label: 'Delete',
                        style: NfButtonStyle.text,
                        danger: true,
                        stopId: 'gallery.alert.ok',
                        onPressed: _noop,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // An alert with content of its own, as `showNfAlert` sets one.
            _Cell(
              child: Center(
                child: NfDialogSurface(
                  width: tokens.sizes.alertWidth,
                  padding: tokens.sizes.alertPadding,
                  scrollable: false,
                  // It would take the focus as it opens.
                  child: const ExcludeFocus(
                    child: NfAlert(
                      title: 'Already downloaded',
                      body: 'What would you like to do?',
                      actions: [
                        NfAlertAction(
                          id: 'no',
                          label: 'Cancel',
                          onPressed: _noop,
                        ),
                        NfAlertAction(
                          id: 'play',
                          label: 'Play now',
                          icon: NfIcons.play,
                          role: NfAlertRole.main,
                          onPressed: _noop,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // A form, as `showNfForm` sets one.
            _Cell(
              child: Center(
                child: NfDialogSurface(
                  title: 'Custom DoH URL',
                  child: NfForm(
                    help: 'The address of your own service.',
                    fields: [
                      NfTextField(
                        controller: _formText,
                        label: 'Address',
                        stopId: 'gallery.form.address',
                      ),
                    ],
                    actions: const [
                      NfAlertAction(
                        id: 'cancel',
                        label: 'Cancel',
                        onPressed: _noop,
                      ),
                      NfAlertAction(
                        id: 'save',
                        label: 'Save',
                        role: NfAlertRole.main,
                        onPressed: _noop,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _Cell(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: NfSideSheetSurface(
                  title: 'Add repository',
                  child: buttons('sideSheet'),
                ),
              ),
            ),
            _Cell(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: NfTvPanelSurface(
                  title: 'Search in',
                  subtitle: 'Pick a provider',
                  child: buttons('tvPanel'),
                ),
              ),
            ),
            // The popover holds a menu's rows, as `showNfMenu` sets them.
            _Cell(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: NfPopoverSurface(
                  title: 'Actions',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _menu.length; i++)
                        NfMenuRow(
                          label: _menu[i].label,
                          icon: _menu[i].icon,
                          danger: _menu[i].danger,
                          selected: _menu[i].current,
                          popover: true,
                          stopId: 'gallery.menu.$i',
                          onPressed: _menu[i].enabled ? _noop : null,
                        ),
                      const NfMenuRow(
                        label: 'Skip filler episodes',
                        caption: 'Filler and recaps',
                        icon: NfIcons.skipNext,
                        isOn: true,
                        popover: true,
                        stopId: 'gallery.menu.toggle',
                        onPressed: _noop,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _Cell(child: NfFullScreenSurface(child: buttons('fullScreen'))),
          ],
        ),
      ],
    );
  }

  // ---- The rail of a TV, off a TV ---------------------------------------

  Widget _tvRail(BuildContext context) {
    return const _Section(
      'The rail of a TV',
      children: [
        SizedBox(
          height: 320,
          child: NfTvRail(
            items: [_search, ..._destinations],
            currentId: 'explore',
            onSelect: _noSelect,
          ),
        ),
      ],
    );
  }

  // ---- Helpers ----------------------------------------------------------

  EdgeInsetsGeometry _gutter(BuildContext context) =>
      EdgeInsetsDirectional.symmetric(horizontal: context.nf.spacing.gutter);

  /// A stand-in for a poster: a flat surface.
  Widget _art(BuildContext context) =>
      ColoredBox(color: context.nf.colors.surface3);

  TextStyle _label(BuildContext context, Color color) =>
      context.nf.typography.label.copyWith(color: color);
}

/// A named group of specimens, on the page's gutters unless [padded] is false
/// (a header or a rail carries its own).
class _Section extends StatelessWidget {
  const _Section(this.title, {required this.children, this.padded = true});

  final String title;

  final List<Widget> children;

  final bool padded;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final gutter = EdgeInsetsDirectional.symmetric(
      horizontal: tokens.spacing.gutter,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.spacing.s16,
      children: [
        Padding(
          padding: gutter,
          child: Text(
            title,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.text3,
            ),
          ),
        ),
        for (final child in children)
          padded ? Padding(padding: gutter, child: child) : child,
      ],
    );
  }
}

/// Specimens side by side, wrapping onto lines of the width the page has.
class _Row extends StatelessWidget {
  const _Row(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final spacing = context.nf.spacing;
    return Wrap(
      spacing: spacing.s12,
      runSpacing: spacing.s12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}

/// Specimens one under another, each as wide as the page lets it be, to 480 dp.
class _Column extends StatelessWidget {
  const _Column(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: context.nf.spacing.s16,
          children: children,
        ),
      ),
    );
  }
}

/// A row of cells without a header over it: each a stop, of no kind the kit
/// has.
class _Cells extends StatelessWidget {
  const _Cells();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
    );
    return NfCellRow(
      id: 'gallery.cells',
      itemCount: 8,
      cellWidth: 96,
      height: 72,
      gap: 12,
      itemBuilder: (context, i) => NfInteractive(
        kind: NfInteractionKind.row,
        shape: shape,
        stopId: 'gallery.cells.$i',
        order: i,
        semanticLabel: 'Cell $i',
        onTap: _noop,
        builder: (context, state) => DecoratedBox(
          decoration: ShapeDecoration(
            color: state.tvFocus ? null : tokens.colors.surface2,
            shape: shape,
          ),
          child: Center(
            child: Icon(
              NfIcons.person,
              color: state.tvFocus ? tokens.colors.base : tokens.colors.text1,
            ),
          ),
        ),
      ),
    );
  }
}

/// Rows that have no rail, each as high as the rail it stands for: one that
/// failed, with two buttons, and one that loads.
class _RailFrames extends StatelessWidget {
  const _RailFrames();

  @override
  Widget build(BuildContext context) {
    final sizes = context.nf.sizes;
    final height = NfRail.heightOf(
      context,
      art: NfRailArt.poster,
      end: NfRailEndKind.page,
    );
    return Column(
      children: [
        SizedBox(
          height: height,
          child: const NfRailFrame.message(
            id: 'gallery.frame',
            title: 'Popular',
            end: NfRailEndKind.page,
            message: 'This row did not load.',
            action: NfAction(
              label: 'Verify',
              stopId: 'gallery.frame.verify',
              onPressed: _noop,
            ),
            secondAction: NfAction(
              label: 'Retry',
              stopId: 'gallery.frame.retry',
              onPressed: _noop,
            ),
          ),
        ),
        SizedBox(
          height: height,
          child: NfRailFrame(
            title: 'Top rated',
            end: NfRailEndKind.page,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: sizes.railGapPoster,
              children: [
                for (var i = 0; i < 12; i++)
                  NfSkeleton.box(
                    width: sizes.poster.width,
                    height: sizes.poster.height,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The box a surface is drawn in: 320 by 300 dp, outlined, so a surface that is
/// wider or taller than that is held to it.
class _Cell extends StatelessWidget {
  const _Cell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 320,
      height: 300,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: context.nf.colors.hairline),
        ),
        child: child,
      ),
    );
  }
}

/// The picture behind a page, and its colour in the page's black. Both move with a
/// page's own scroll, so they have one.
class _Backdrop extends StatefulWidget {
  @override
  State<_Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<_Backdrop> {
  final _scroll = ScrollController();
  final _color = ValueNotifier(const Color(0xFF240F16));

  @override
  void dispose() {
    _scroll.dispose();
    _color.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      NfTitleGround(color: _color, foot: 160, scroll: _scroll),
      NfTitleBackdrop.beside(
        art: const ColoredBox(color: Color(0xFF6B2D3E)),
        size: const Size(320, 200),
        scroll: _scroll,
        ground: _color,
        nameTop: 80,
        factsTop: 120,
        wordsEnd: 160,
        foot: 160,
      ),
    ],
  );
}
