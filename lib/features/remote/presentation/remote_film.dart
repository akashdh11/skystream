import 'dart:async' show Timer, unawaited;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfContext,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfOwnWay,
        NfSlider;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/remote/remote_icons.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';
import 'package:skystream/features/remote/presentation/remote_buttons.dart';
import 'package:skystream/features/remote/presentation/remote_sheets.dart';
import 'package:skystream/features/remote/presentation/remote_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How far the two buttons beside Play go.
const Duration _jump = Duration(seconds: 10);

/// The controls of what plays on the device: its picture and name, its time
/// bar, back and forward with play and pause between them, and the subtitles,
/// the volume, the next episode and the way to the arrows.
class RemoteFilmControls extends ConsumerWidget {
  const RemoteFilmControls({
    super.key,
    required this.deviceName,
    required this.onButtons,
  });

  final String deviceName;

  /// Goes to the arrows and OK.
  final VoidCallback onButtons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final session = ref.read(remoteSessionProvider.notifier);
    final (:film, :plays, :tracks, :hasVolume) = ref.watch(
      remoteSessionProvider.select(
        (now) => (
          film: now.film,
          plays: now.pace.plays,
          tracks: now.tracks,
          hasVolume: now.volume.level != null,
        ),
      ),
    );
    if (film == null) return const SizedBox.shrink();
    VoidCallback says(RemoteOrder order) => () {
      unawaited(HapticFeedback.selectionClick());
      session.send(order);
    };
    final seconds = _jump.inSeconds;
    final way = NfOwnWay.ofName(context, film.name);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: spacing.s4,
      children: [
        Text(
          film.name,
          textDirection: way.textDirection,
          textAlign: way.textAlign,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: tokens.typography.titleL,
        ),
        if (film.line case final line? when line.isNotEmpty)
          Text(
            line,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.typography.body.copyWith(color: tokens.colors.text2),
          ),
        Text(
          l10n.remotePlayingOn(inOwnDirection(context, deviceName)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokens.typography.label.copyWith(color: tokens.colors.text2),
        ),
      ],
    );
    final transport = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 26,
      children: [
        RemoteRound(
          icon: RemoteIcons.back10,
          name: l10n.playerRewindSeconds(seconds),
          size: 60,
          stopId: 'remote.rewind',
          onTap: film.isLive ? null : says(JumpByOrder(-_jump)),
        ),
        RemoteRound(
          icon: plays ? NfIcons.pause : NfIcons.play,
          name: plays ? l10n.pause : l10n.play,
          size: 80,
          isWhite: true,
          stopId: 'remote.play',
          onTap: says(FilmActOrder(plays ? FilmOrder.pause : FilmOrder.play)),
        ),
        RemoteRound(
          icon: RemoteIcons.forward10,
          name: l10n.playerForwardSeconds(seconds),
          size: 60,
          stopId: 'remote.forward',
          onTap: film.isLive ? null : says(const JumpByOrder(_jump)),
        ),
      ],
    );
    final more = _SmallButtons([
      (
        icon: NfIcons.captions,
        name: l10n.subtitles,
        stopId: 'remote.subtitles',
        onTap: tracks.subtitles.isEmpty
            ? null
            : () => unawaited(showRemoteSubtitles(context, ref)),
      ),
      if (tracks.audio.length > 1)
        (
          icon: NfIcons.music,
          name: l10n.audio,
          stopId: 'remote.audio',
          onTap: () => unawaited(showRemoteAudio(context, ref)),
        ),
      (
        icon: NfIcons.volume,
        name: l10n.volume,
        stopId: 'remote.volume',
        onTap: hasVolume ? () => unawaited(showRemoteVolume(context)) : null,
      ),
      (
        icon: NfIcons.skipNext,
        name: l10n.next,
        stopId: 'remote.next',
        onTap: film.hasNext ? says(const FilmActOrder(FilmOrder.next)) : null,
      ),
      (
        icon: NfIcons.grid,
        name: l10n.remoteButtons,
        stopId: 'remote.buttons',
        onTap: onButtons,
      ),
    ]);
    return LayoutBuilder(
      builder: (context, room) {
        final below = [
          if (!film.isLive) const RemotePlaceBar(),
          transport,
          more,
        ];
        if (room.maxWidth > room.maxHeight) {
          return Row(
            spacing: spacing.s32,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: spacing.s16,
                    children: [const _Picture(height: 158), words],
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(spacing: spacing.s24, children: below),
                  ),
                ),
              ),
            ],
          );
        }
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: spacing.s24,
            children: [const _Picture(height: 158), words, ...below],
          ),
        );
      },
    );
  }
}

typedef _SmallButton = ({
  IconData icon,
  String name,
  String stopId,
  VoidCallback? onTap,
});

/// The small buttons under the film's, each with its name: in one row where their
/// names have the room for it, else in as many as it takes.
class _SmallButtons extends StatelessWidget {
  const _SmallButtons(this.buttons);

  final List<_SmallButton> buttons;

  static const double _wide = 78;
  static const double _narrow = 58;

  @override
  Widget build(BuildContext context) {
    final spacing = context.nf.spacing;
    return LayoutBuilder(
      builder: (context, room) {
        final gaps = spacing.s4 * (buttons.length - 1);
        final each = (room.maxWidth - gaps) / buttons.length;
        final isOneRow =
            each >= MediaQuery.textScalerOf(context).scale(_narrow);
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: spacing.s4,
          runSpacing: spacing.s12,
          children: [
            for (final (:icon, :name, :stopId, :onTap) in buttons)
              RemoteRound(
                icon: icon,
                name: name,
                size: 54,
                labelWidth: isOneRow && each < _wide
                    ? each.floorToDouble()
                    : _wide,
                stopId: stopId,
                onTap: onTap,
              ),
          ],
        );
      },
    );
  }
}

/// The film's picture, sent by the device.
class _Picture extends ConsumerWidget {
  const _Picture({required this.height, this.width, this.radius = 22});

  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RemotePicture(
    file: ref.watch(remoteSessionProvider.select((now) => now.picture)),
    height: height,
    width: width,
    radius: radius,
  );
}

/// A film's picture from its [file], or a sign of a film until that has come.
class RemotePicture extends StatelessWidget {
  const RemotePicture({
    super.key,
    required this.file,
    required this.height,
    this.width,
    this.radius = 22,
  });

  final Uint8List? file;
  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final file = this.file;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: context.nf.colors.surface2,
        child: SizedBox(
          height: height,
          width: width,
          child: file == null
              ? Center(
                  child: Icon(
                    NfIcons.film,
                    size: height * 0.3,
                    color: context.nf.colors.text3,
                  ),
                )
              : Image.memory(
                  file,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  cacheHeight: (height * ratio * 1.5).round(),
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
        ),
      ),
    );
  }
}

/// Builds with the film's place, each second while it moves.
class _PlaceNow extends ConsumerWidget {
  const _PlaceNow({required this.builder});

  final Widget Function(BuildContext context, Duration place) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      builder(context, ref.watch(remotePlaceProvider));
}

/// The time bar, with the place and the length under it. A drag jumps where the
/// finger rests or goes up, and not at each second that it passes.
class RemotePlaceBar extends ConsumerStatefulWidget {
  const RemotePlaceBar({super.key});

  @override
  ConsumerState<RemotePlaceBar> createState() => _RemotePlaceBarState();
}

class _RemotePlaceBarState extends ConsumerState<RemotePlaceBar> {
  /// Where the finger has it, until the device has said that it is there.
  int? _wanted;
  Timer? _settles;
  Timer? _lets;

  static const _rest = Duration(milliseconds: 250);
  static const _answer = Duration(milliseconds: 1500);

  void _moved(int second) {
    setState(() => _wanted = second);
    _lets?.cancel();
    _settles?.cancel();
    _settles = Timer(_rest, () {
      ref
          .read(remoteSessionProvider.notifier)
          .send(JumpToOrder(Duration(seconds: second)));
      _lets = Timer(_answer, () => setState(() => _wanted = null));
    });
  }

  @override
  void dispose() {
    _settles?.cancel();
    _lets?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final length = ref.watch(
      remoteSessionProvider.select((now) => now.film?.length ?? Duration.zero),
    );
    final style = tokens.typography.caption.copyWith(
      color: tokens.colors.text2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final whole = length.inSeconds;
    if (whole < 1) return const SizedBox.shrink();
    final end = clockText(length);
    return _PlaceNow(
      builder: (context, place) {
        final second = (_wanted ?? place.inSeconds).clamp(0, whole);
        final at = clockText(Duration(seconds: second));
        return Column(
          children: [
            NfSlider(
              value: second,
              min: 0,
              max: whole,
              label: l10n.playerSeekBar,
              describe: (second) => l10n.playerSpokenPlace(
                clockText(Duration(seconds: second)),
                end,
              ),
              stopId: 'remote.place',
              onChanged: _moved,
            ),
            ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(at, style: style),
                  Text(end, style: style),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What plays, small, at the foot of the arrows: a press opens its controls.
class RemoteFilmCard extends ConsumerWidget {
  const RemoteFilmCard({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final (:film, :plays) = ref.watch(
      remoteSessionProvider.select(
        (now) => (film: now.film, plays: now.pace.plays),
      ),
    );
    if (film == null) return const SizedBox.shrink();
    return RemoteFilmRow(
      name: film.name,
      nameStyle: tokens.typography.titleM,
      line: film.isLive || film.length == Duration.zero
          ? null
          : _PlaceNow(
              builder: (context, place) => Text(
                l10n.playerSpokenPlace(
                  clockText(place),
                  clockText(film.length),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.text2,
                ),
              ),
            ),
      picture: const _Picture(height: 50, width: 88, radius: 12),
      plays: plays,
      stopId: 'remote.film',
      playStopId: 'remote.play',
      onOpen: onOpen,
    );
  }
}

/// What plays on the device, in one row: its picture, its name and a line under
/// that, which are one button, and beside them Play or Pause.
class RemoteFilmRow extends ConsumerWidget {
  const RemoteFilmRow({
    super.key,
    required this.name,
    required this.nameStyle,
    required this.line,
    required this.picture,
    required this.plays,
    required this.stopId,
    required this.playStopId,
    required this.onOpen,
    this.semanticLabel,
    this.radius = 24,
    this.padding = 12,
    this.playSize = 46,
  });

  final String name;
  final TextStyle nameStyle;
  final Widget? line;
  final Widget picture;

  /// Whether the button says Pause.
  final bool plays;
  final String stopId;
  final String playStopId;
  final VoidCallback onOpen;

  /// What a screen reader says of the first button, in place of its two lines.
  final String? semanticLabel;
  final double radius;

  /// The room round the picture and the lines.
  final double padding;
  final double playSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final shape = BorderRadius.circular(radius);
    final way = NfOwnWay.ofName(context, name);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.colors.surface2,
        borderRadius: shape,
        border: Border.all(color: tokens.colors.hairline),
      ),
      child: Row(
        children: [
          Expanded(
            child: NfInteractive(
              kind: NfInteractionKind.row,
              shape: RoundedRectangleBorder(borderRadius: shape),
              stopId: stopId,
              semanticLabel: semanticLabel,
              onTap: onOpen,
              builder: (context, _) => Padding(
                padding: EdgeInsets.all(padding),
                child: Row(
                  spacing: tokens.spacing.s12,
                  children: [
                    picture,
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            textDirection: way.textDirection,
                            textAlign: way.textAlign,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: nameStyle,
                          ),
                          ?line,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.only(end: padding),
            child: RemoteRound(
              icon: plays ? NfIcons.pause : NfIcons.play,
              name: plays ? l10n.pause : l10n.play,
              size: playSize,
              isWhite: true,
              stopId: playStopId,
              onTap: () {
                unawaited(HapticFeedback.selectionClick());
                ref
                    .read(remoteSessionProvider.notifier)
                    .send(
                      FilmActOrder(plays ? FilmOrder.pause : FilmOrder.play),
                    );
              },
            ),
          ),
        ],
      ),
    );
  }
}
