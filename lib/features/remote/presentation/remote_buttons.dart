import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        NfContext,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive;
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';
import 'package:skystream/features/remote/presentation/remote_film.dart';
import 'package:skystream/features/remote/presentation/remote_sheets.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The arrows with OK, and Back, Home, Search and the volume under them; at the
/// foot what plays, where something does ([onFilm]). In a low window they stand
/// beside each other.
class RemoteButtons extends ConsumerWidget {
  const RemoteButtons({super.key, required this.onFilm});

  /// Goes to the film's own controls; null while nothing plays.
  final VoidCallback? onFilm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final words = MaterialLocalizations.of(context);
    final spacing = context.nf.spacing;
    final session = ref.read(remoteSessionProvider.notifier);
    final hasVolume = ref.watch(
      remoteSessionProvider.select((now) => now.volume.level != null),
    );
    VoidCallback says(RemoteButton button) => () {
      unawaited(HapticFeedback.selectionClick());
      session.send(ButtonOrder(button));
    };
    final buttons = Wrap(
      alignment: WrapAlignment.center,
      spacing: 22,
      runSpacing: spacing.s16,
      children: [
        RemoteRound(
          icon: NfIcons.back,
          name: words.backButtonTooltip,
          stopId: 'remote.back',
          onTap: says(RemoteButton.back),
        ),
        RemoteRound(
          icon: NfIcons.home,
          name: l10n.home,
          stopId: 'remote.home',
          onTap: says(RemoteButton.home),
        ),
        RemoteRound(
          icon: NfIcons.search,
          name: l10n.search,
          stopId: 'remote.search',
          onTap: says(RemoteButton.search),
        ),
        RemoteRound(
          icon: NfIcons.volume,
          name: l10n.volume,
          stopId: 'remote.volume',
          onTap: hasVolume ? () => unawaited(showRemoteVolume(context)) : null,
        ),
      ],
    );
    final film = switch (onFilm) {
      null => null,
      final onFilm => RemoteFilmCard(onOpen: onFilm),
    };
    return LayoutBuilder(
      builder: (context, room) {
        if (room.maxWidth > room.maxHeight) {
          return Row(
            spacing: spacing.s32,
            children: [
              Expanded(
                child: Center(child: _Pad(onKey: session.send)),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: spacing.s24,
                  children: [buttons, ?film],
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    spacing: 34,
                    children: [
                      _Pad(onKey: session.send),
                      buttons,
                    ],
                  ),
                ),
              ),
            ),
            ?film,
          ],
        );
      },
    );
  }
}

/// The disc with the four arrows, and OK in its middle. A press goes out as the
/// finger comes down, and its end as it goes up, so a held arrow walks on there
/// as with the device's own remote.
///
/// It lies as the device's screen does, left on the left, in every language.
class _Pad extends StatelessWidget {
  const _Pad({required this.onKey});

  final void Function(KeyOrder order) onKey;

  static const double _size = 272;
  static const double _ok = 100;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final words = MaterialLocalizations.of(context);
    final colors = context.nf.colors;
    Widget arrow(RemoteKey key, IconData icon, String name, Alignment at) =>
        Align(
          alignment: at,
          child: _HeldKey(
            key: ValueKey(key),
            name: name,
            onKey: ({required isDown}) => onKey(KeyOrder(key, isDown: isDown)),
            builder: (context, {required isHeld}) => SizedBox.square(
              dimension: (_size - _ok) / 2,
              child: Icon(
                icon,
                size: 32,
                color: isHeld ? colors.text2 : colors.text1,
              ),
            ),
          ),
        );
    return LayoutBuilder(
      builder: (context, room) => Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox.square(
          dimension: math.min(_size, room.biggest.shortestSide),
          child: FittedBox(
            child: SizedBox.square(
              dimension: _size,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface2,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.hairline),
                ),
                child: Stack(
                  children: [
                    arrow(
                      RemoteKey.up,
                      NfIcons.chevronUp,
                      l10n.remoteUp,
                      Alignment.topCenter,
                    ),
                    arrow(
                      RemoteKey.down,
                      NfIcons.chevronDown,
                      l10n.remoteDown,
                      Alignment.bottomCenter,
                    ),
                    arrow(
                      RemoteKey.left,
                      NfIcons.chevronBack,
                      l10n.left,
                      Alignment.centerLeft,
                    ),
                    arrow(
                      RemoteKey.right,
                      NfIcons.chevronForward,
                      l10n.right,
                      Alignment.centerRight,
                    ),
                    Center(
                      child: _HeldKey(
                        key: const ValueKey(RemoteKey.ok),
                        name: words.okButtonLabel,
                        onKey: ({required isDown}) =>
                            onKey(KeyOrder(RemoteKey.ok, isDown: isDown)),
                        builder: (context, {required isHeld}) => DecoratedBox(
                          decoration: BoxDecoration(
                            color: isHeld ? colors.text2 : colors.text1,
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox.square(
                            dimension: _ok,
                            child: Center(
                              child: Text(
                                words.okButtonLabel,
                                textScaler: TextScaler.noScaling,
                                style: context.nf.typography.titleM.copyWith(
                                  color: colors.onWhite1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A key that is down for as long as a finger is on it. A screen reader and a
/// switch press it once.
class _HeldKey extends StatefulWidget {
  const _HeldKey({
    super.key,
    required this.name,
    required this.onKey,
    required this.builder,
  });

  final String name;
  final void Function({required bool isDown}) onKey;
  final Widget Function(BuildContext context, {required bool isHeld}) builder;

  @override
  State<_HeldKey> createState() => _HeldKeyState();
}

class _HeldKeyState extends State<_HeldKey> {
  /// The finger that holds it.
  int? _pointer;

  void _down(PointerDownEvent event) {
    if (_pointer != null) return;
    unawaited(HapticFeedback.selectionClick());
    widget.onKey(isDown: true);
    setState(() => _pointer = event.pointer);
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    widget.onKey(isDown: false);
    setState(() => _pointer = null);
  }

  @override
  void dispose() {
    if (_pointer != null) widget.onKey(isDown: false);
    super.dispose();
  }

  void _once() {
    widget.onKey(isDown: true);
    widget.onKey(isDown: false);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.name,
    onTap: _once,
    child: ExcludeSemantics(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: widget.builder(context, isHeld: _pointer != null),
      ),
    ),
  );
}

/// A round button of the remote, with its name under it, [labelWidth] wide, or none.
class RemoteRound extends StatelessWidget {
  const RemoteRound({
    super.key,
    required this.icon,
    required this.name,
    required this.stopId,
    required this.onTap,
    this.size = 64,
    this.isWhite = false,
    this.labelWidth,
  });

  final IconData icon;
  final String name;
  final String stopId;

  /// What a press does; null while there is nothing to do.
  final VoidCallback? onTap;
  final double size;

  /// The one that is pressed most: play and pause.
  final bool isWhite;
  final double? labelWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final glyph = isWhite ? colors.onWhite1 : colors.text1;
    final button = NfInteractive(
      kind: NfInteractionKind.control,
      shape: const CircleBorder(),
      semanticLabel: name,
      stopId: stopId,
      enabled: onTap != null,
      onTap: onTap,
      builder: (BuildContext context, NfInteractionState state) => DecoratedBox(
        decoration: BoxDecoration(
          color: isWhite ? colors.text1 : colors.surface2,
          shape: BoxShape.circle,
          border: isWhite ? null : Border.all(color: colors.hairline),
        ),
        child: SizedBox.square(
          dimension: size,
          child: Icon(
            icon,
            size: size * 0.38,
            color: state.disabled ? glyph.withValues(alpha: 0.38) : glyph,
          ),
        ),
      ),
    );
    if (labelWidth == null) return button;
    return SizedBox(
      width: labelWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: tokens.spacing.s8,
        children: [
          button,
          ExcludeSemantics(
            child: Text(
              name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: tokens.typography.caption.copyWith(color: colors.text2),
            ),
          ),
        ],
      ),
    );
  }
}
