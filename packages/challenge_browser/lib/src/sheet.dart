import 'dart:async';
import 'dart:math';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'browser.dart';
import 'events.dart';
import 'view.dart';

/// How a check sheet ended.
enum ChallengeSheetResult {
  /// The check cleared: `cleared` completed while the sheet showed.
  verified,

  /// The person said they were done.
  done,

  /// The person closed the sheet: Close, Escape, Back, or a tap outside it.
  closed,

  /// The person asked not to be shown this site's check by itself again
  /// ([ChallengeSheetStrings.quiet]).
  quiet,
}

/// The sheet's words, in the app's language.
@immutable
class ChallengeSheetStrings {
  const ChallengeSheetStrings({
    required this.note,
    required this.retry,
    required this.fullScreen,
    required this.exitFullScreen,
    required this.close,
    this.done,
    required this.verified,
    this.quiet,
    this.help,
  });

  /// One plain sentence under the address: what the site asks, and why.
  final String note;
  final String retry;
  final String fullScreen;
  final String exitFullScreen;
  final String close;

  /// The person's word that a check they finished cleared, for checks the app can't see clear. Null
  /// leaves the button out: a sign-in finishes by itself, when the page reaches its redirect.
  final String? done;

  /// Shown when the check clears, just before the sheet closes.
  final String verified;

  /// A button that closes the sheet with [ChallengeSheetResult.quiet]: the
  /// person doesn't want this site's check to open by itself again. Null
  /// leaves it out.
  final String? quiet;

  /// One line under [note] that helps with checks that keep showing.
  final String? help;
}

/// Shows [browser]'s page so a person can finish a check the hidden page couldn't: Cloudflare's
/// checkbox, a captcha. The sheet takes the shape that suits the screen: a bottom sheet on phones, a
/// compact dialog on tablets and desktops, the whole screen on a TV ([tv]), with its buttons above
/// the page there, a short D-pad press away.
///
/// Completes with [ChallengeSheetResult.verified] once [cleared] completes, after showing
/// [ChallengeSheetStrings.verified] for a moment. The page stays the caller's, loaded and running,
/// whatever the result.
Future<ChallengeSheetResult> showChallengeSheet(
  BuildContext context, {
  required ChallengeBrowser browser,
  required ChallengeSheetStrings strings,
  Future<void>? cleared,
  bool tv = false,
}) async {
  // Asked once, and not followed: [context] may be the app's navigator's, which would build every
  // open page again at each step of a resize from then on.
  final window = context.getInheritedWidgetOfExactType<MediaQuery>()!.data.size;
  final shape = tv
      ? _Shape.tv
      : window.shortestSide < 600
      ? _Shape.phone
      : _Shape.dialog;
  // In English whatever the app's language, Material's own words and direction too: nothing in it
  // needs translating.
  Widget sheet(BuildContext context) => Localizations.override(
    context: context,
    locale: const Locale('en'),
    child: Theme(
      data: _withFocus(Theme.of(context), tv: tv),
      child: _ChallengeSheet(browser: browser, strings: strings, cleared: cleared, shape: shape),
    ),
  );
  final navigator = Navigator.of(context, rootNavigator: true);
  final result = shape == _Shape.phone
      ? await showModalBottomSheet<ChallengeSheetResult>(
          context: context,
          // Over the app's own bars, as a dialog is: the app's navigator, not the one of the tab that asked.
          useRootNavigator: true,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          // The page scrolls under the finger; the sheet moves by its handle alone.
          enableDrag: false,
          builder: sheet,
        )
      : await showDialog<ChallengeSheetResult>(context: context, builder: sheet);
  // On a desktop Flutter puts its focus away while another app is in front, to give it back later: to a
  // control that went with the sheet, if the sheet closed meanwhile. No key would reach the app again.
  final focus = FocusManager.instance;
  if (navigator.mounted && focus.primaryFocus == focus.rootScope) navigator.focusNode.enclosingScope?.requestFocus();
  return result ?? ChallengeSheetResult.closed;
}

/// [theme] with a focus that shows from where a person sits. Material only tints a button a little, which
/// a light one like Done hardly shows. On a [tv] the button with the focus has its colors the other way
/// round; elsewhere it has a ring round it, two pixels clear of its edge.
ThemeData _withFocus(ThemeData theme, {required bool tv}) {
  final colors = theme.colorScheme;
  WidgetStateProperty<T> on<T>(T focused, T resting) =>
      WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.focused) ? focused : resting);
  final focus = tv
      ? ButtonStyle(
          backgroundColor: on(colors.onSurface, colors.surfaceContainerHighest),
          foregroundColor: on(colors.surface, colors.onSurface),
          iconColor: on(colors.surface, colors.onSurface),
        )
      : ButtonStyle(
          side: on(BorderSide(color: colors.onSurface, width: 3, strokeAlign: 7 / 3), null),
        );
  return theme.copyWith(
    textButtonTheme: TextButtonThemeData(style: focus.merge(theme.textButtonTheme.style)),
    filledButtonTheme: FilledButtonThemeData(style: focus.merge(theme.filledButtonTheme.style)),
    iconButtonTheme: IconButtonThemeData(style: focus.merge(theme.iconButtonTheme.style)),
  );
}

enum _Shape { phone, dialog, tv }

/// The phone sheet's least height, in logical pixels: the page keeps about 200 of them on a 360×640
/// phone, under the note and two lines of buttons.
const _phoneMinHeight = 460.0;

/// Whether the page is a window of its own over the app's ([ChallengeBrowserView]): what the app draws
/// there, a menu too, is behind it. Under Wayland it shows in front, but a click still goes to the page.
bool get _pageOnTop => switch (defaultTargetPlatform) {
  TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

/// Below this height, a phone on its side, the page gets what would go to words and a row of buttons. A
/// tablet's window as low as that, above the keyboard say, has less space round its dialog.
const _lowHeight = 480.0;

/// The same for the room inside a tablet's dialog, which the keyboard takes.
const _lowRoom = 400.0;

class _ChallengeSheet extends StatefulWidget {
  const _ChallengeSheet({required this.browser, required this.strings, required this.cleared, required this.shape});

  final ChallengeBrowser browser;
  final ChallengeSheetStrings strings;
  final Future<void>? cleared;
  final _Shape shape;

  @override
  State<_ChallengeSheet> createState() => _ChallengeSheetState();
}

class _ChallengeSheetState extends State<_ChallengeSheet> {
  StreamSubscription<BrowserEvent>? _events;
  Uri? _url;
  double _progress = 1;
  bool _fullScreen = false;
  bool _verified = false;

  @override
  void initState() {
    super.initState();
    _events = widget.browser.events.listen(_onEvent);
    unawaited(_locate());
    widget.cleared?.then((_) => _verify());
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  /// Where the page already is: it loaded before the sheet opened. An engine that doesn't answer
  /// ([ChallengeBrowser.evaluate]'s timeout), or answers what can't be read, leaves it to the page's
  /// next event.
  Future<void> _locate() async {
    final Object? href;
    try {
      href = jsonDecode(await widget.browser.evaluate('location.href'));
    } catch (_) {
      return;
    }
    if (href is! String) return;
    final url = Uri.tryParse(href);
    if (mounted && _url == null) setState(() => _url = url);
  }

  void _onEvent(BrowserEvent event) {
    switch (event) {
      case PageStarted(:final url):
        setState(() {
          _url = url;
          _progress = 0;
        });
      case PageProgress(:final value):
        setState(() => _progress = value);
      case PageFinished(:final url):
        setState(() {
          _url = url;
          _progress = 1;
        });
      default:
    }
  }

  Future<void> _verify() async {
    if (!mounted) return;
    setState(() => _verified = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted && ModalRoute.of(context)!.isCurrent) Navigator.pop(context, ChallengeSheetResult.verified);
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final theme = Theme.of(context);
    final tv = widget.shape == _Shape.tv;
    final url = _url;
    final others = <({String label, IconData? icon, VoidCallback onPressed})>[
      (label: strings.retry, icon: Icons.refresh, onPressed: () => widget.browser.evaluate('location.reload()')),
      if (!tv)
        (
          label: _fullScreen ? strings.exitFullScreen : strings.fullScreen,
          icon: _fullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
          onPressed: () => setState(() => _fullScreen = !_fullScreen),
        ),
      if (strings.quiet case final quiet?)
        (label: quiet, icon: null, onPressed: () => Navigator.pop(context, ChallengeSheetResult.quiet)),
    ];
    final ends = [
      TextButton(onPressed: () => Navigator.pop(context, ChallengeSheetResult.closed), child: Text(strings.close)),
      if (strings.done case final done?)
        FilledButton(onPressed: () => Navigator.pop(context, ChallengeSheetResult.done), child: Text(done)),
    ];
    final buttons = [
      for (final other in others)
        if (other.icon case final icon?)
          TextButton.icon(onPressed: other.onPressed, icon: Icon(icon), label: Text(other.label))
        else
          TextButton(onPressed: other.onPressed, child: Text(other.label)),
      ...ends,
    ];
    // A phone's sheet and the dialog are narrow: a column of buttons would leave the page no room.
    final compact = widget.shape == _Shape.phone || widget.shape == _Shape.dialog && !_fullScreen;
    final phone = widget.shape == _Shape.phone;
    final height = MediaQuery.sizeOf(context).height;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // What a dialog keeps clear round it and in it where its window is low; null leaves it as it is.
    final edge = widget.shape == _Shape.dialog && height - keyboard < _lowHeight ? 8.0 : null;
    final more = PopupMenuButton<VoidCallback>(
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        for (final other in others)
          PopupMenuItem(
            value: other.onPressed,
            child: ListTile(title: Text(other.label)),
          ),
      ],
    );
    final content = Padding(
      // A phone's sheet reaches the screen's bottom edge: its buttons stay above the system's navigation bar.
      padding: EdgeInsets.fromLTRB(
        16,
        phone ? 0 : edge ?? 16,
        16,
        edge ?? 16 + (phone ? MediaQuery.paddingOf(context).bottom : 0),
      ),
      child: LayoutBuilder(
        builder: (context, room) {
          // By the room itself too: the dialog follows a keyboard that goes in some frames, and what stands in
          // it must fit in each.
          final low = switch (widget.shape) {
            _Shape.phone => height < _lowHeight,
            _Shape.dialog => edge != null || room.maxHeight < _lowRoom,
            _Shape.tv => false,
          };
          // A sign-in's keyboard leaves the page little on a small tablet: the words wait until it has gone.
          final typing = low && !phone && keyboard > 0;
          // The dialog has all of them in sight: those with an icon beside the address, as a browser has them,
          // and the rest beside Close and Done. A phone's go under a menu, but for a phone-sized window whose
          // page would hide it.
          final inSight = compact && !low && (!phone || _pageOnTop);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  // Like a browser's address bar: the site the check is for.
                  Icon(url?.scheme == 'https' ? Icons.lock_outline : Icons.public, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(url?.host ?? '', style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                  ),
                  // A third of a tablet has no room for them there.
                  if (inSight || low && !phone && room.maxWidth >= 360)
                    for (final other in others)
                      if (other.icon case final icon?)
                        IconButton(onPressed: other.onPressed, icon: Icon(icon), tooltip: other.label),
                  if (tv) ...[
                    const SizedBox(width: 16),
                    ...buttons.expand((b) => [b, const SizedBox(width: 8)]),
                  ],
                  if (low) ...[
                    // Not above the keyboard: a menu takes the keys from the page, the keyboard goes, and the
                    // menu with it, before its choice is told. What is only in there waits so long.
                    if (!typing) more,
                    ...ends.expand((b) => [const SizedBox(width: 8), b]),
                  ],
                ],
              ),
              if (!typing || _verified) ...[
                const SizedBox(height: 8),
                // Large text scrolls: the page is what the sheet is for.
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: room.maxHeight / 4),
                  child: _Words(
                    children: [
                      if (_verified)
                        Row(
                          children: [
                            Icon(Icons.check_circle, color: theme.colorScheme.primary, size: 18),
                            const SizedBox(width: 8),
                            Expanded(child: Text(strings.verified, style: theme.textTheme.bodyMedium)),
                          ],
                        )
                      else
                        Text(
                          strings.note,
                          style: theme.textTheme.bodyMedium,
                          maxLines: low ? 1 : null,
                          overflow: low ? TextOverflow.ellipsis : null,
                        ),
                      if (strings.help case final help? when !_verified && !low)
                        Text(help, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                height: 4,
                child: _progress < 1 ? LinearProgressIndicator(value: _progress == 0 ? null : _progress) : null,
              ),
              const SizedBox(height: 8),
              Expanded(
                // What stands around it changes as a phone turns: without a key the page's view would be built
                // anew then, and lose the keyboard in the middle of a check.
                key: const ValueKey('page'),
                // A TV's D-pad, and a keyboard on a desktop, start inside the page. The D-pad goes through a
                // check's controls in order: its checkbox can't be reached by position.
                child: ChallengeBrowserView(
                  browser: widget.browser,
                  autofocus: widget.shape != _Shape.phone,
                  dpadInTabOrder: true,
                  // The page's drags are its own, ahead of a sheet or anything else around it: it scrolls.
                  gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
                ),
              ),
              if (!tv && !low) ...[
                const SizedBox(height: 8),
                if (compact)
                  // Large text puts what doesn't fit on a line of its own.
                  OverflowBar(
                    alignment: inSight && strings.quiet == null
                        ? MainAxisAlignment.end
                        : MainAxisAlignment.spaceBetween,
                    overflowAlignment: OverflowBarAlignment.end,
                    children: [
                      if (!inSight) more,
                      if (inSight)
                        for (final other in others)
                          if (other.icon == null) TextButton(onPressed: other.onPressed, child: Text(other.label)),
                      Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: ends),
                    ],
                  )
                else
                  OverflowBar(alignment: MainAxisAlignment.end, spacing: 8, children: buttons),
              ],
            ],
          );
        },
      ),
    );
    return switch (widget.shape) {
      // Six tenths of the screen, but room enough for a check on a small phone; above the keyboard, which
      // a sign-in's fields bring up, with the page taking what room is left.
      _Shape.phone => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: _fullScreen ? height : (height * 0.6).clamp(min(_phoneMinHeight, height * 0.9), height),
          child: content,
        ),
      ),
      // As high as a captcha's pictures need, where the window has the room; a dialog keeps clear of its edges.
      _Shape.dialog when !_fullScreen => Dialog(
        insetPadding: edge == null ? null : EdgeInsets.all(edge),
        child: SizedBox(width: 480, height: 640, child: content),
      ),
      _ => Dialog.fullscreen(child: content),
    };
  }
}

/// The words under the address. Where large text doesn't fit they are a stop for the keys, between the
/// address and the page: Up and Down read on in them, and leave them at either end.
class _Words extends StatefulWidget {
  const _Words({required this.children});

  final List<Widget> children;

  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  final _scroll = ScrollController();
  // Nothing to stop at until a layout says that they don't fit.
  final _focus = FocusNode(debugLabel: 'words', canRequestFocus: false);

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final position = _scroll.position;
    // Half of what shows, so that a person keeps their place.
    final by = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => position.viewportDimension / 2,
      LogicalKeyboardKey.arrowUp => -position.viewportDimension / 2,
      _ => 0.0,
    };
    final to = (position.pixels + by).clamp(position.minScrollExtent, position.maxScrollExtent);
    if (to == position.pixels) return KeyEventResult.ignored;
    position.jumpTo(to);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    onNotification: (measured) {
      _focus.canRequestFocus = measured.metrics.maxScrollExtent > 0;
      return false;
    },
    child: Focus(
      focusNode: _focus,
      onKeyEvent: _onKeyEvent,
      child: ListenableBuilder(
        listenable: _focus,
        // The ring of the sheet's buttons ([_withFocus]).
        builder: (context, words) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: _focus.hasPrimaryFocus
                ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3, strokeAlign: 7 / 3)
                : null,
          ),
          child: words,
        ),
        child: SingleChildScrollView(
          controller: _scroll,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: widget.children),
        ),
      ),
    ),
  );
}
