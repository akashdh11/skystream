/// What a line of Library's Downloads looks like (plan 5A, task 5A-9): an entry
/// of the list as the kit's row, or as the head of a section.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FormFactor,
        InputModality,
        NfArtwork,
        NfCheckValue,
        NfContext,
        NfFitLine,
        NfIcons,
        NfLettersFeet,
        NfMediaRow,
        NfMediaRowAction,
        NfMediaRowProgress,
        WindowClass;
import 'package:riverpod_annotation/experimental/scope.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/downloads_live.dart';
import 'package:skystream/features/library/application/downloads_removal.dart';
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/saved_play.dart';
import 'package:skystream/features/library/presentation/download_lines.dart';
import 'package:skystream/features/library/presentation/download_words.dart';
import 'package:skystream/features/library/presentation/downloads_host.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The places of the actions after the first ([downloadGoOrder]), one number for
/// each in every row: from Delete Up and Down go to Delete. A TV has Delete, and
/// every other device the ⋯ with the menu.
const int _deleteOrder = 2;
const int _moreOrder = 3;

/// Which kind of line an entry is.
enum _Line { firstHead, head, show, row, episode, lastEpisode }

/// Everything that decides how high a line is. Lines of one shape are equally
/// high, so a list of hundreds works out a handful of heights.
@immutable
final class DownloadShape {
  const DownloadShape._(this._line, this.model, {this.subtitle = false});

  /// The shape of the line at [place] of [entries].
  factory DownloadShape.of(List<DownloadsEntry> entries, int place) {
    final entry = entries[place];
    final next = place + 1 < entries.length ? entries[place + 1] : null;
    return DownloadShape._(
      switch (entry) {
        DownloadsHead() => place == 0 ? _Line.firstHead : _Line.head,
        ShowEntry() => _Line.show,
        DownloadEntry(show: null) => _Line.row,
        DownloadEntry(:final show) =>
          next is DownloadEntry && next.show == show
              ? _Line.episode
              : _Line.lastEpisode,
      },
      downloadModelOf(entry),
      subtitle: switch (entry) {
        DownloadEntry(show: null, episode: _?) => true,
        _ => false,
      },
    );
  }

  final _Line _line;

  /// What stands for all lines that say as much ([downloadModelOf]).
  final DownloadsEntry model;
  final bool subtitle;

  bool get _isEpisode => _line == _Line.episode || _line == _Line.lastEpisode;

  /// How high the line is in [context], with the room to the next one. [lines]
  /// says how many its words take.
  double extentIn(BuildContext context, DownloadLines lines) {
    final tokens = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    final counted = lines.of(context, model);
    switch (_line) {
      case _Line.firstHead || _Line.head:
        final type = tokens.typography;
        return (_line == _Line.head ? tokens.spacing.s8 : 0) +
            scaledLineHeight(scaler, type.body) +
            counted * scaledLineHeight(scaler, type.caption) +
            tokens.spacing.s12;
      case _Line.show || _Line.row || _Line.episode || _Line.lastEpisode:
        return NfMediaRow.extentOf(
              tokens: tokens,
              scaler: scaler,
              window: FormFactor.of(context).window,
              compact: _isEpisode,
              subtitle: subtitle,
              statusLines: counted,
              // The size comes with the disk's answer. Its line is there before,
              // so that nothing moves then.
              note: _line == _Line.show,
              progress: switch (model) {
                DownloadEntry(:final stand) => stand.isOnItsWay,
                _ => false,
              },
              // Every row has at least the ⋯, or a TV's Delete.
              actions: true,
            ) +
            (_line == _Line.lastEpisode ? tokens.spacing.s8 : 0);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is DownloadShape &&
      other._line == _line &&
      other.model == model &&
      other.subtitle == subtitle;

  @override
  int get hashCode => Object.hash(_line, model, subtitle);
}

/// The line of the entry [entryKey] of the list. It watches that entry alone, so
/// a change of one download builds one row.
@Dependencies([DownloadsSelection])
class DownloadLine extends ConsumerWidget {
  /// The line of [entryKey].
  DownloadLine(this.entryKey) : super(key: ValueKey<String>(entryKey));

  /// `DownloadsEntry.key`.
  final String entryKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (entry, place) = ref.watch(
      downloadsListProvider.select((state) {
        final list = state.value;
        return (list?[entryKey], list?.placeOf(entryKey) ?? 0);
      }),
    );
    return switch (entry) {
      null => const SizedBox.shrink(),
      final DownloadsHead head => _Head(head, isFirst: place == 0),
      final ShowEntry show => _show(context, ref, show, place),
      DownloadEntry(show: null) && final film => _download(
        context,
        ref,
        film,
        place,
      ),
      // The last one of a card has more room after it than its row is high.
      final DownloadEntry episode => Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(
          width: double.infinity,
          child: _download(context, ref, episode, place),
        ),
      ),
    };
  }

  Widget _show(BuildContext context, WidgetRef ref, ShowEntry show, int place) {
    final l10n = AppLocalizations.of(context)!;
    final host = DownloadsHost.of(context);
    final bytes = show.bytes;
    // How many of its episodes are ticked, or null while nobody is picking.
    final ticked = ref.watch(
      downloadsSelectionProvider.select(
        (selection) => selection == null
            ? null
            : _episodes(ref, show).where(selection.ids.contains).length,
      ),
    );
    void toggle() => host.toggleShow(show.show);
    return NfMediaRow(
      stopId: downloadStopOf(show.key),
      order: place,
      art: _poster(context, show.posterUrl, show.title),
      title: show.title,
      status: downloadShowStatusOf(
        l10n,
        show,
        lines: _linesOf(context, ref, show),
      ),
      note: bytes == null ? '' : l10n.downloadSize(bytes),
      actions: [
        _lastAction(
          context,
          ref,
          () => _episodes(ref, show),
          deleteLabel: l10n.deleteAll,
        ),
      ],
      expanded: show.isOpen,
      onExpand: toggle,
      expandLabel: show.isOpen
          ? l10n.libraryHideEpisodes
          : l10n.libraryShowEpisodes,
      check: switch (ticked) {
        null => null,
        0 => NfCheckValue.off,
        _ when ticked >= show.episodes => NfCheckValue.on,
        _ => NfCheckValue.mixed,
      },
      checkLabel: ticked != null && ticked > 0 && ticked < show.episodes
          ? l10n.librarySelectedOf(ticked, show.episodes)
          : null,
      onTap: ticked == null
          ? toggle
          : () => ref
                .read(downloadsSelectionProvider.notifier)
                .toggle(_episodes(ref, show)),
      onOptions: _openMenu(host),
    );
  }

  /// As many as the list has counted into the row's height.
  static int _linesOf(
    BuildContext context,
    WidgetRef ref,
    DownloadsEntry entry,
  ) => ref.watch(downloadLinesProvider).of(context, downloadModelOf(entry));

  static List<String> _episodes(WidgetRef ref, ShowEntry show) =>
      ref.read(downloadsListProvider).value?.episodesOf(show.show) ?? const [];

  /// Opens the row's menu, which a press of its ⋯ asks for too.
  void Function(Offset? at) _openMenu(DownloadsHostState host) =>
      (at) => unawaited(host.openMenu(entryKey, at: at));

  /// What stands at the end of every row: the ⋯ with its menu, or on a TV,
  /// whose menu is behind a held OK, Delete, for what [tasks] says. It is busy
  /// while a question waits for the disk, and when [isBusy].
  NfMediaRowAction _lastAction(
    BuildContext context,
    WidgetRef ref,
    List<String> Function() tasks, {
    required String deleteLabel,
    bool isBusy = false,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final isLooking =
        ref.watch(removalLookProvider.select((button) => button == entryKey)) ||
        isBusy;
    if (!InputModality.televisionOf(context)) {
      return NfMediaRowAction.more(
        order: _moreOrder,
        label: l10n.moreOptions,
        busy: isLooking,
      );
    }
    final host = DownloadsHost.of(context);
    return NfMediaRowAction(
      id: 'delete',
      order: _deleteOrder,
      icon: NfIcons.trash,
      label: deleteLabel,
      danger: true,
      busy: isLooking,
      onPressed: () => unawaited(host.delete(tasks(), button: entryKey)),
    );
  }

  Widget _download(
    BuildContext context,
    WidgetRef ref,
    DownloadEntry download,
    int place,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final host = DownloadsHost.of(context);
    final taskId = download.taskId;
    final label = switch (download.episode) {
      final episode? => l10n.downloadEpisode(episode),
      null => null,
    };
    final isTicked = ref.watch(
      downloadsSelectionProvider.select(
        (selection) => selection?.ids.contains(taskId),
      ),
    );
    final status = downloadStatusOf(
      l10n,
      download,
      lines: _linesOf(context, ref, download),
    );
    final progress = download.stand.isOnItsWay ? _Bar(download) : null;
    final action = download.action(
      opens:
          (download.needsLink || download.stand == DownloadStand.gone) &&
          ref.watch(downloadOpensProvider(taskId)),
    );
    final isLooking = ref.watch(
      savedPlayProvider.select((looking) => looking == taskId),
    );
    final actions = [
      if (action != null)
        downloadGoAction(
          l10n,
          action,
          // While its file is looked for.
          busy: action == RowAction.play && isLooking,
          onPressed: () => host.go(taskId, action),
        ),
      _lastAction(
        context,
        ref,
        () => [taskId],
        deleteLabel: download.stand.isOnItsWay
            ? l10n.libraryCancelDownload
            : l10n.delete,
        // Out of reach it has no Play, and a press on the row looks again.
        isBusy: isLooking && action != RowAction.play,
      ),
    ];
    final onOptions = _openMenu(host);
    final onTap = isTicked != null
        ? () => ref.read(downloadsSelectionProvider.notifier).toggle([taskId])
        : download.stand.isFinished
        ? () => unawaited(host.play(taskId))
        : () => unawaited(host.showProgress(taskId));
    final check = switch (isTicked) {
      null => null,
      true => NfCheckValue.on,
      false => NfCheckValue.off,
    };
    final stopId = downloadStopOf(download.key);
    if (download.show != null) {
      return NfMediaRow.compact(
        stopId: stopId,
        order: place,
        title: label ?? download.title,
        status: status,
        progress: progress,
        actions: actions,
        check: check,
        onTap: onTap,
        onOptions: onOptions,
      );
    }
    return NfMediaRow(
      stopId: stopId,
      order: place,
      art: _poster(context, download.posterUrl, download.title),
      title: download.title,
      subtitle: label,
      status: status,
      progress: progress,
      actions: actions,
      check: check,
      onTap: onTap,
      onOptions: onOptions,
    );
  }

  static Widget _poster(BuildContext context, String url, String title) {
    final size = context.nf.sizes.mediaRowArt;
    return NfArtwork(
      url: url,
      kind: ArtworkKind.poster,
      width: size.width,
      height: size.height,
      fallbackTitle: title,
    );
  }
}

/// How much of a download has arrived and how fast it comes. It hears each tick
/// by itself, so nothing round it is built again.
class _Bar extends ConsumerWidget {
  const _Bar(this.download);

  final DownloadEntry download;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final now = ref.watch(downloadStandingProvider(download.taskId));
    final received = now?.receivedBytes, total = now?.totalBytes;
    final part = now?.progress;
    return NfMediaRowProgress(
      // Dashes only for one that runs. Any other stands still.
      value: part ?? (download.stand == DownloadStand.downloading ? null : 0),
      caption: [
        l10n.downloadArrived(
          received,
          total,
          isGuess: now?.isSizeGuess ?? false,
        ),
        if (now?.bytesPerSecond case final speed?) l10n.downloadSpeed(speed),
        // A phone's line has no room for it. The dialog says it there.
        if (now?.left case final left?
            when FormFactor.of(context).window != WindowClass.compact)
          inOwnDirection(
            context,
            l10n.libraryTimeLeft(l10n.downloadTimeLeft(left)),
          ),
      ].where((part) => part.isNotEmpty).join(downloadDot),
      percent: part == null
          ? null
          : l10n.downloadPercent(received ?? 0, total!),
    );
  }
}

/// The name of a section, and what there is to say of all of it.
@Dependencies([DownloadsSelection])
class _Head extends ConsumerWidget {
  const _Head(this.head, {required this.isFirst});

  final DownloadsHead head;
  final bool isFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final (name, more) = downloadsHeadWords(l10n, head);
    final nameStyle = downloadsHeadName(context);
    final moreStyle = downloadsHeadMore(context);
    // In large text it is drawn smaller before it is cut, as every section's name.
    final title = NfFitLine.label(
      context,
      nameStyle,
      Text(
        name,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: nameStyle,
        strutStyle: lineStrut(nameStyle),
      ),
    );
    final under = DownloadLine._linesOf(context, ref, head);
    final rest = NfLettersFeet(
      child: Text(
        more,
        maxLines: under > 1 ? under : 1,
        overflow: TextOverflow.ellipsis,
        style: moreStyle,
        strutStyle: lineStrut(moreStyle),
      ),
    );
    return Semantics(
      container: true,
      header: true,
      headingLevel: 2,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: tokens.sizes.mediaRowPadding,
          end: tokens.sizes.mediaRowPadding,
          top: isFirst ? 0 : spacing.s8,
          bottom: spacing.s12,
        ),
        child: under > 0
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  Expanded(child: rest),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: downloadsHeadGap(context),
                children: [
                  title,
                  Expanded(child: rest),
                ],
              ),
      ),
    );
  }
}
