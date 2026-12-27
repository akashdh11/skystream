import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/net/wifi_sign_in.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopIdOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the stop of the button to the sign-in has after the stop of the page's
/// Retry, which stands beside it ([WifiSignInOr]).
const String kSignInStop = '.sign-in';

/// What a page says that has nothing to show, because something failed or nobody
/// had anything, although the device has a connection: [child], and in its place,
/// while the Wi-Fi wants a sign-in, that it does, with a button to it, the page's
/// own [retry] and [also].
///
/// The system is asked once, as this comes. A page that got nothing asks too: such
/// a Wi-Fi answers with its own page, and a source finds nothing in that. After
/// the sign-in the page tries again by itself, through [retry].
///
/// **Focus.** Retry keeps its stop, so a person at the keys stays on it as the
/// message comes, and what a press does never changes under a finger or a remote.
/// The button to the sign-in, the first one, has Retry's stop with [kSignInStop].
/// As the page tries again by itself the focus goes from there to Retry before
/// that: the page then does with it what it does as Retry is pressed.
class WifiSignInOr extends StatefulWidget {
  const WifiSignInOr({
    super.key,
    required this.retry,
    this.also,
    this.claimFocus = true,
    required this.child,
  });

  /// The page's Retry, with a stop, as [child] has it where it has one.
  final NfAction retry;

  /// What helps without the internet, or null.
  final NfAction? also;

  /// As [NfEmptyState.claimFocus].
  final bool claimFocus;

  /// What the page says otherwise.
  final Widget child;

  @override
  State<WifiSignInOr> createState() => _WifiSignInOrState();
}

class _WifiSignInOrState extends State<WifiSignInOr> {
  /// Whether the message stands.
  bool _isSaid = false;

  String get _retryStop => widget.retry.stopId!;

  /// The stop here that a person at the keys is on, or null.
  String? get _focused => focusShowsIn<_WifiSignInOrState>(this)
      ? stopIdOf(FocusManager.instance.primaryFocus)
      : null;

  /// Keeps a person at the keys on their button as the message comes or goes, or
  /// has them on Retry where that button goes with it.
  void _keepFocus() {
    final had = _focused;
    if (had == null) return;
    final engine = FocusEngine.of(context);
    final routeKey = FocusMemory.routeKeyOf(context);
    final keys = engine.keyDowns;
    afterFrameFocus(() {
      if (!mounted || engine.keyDowns != keys) return;
      if (!engine.focusStop(routeKey, had)) {
        engine.focusStop(routeKey, _retryStop);
      }
    });
  }

  void _tryAgain() {
    if (_focused == '$_retryStop$kSignInStop') {
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), _retryStop);
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    widget.retry.onPressed();
  }

  @override
  Widget build(BuildContext context) => WifiSignInBuilder(
    hasFailed: true,
    onSignedIn: _tryAgain,
    builder: (context, open) {
      final isSaid = open != null;
      if (isSaid != _isSaid) {
        _isSaid = isSaid;
        _keepFocus();
      }
      if (open == null) return widget.child;
      final l10n = AppLocalizations.of(context)!;
      return NfEmptyState(
        // Other buttons than the page's own: a press that began on one of those
        // is none on these.
        key: const ValueKey('wifi-sign-in'),
        claimFocus: widget.claimFocus,
        error: true,
        live: true,
        icon: NfIcons.wifi,
        title: l10n.wifiSignInTitle,
        body: l10n.wifiSignInBody,
        primary: NfAction(
          label: l10n.wifiSignInOpen,
          stopId: '$_retryStop$kSignInStop',
          onPressed: open,
        ),
        secondary: widget.retry,
        tertiary: widget.also,
      );
    },
  );
}

/// Tells [builder] whether the Wi-Fi wants a sign-in, for a part of a page that
/// words its failures itself ([AsksForSignIn]).
///
/// While it wants one, [builder] gets what opens it, and null otherwise.
class WifiSignInBuilder extends ConsumerStatefulWidget {
  const WifiSignInBuilder({
    super.key,
    required this.hasFailed,
    required this.onSignedIn,
    required this.builder,
  });

  /// As [AsksForSignIn.isSignInWanted] takes them.
  final bool hasFailed;
  final VoidCallback onSignedIn;
  final Widget Function(BuildContext context, VoidCallback? open) builder;

  @override
  ConsumerState<WifiSignInBuilder> createState() => _WifiSignInBuilderState();
}

class _WifiSignInBuilderState extends ConsumerState<WifiSignInBuilder>
    with AsksForSignIn {
  @override
  Widget build(BuildContext context) {
    final wanted = isSignInWanted(
      hasFailed: widget.hasFailed,
      onSignedIn: () => widget.onSignedIn(),
    );
    return widget.builder(
      context,
      wanted ? () => unawaited(openWifiSignIn(context, ref)) : null,
    );
  }
}

/// Asks whether the Wi-Fi wants a sign-in, once for each time that something
/// fails in a page.
///
/// What the system said before that counts for nothing here: it is asked anew,
/// and until it has answered the page says what it says otherwise.
mixin AsksForSignIn<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// The ask about what has failed now, or null while nothing has.
  Object? _signInAsk;

  /// Whether that one is answered.
  bool _isSignInAnswered = false;

  /// Whether something has failed here, although the device has a connection
  /// ([hasFailed]), and the Wi-Fi wants a sign-in. [onSignedIn] is called once it
  /// no longer does, to try again. For the page's `build`, once in each.
  bool isSignInWanted({
    required bool hasFailed,
    required VoidCallback onSignedIn,
  }) {
    ref.listen(wifiSignInProvider, (was, wanted) {
      if (_isSignInAnswered && was == true && !wanted) onSignedIn();
    });
    if (!hasFailed) {
      _signInAsk = null;
      _isSignInAnswered = false;
    } else if (_signInAsk == null) {
      final ask = _signInAsk = Object();
      unawaited(
        ref.read(wifiSignInProvider.notifier).ask().then((_) {
          if (!mounted || !identical(ask, _signInAsk)) return;
          setState(() => _isSignInAnswered = true);
        }),
      );
    }
    return ref.watch(wifiSignInProvider) && _isSignInAnswered;
  }
}

/// Opens the sign-in of the Wi-Fi, and says where it is when nothing opened.
Future<void> openWifiSignIn(BuildContext context, WidgetRef ref) async {
  final toasts = NfToasts.maybeOf(context);
  final l10n = AppLocalizations.of(context)!;
  if (await ref.read(wifiSignInProvider.notifier).open()) return;
  toasts?.show(NfToast(l10n.wifiSignInNotOpened, kind: NfToastKind.error));
}
