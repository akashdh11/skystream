/// How many lines the words of Library's Downloads take. The list knows how high
/// every row is before it builds any, and the words of one language are twice as
/// long as another's: so each thing that the rows say is laid out once, for the
/// width, the text size and the language there are, and both the list and the row
/// go by it.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        InputModality,
        NfContext,
        NfIcons,
        NfMediaRow,
        NfMediaRowAction,
        NfMediaRowStatus,
        NfMediaRowTone;
import 'package:sky_core/sky_core.dart' show DownloadProblem;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/presentation/download_menu.dart'
    show downloadActionIcon;
import 'package:skystream/features/library/presentation/download_words.dart';
import 'package:skystream/features/library/presentation/downloads_host.dart';
import 'package:skystream/features/library/presentation/library_frame.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The place of a row's first button among its actions, one number for it in
/// every row, so that Up and Down go from Play to Pause.
const int downloadGoOrder = 1;

/// The lines counted so far, which outlast the page: the next time nothing is
/// laid out for them.
final Provider<DownloadLines> downloadLinesProvider = Provider(
  (_) => DownloadLines(),
);

/// How many columns the rows lie in: on a computer two from 1,500 dp between the
/// page's gutters, and one more for each 700, fewer with larger text; one
/// everywhere else. A row in one column reads well up to the 1,500.
int downloadColumnsIn(BuildContext context) {
  if (context.nf.device != DeviceClass.desktop) return 1;
  final room = MediaQuery.widthOf(context) - librarySidesOf(context).horizontal;
  final inText = room / math.max(MediaQuery.textScalerOf(context).scale(1), 1);
  return inText < 1500 ? 1 : inText ~/ 700;
}

/// The room between two columns, beside what the rows draw in themselves.
double downloadGapIn(BuildContext context) => context.nf.spacing.s16;

/// How wide the list is: its rows draw in by themselves.
double downloadsWidthIn(BuildContext context) =>
    MediaQuery.widthOf(context) -
    librarySidesOf(context, less: context.nf.sizes.mediaRowPadding).horizontal;

/// How wide one row is.
double downloadRowWidthIn(BuildContext context) {
  final columns = downloadColumnsIn(context);
  final gaps = (columns - 1) * downloadGapIn(context);
  return (downloadsWidthIn(context) - gaps) / columns;
}

/// How [download] stands, as its row says it on [lines] lines.
NfMediaRowStatus downloadStatusOf(
  AppLocalizations l10n,
  DownloadEntry download, {
  int lines = 1,
}) {
  final bytes = download.bytes;
  return NfMediaRowStatus(
    icon: switch (download.stand) {
      DownloadStand.queued ||
      DownloadStand.starting ||
      DownloadStand.downloading => NfIcons.download,
      DownloadStand.waiting => NfIcons.history,
      DownloadStand.paused => NfIcons.pause,
      DownloadStand.completed => NfIcons.check,
      DownloadStand.failed ||
      DownloadStand.gone ||
      DownloadStand.outOfReach => NfIcons.alert,
    },
    text: l10n.downloadStand(download.stand, download.problem),
    tone: switch (download.stand) {
      DownloadStand.completed => NfMediaRowTone.success,
      DownloadStand.failed || DownloadStand.gone => NfMediaRowTone.danger,
      // The file may well be there: nothing is wrong with the download.
      _ => NfMediaRowTone.neutral,
    },
    detail: bytes == null
        ? download.stand == DownloadStand.failed
              ? l10n.downloadReason(download.problem)
              : null
        : l10n.downloadSize(bytes),
    lines: lines,
  );
}

/// A row's first button, which does [action].
NfMediaRowAction downloadGoAction(
  AppLocalizations l10n,
  RowAction action, {
  bool busy = false,
  required VoidCallback onPressed,
}) => NfMediaRowAction(
  id: DownloadsHost.goAction,
  order: downloadGoOrder,
  icon: downloadActionIcon(action),
  label: l10n.downloadAction(action),
  // The one press that a failed row asks for.
  showLabel: action == RowAction.retry,
  busy: busy,
  onPressed: onPressed,
);

/// What the row of [show] says of its episodes, on [lines] lines.
NfMediaRowStatus downloadShowStatusOf(
  AppLocalizations l10n,
  ShowEntry show, {
  int lines = 1,
}) => NfMediaRowStatus(
  icon: NfIcons.library,
  text: l10n.downloadedEpisodes(show),
  lines: lines,
);

/// The name of the section [head] opens, and what there is to say of all of it.
(String, String) downloadsHeadWords(
  AppLocalizations l10n,
  DownloadsHead head,
) => switch (head) {
  InProgressHead(:final tally) => (
    l10n.libraryInProgress,
    l10n.downloadTally(tally),
  ),
  DownloadedHead(:final bytes) => (
    l10n.downloaded,
    bytes == null ? '' : l10n.downloadSize(bytes),
  ),
};

/// The entry that stands for every one whose words get the same lines as those of
/// [entry]: it says as much, with numbers as long as its own, and nothing of
/// which download it is.
///
/// - The head over what isn't finished stands for all that say as many counts,
///   whichever they are: it keeps its height while one word takes another's place.
/// - One that is on its way stands for all of those, whatever it waits for, or its
///   row would grow and shrink with a bad line. One that a debrid service fetches
///   says a whole sentence for as long as that takes, and stands for itself.
/// - A finished one has its size, which the disk says later: nothing moves then.
DownloadsEntry downloadModelOf(DownloadsEntry entry) => switch (entry) {
  InProgressHead(:final tally) => _headModelOf(tally),
  DownloadedHead() => const DownloadedHead(bytes: 888800000000),
  ShowEntry(:final episodes, :final done, :final failed) => ShowEntry(
    show: '',
    title: '',
    posterUrl: '',
    episodes: _like(episodes),
    // Fewer than there are, or the row wouldn't say them.
    done: done < episodes ? _like(done, figure: 7) : 0,
    failed: _like(failed),
    isOpen: false,
  ),
  DownloadEntry(:final stand, :final problem, :final show) => DownloadEntry(
    taskId: '',
    title: '',
    posterUrl: '',
    show: show == null ? null : '',
    stand: !stand.isOnItsWay
        ? stand
        : _debridFetches(entry)
        ? DownloadStand.waiting
        : DownloadStand.downloading,
    problem: stand == DownloadStand.failed || _debridFetches(entry)
        ? problem
        : null,
    bytes: stand == DownloadStand.completed ? 88800000000 : null,
  ),
};

bool _debridFetches(DownloadEntry entry) =>
    entry.stand == DownloadStand.waiting &&
    entry.problem == DownloadProblem.debridFetches;

/// A number that takes as much room as [count] with the word beside it: it has as
/// many figures, which all are as wide, and the last two ask for the same form of
/// the word in every language, as one, two, a few or many. The others are
/// [figure], so that a part (7) stays under its whole (8).
int _like(int count, {int figure = 8}) {
  final before = count ~/ 100, last = count % 100;
  final hundreds = before == 0
      ? 0
      : 100 * int.parse('$figure' * '$before'.length);
  return hundreds +
      switch (last) {
        < 3 || 10 => last,
        < 5 => figure ~/ 2,
        < 10 => figure,
        < 20 => 10 + figure,
        _ =>
          10 * figure +
              switch (last % 10) {
                0 => 0,
                1 => 1,
                < 5 => 4,
                _ => figure,
              },
      };
}

/// Numbers with as many figures as [count] or fewer, one for each form of a word
/// there is: the word beside a 1 can be longer than the one beside an 88.
Iterable<int> _formsLike(int count) => {
  for (final last in const [0, 1, 2, 4, 8, 10, 18, 80, 81, 84, 88]) ...[
    last,
    _like(count ~/ 100 * 100 + last),
  ],
}.where((form) => form > 0 && '$form'.length <= '$count'.length);

/// The counts of [tally] in the order they are said in.
List<int> _countsOf(DownloadsTally tally) => [
  tally.downloading,
  tally.queued,
  tally.waiting,
  tally.paused,
  tally.failed,
];

DownloadsTally _tallyOf(int Function(int place) count) => (
  downloading: count(0),
  queued: count(1),
  waiting: count(2),
  paused: count(3),
  failed: count(4),
);

/// As many counts as [tally] has, each with as many figures as its longest.
InProgressHead _headModelOf(DownloadsTally tally) {
  final counts = _countsOf(tally).where((count) => count > 0);
  final longest = int.parse('8' * '${counts.fold(0, math.max)}'.length);
  return InProgressHead(
    _tallyOf((place) => place < counts.length ? longest : 0),
  );
}

/// Words, and how wide they are on one line.
typedef _Laid = ({String words, double width});

/// Counts the lines of what the rows say, each once for a screen.
final class DownloadLines {
  Object? _screen;
  final Map<DownloadsEntry, int> _counted = {};

  /// How many models have been counted since the app began.
  @visibleForTesting
  int asked = 0;

  /// How many lines [model] ([downloadModelOf]) takes in [context]: a row's status
  /// or a show's, and of a head what stands under its name, none where it has room
  /// beside it.
  int of(BuildContext context, DownloadsEntry model) {
    final l10n = AppLocalizations.of(context)!;
    final screen = (
      l10n.localeName,
      downloadsWidthIn(context),
      downloadRowWidthIn(context),
      FormFactor.of(context).window,
      InputModality.televisionOf(context),
      MediaQuery.textScalerOf(context),
      MediaQuery.boldTextOf(context),
    );
    if (screen != _screen) {
      _screen = screen;
      _counted.clear();
    }
    return _counted[model] ??= _count(context, l10n, model);
  }

  int _count(
    BuildContext context,
    AppLocalizations l10n,
    DownloadsEntry model,
  ) {
    asked++;
    return switch (model) {
      DownloadsHead() => _underHead(context, l10n, model),
      ShowEntry() => _ofStatus(
        context,
        downloadShowStatusOf(l10n, model),
        actions: [_last(l10n)],
        expands: true,
      ),
      DownloadEntry() => _ofDownload(context, l10n, model),
    };
  }

  /// What stands at the end of every row: the ⋯, or a TV's Delete, as wide.
  static NfMediaRowAction _last(AppLocalizations l10n) =>
      NfMediaRowAction.more(order: 2, label: l10n.moreOptions);

  static int _ofDownload(
    BuildContext context,
    AppLocalizations l10n,
    DownloadEntry model,
  ) {
    // Without the title's page there may be one action less.
    final actions = {
      for (final opens in const [true, false]) model.action(opens: opens),
    };
    int linesOf(NfMediaRowStatus status) => [
      for (final action in actions)
        _ofStatus(
          context,
          status,
          compact: model.show != null,
          actions: [
            if (action != null)
              downloadGoAction(l10n, action, onPressed: () {}),
            _last(l10n),
          ],
        ),
    ].reduce(math.max);
    if (!model.stand.isOnItsWay || _debridFetches(model)) {
      return linesOf(downloadStatusOf(l10n, model));
    }
    NfMediaRowStatus on(DownloadStand stand, [DownloadProblem? problem]) =>
        downloadStatusOf(
          l10n,
          DownloadEntry(
            taskId: '',
            title: '',
            posterUrl: '',
            stand: stand,
            problem: problem,
          ),
        );
    final all = [
      for (final stand in DownloadStand.values)
        if (stand.isOnItsWay) on(stand),
      for (final problem in DownloadProblem.values)
        if (problem != DownloadProblem.debridFetches)
          on(DownloadStand.waiting, problem),
    ];
    // Most reasons to wait say the same, and that is laid out once.
    return {
      for (final status in all)
        (status.icon == null, status.text, status.detail): status,
    }.values.map(linesOf).reduce(math.max);
  }

  static int _ofStatus(
    BuildContext context,
    NfMediaRowStatus status, {
    bool compact = false,
    bool expands = false,
    required List<NfMediaRowAction> actions,
  }) => NfMediaRow.statusLinesOf(
    context,
    status,
    width: downloadRowWidthIn(context),
    compact: compact,
    actions: actions,
    expands: expands,
  );

  static int _underHead(
    BuildContext context,
    AppLocalizations l10n,
    DownloadsHead head,
  ) {
    final tokens = context.nf;
    final (name, said) = downloadsHeadWords(l10n, head);
    if (said.isEmpty) return 0;
    final style = downloadsHeadMore(context);
    final all = switch (head) {
      DownloadedHead() => [said],
      InProgressHead(:final tally) => _allCounts(context, l10n, tally, style),
    };
    final room = downloadsWidthIn(context) - 2 * tokens.sizes.mediaRowPadding;
    final beside =
        room -
        _laidOut(context, name, downloadsHeadName(context), room).width -
        downloadsHeadGap(context);
    // The widest comes first. But how words break goes by their order too, so
    // under the name each of them has its say.
    return _laidOut(context, all.first, style, double.infinity).width <= beside
        ? 0
        : [for (final more in all) _laidOut(context, more, style, room).lines]
              .reduce(math.max);
  }

  /// All that as many counts as [tally] has can say, whichever they are, each in
  /// the order in which it is said: ten at most, and the widest first.
  static List<String> _allCounts(
    BuildContext context,
    AppLocalizations l10n,
    DownloadsTally tally,
    TextStyle style,
  ) {
    final counts = _countsOf(tally);
    final widest = [
      for (var i = 0; i < counts.length; i++)
        _widest(context, style, {
          // Most languages say the same with every number: one figure for all,
          // and it is laid out once.
          for (final form in _formsLike(counts.first))
            l10n
                .downloadTally(_tallyOf((place) => place == i ? form : 0))
                .replaceAll('$form', '${counts.first}'),
        }),
    ];
    final many = counts.where((count) => count > 0).length;
    final all = [
      for (var choice = 1; choice < 1 << widest.length; choice++)
        [
          for (final (i, one) in widest.indexed)
            if (choice & 1 << i != 0) one,
        ],
    ].where((some) => some.length == many).toList();
    double widthOf(List<_Laid> some) =>
        some.fold(0, (sum, one) => sum + one.width);
    all.sort((a, b) => widthOf(b).compareTo(widthOf(a)));
    return [
      for (final some in all)
        [for (final one in some) one.words].join(downloadDot),
    ];
  }

  static _Laid _widest(
    BuildContext context,
    TextStyle style,
    Set<String> texts,
  ) => [
    for (final words in texts)
      (
        words: words,
        width: _laidOut(context, words, style, double.infinity).width,
      ),
  ].reduce((a, b) => a.width >= b.width ? a : b);

  /// How wide [text] is and how many lines it takes in [style], as a [Text] over
  /// [context] draws it.
  static ({double width, int lines}) _laidOut(
    BuildContext context,
    String text,
    TextStyle style,
    double room,
  ) {
    final whole = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: MediaQuery.boldTextOf(context)
            ? whole.merge(const TextStyle(fontWeight: FontWeight.bold))
            : whole,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      strutStyle: lineStrut(style),
    );
    try {
      painter.layout(maxWidth: room);
      return (width: painter.width, lines: painter.computeLineMetrics().length);
    } finally {
      painter.dispose();
    }
  }
}

/// The style of a section's name.
TextStyle downloadsHeadName(BuildContext context) => context.nf.typography.body
    .copyWith(color: context.nf.colors.text1, fontWeight: FontWeight.w600);

/// The style of what is said beside or under it.
TextStyle downloadsHeadMore(BuildContext context) =>
    context.nf.typography.caption.copyWith(
      color: context.nf.colors.text3,
      // As the kit's status: every figure as wide as the next.
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// The room between the two where they share a line.
double downloadsHeadGap(BuildContext context) =>
    InputModality.televisionOf(context)
    ? context.nf.spacing.s12
    : context.nf.spacing.s8;
