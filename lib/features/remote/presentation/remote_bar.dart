import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show FocusGroup, FocusGroupKind, NfContext, NfMotion;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/remote/application/film_there.dart';
import 'package:skystream/features/remote/application/remote_app.dart';
import 'package:skystream/features/remote/presentation/remote_film.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What plays on the TV or the computer that this phone steers, over the
/// navigation at the bottom of its tabs: a press opens the remote, and Pause
/// stands beside it. It has nothing to show while [filmThereProvider] is null.
class RemoteBar extends ConsumerStatefulWidget {
  const RemoteBar({super.key});

  /// How high it is: as high as the navigation under it, and higher where the
  /// text is larger than its room there.
  static double heightOf(BuildContext context) {
    final type = context.nf.typography;
    final scaler = MediaQuery.textScalerOf(context);
    return math.max(
      _least,
      scaledLineHeight(scaler, type.label) +
          scaledLineHeight(scaler, type.caption) +
          2 * _padding,
    );
  }

  static const double _least = 60;
  static const double _padding = 6;

  /// As wide as it gets: on a phone the page's own width.
  static const double _most = 440;

  @override
  ConsumerState<RemoteBar> createState() => _RemoteBarState();
}

class _RemoteBarState extends ConsumerState<RemoteBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _comes = AnimationController(vsync: this);
  late final Animation<double> _shown = _comes.drive(
    CurveTween(curve: const NfMotion().standardCurve),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_comes.isCompleted || _comes.isAnimating) return;
    _comes.duration = NfMotion.reduced(context)
        ? Duration.zero
        : context.nf.motion.standard;
    _comes.forward();
  }

  @override
  void dispose() {
    _comes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final film = ref.watch(filmThereProvider);
    if (film == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final deviceName = inOwnDirection(context, film.deviceName);
    final line = l10n.remotePlayingOn(deviceName);
    final gutter = tokens.spacing.gutter;
    const inner = RemoteBar._least - 2 * RemoteBar._padding;
    return FadeTransition(
      opacity: _shown,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: RemoteBar._most),
          child: SizedBox(
            height: RemoteBar.heightOf(context),
            child: FocusGroup(
              id: 'remote-bar',
              kind: FocusGroupKind.row,
              child: RemoteFilmRow(
                name: film.name,
                nameStyle: tokens.typography.label,
                line: _Line([line, deviceName]),
                semanticLabel:
                    '${inOwnDirection(context, film.name)}, $line, '
                    '${l10n.phoneRemote}',
                picture: RemotePicture(
                  file: film.picture,
                  height: inner,
                  width: inner * 3 / 2,
                  radius: 14,
                ),
                plays: film.plays,
                stopId: 'remote-bar.film',
                playStopId: 'remote-bar.play',
                radius: 20,
                padding: RemoteBar._padding,
                playSize: inner,
                onOpen: () => ref.read(remoteAppProvider).openRemote(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The first of [texts] that has its room on one line; the last one, cut, where
/// none has: large letters, or a language that takes more words.
class _Line extends StatelessWidget {
  const _Line(this.texts);

  final List<String> texts;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final style = tokens.typography.caption.copyWith(
      color: tokens.colors.text2,
    );
    return LayoutBuilder(
      builder: (context, room) => Text(
        texts.firstWhere(
          (text) => _widthOf(context, text, style) <= room.maxWidth,
          orElse: () => texts.last,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }

  /// How wide [text] is as a [Text] over [context] draws it.
  static double _widthOf(BuildContext context, String text, TextStyle style) {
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
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
