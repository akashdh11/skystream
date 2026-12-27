import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        FocusManager,
        FocusScopeNode,
        ModalRoute,
        ValueNotifier,
        WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEngineController,
        FocusMemory,
        NfContext,
        NfWindowExit,
        afterFrameFocus,
        showNfWindow;
import 'package:sky_extensions/sky_extensions.dart' show CloudStreamUiSession;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShows, focusedContext, stopIdOf;
import 'package:skystream/features/extensions/application/cloudstream_screen_controller.dart';
import 'package:skystream/features/extensions/presentation/cloudstream_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How long the end of a screen that was taken away is waited for: an engine
/// whose plugin blocks its main thread may never answer (Ruling 2F-64).
const Duration _endWait = Duration(seconds: 3);

/// Shows [session], a CloudStream plugin's screen, on the root navigator of
/// [context] until it ends (plan 2F-10, D7; Rulings 2F-12, 2F-66 and 2F-71;
/// plan 6D-R10). Every window of a plugin comes through here, whoever opened
/// it: the app, for its settings or its messages, or the plugin itself, while a
/// person waits on it.
///
/// - **It waits for the first windows**, 2 s at most
///   (`CloudStreamUiSession.firstWindows`): they decide the overlay.
/// - **The overlay** is the kit's window (`showNfWindow`), titled by the
///   plugin's name: over the whole screen on a TV, and wherever a window asks for
///   it (`CloudStreamScreen.fillsScreen`), with the windows above the topmost of
///   those over it as dialogs; otherwise a sheet or a dialog. Neither closes on
///   a tap outside it or a drag.
/// - **The ways out** are the frame's: × asks the screen to close, and after
///   [cloudStreamPatience] "Force close" takes its place. Back is the
///   controller's (`CloudStreamScreenController.back`).
/// - **It follows the windows**: when a window comes that asks for the whole
///   screen, or the last that asked goes, the overlay that is up goes and the
///   other opens, with the same session. A dialog that comes over a full-screen
///   window, or goes, changes no overlay.
/// - **It returns** once the screen has ended. An overlay that goes without
///   the screen ending, as when the app takes it away, force-ends the screen;
///   so does a [context] that is gone. The end is waited for 3 s at most then.
///   The focus goes back to what had it, by its name when that was built anew
///   meanwhile.
///
/// [session] is left as it is: whoever shows it disposes it after.
Future<void> showCloudStreamScreen(
  BuildContext context,
  CloudStreamUiSession session,
) async {
  await session.firstWindows();
  if (!session.closed && context.mounted) await _follow(context, session);
  if (session.closed) return;
  unawaited(session.close(force: true));
  await session.done.timeout(_endWait, onTimeout: () {});
}

/// Shows [session] in one overlay after the other, until it ends or its overlay
/// goes for another reason.
Future<void> _follow(BuildContext context, CloudStreamUiSession session) async {
  final opener = _Opener.ofFocus();
  final closing = ValueNotifier<bool>(session.closing);
  // Held from the first overlay to the last, so that what the person asked of
  // one holds in the next.
  final frame = ProviderScope.containerOf(context, listen: false).listen(
    cloudStreamScreenControllerProvider(session),
    (_, next) {
      // The button keeps its face while a window that has ended goes.
      if (!next.ended) closing.value = next.closing;
    },
  );
  try {
    while (!session.closed) {
      if (!context.mounted) return;
      final exit = await _present(context, session, closing);
      if (exit != CloudStreamScreenExit.switching) return;
      // The overlay that went gives the focus back after its frame, and the next
      // one takes it from there: so it ends where it came from.
      await WidgetsBinding.instance.endOfFrame;
    }
  } finally {
    frame.close();
    closing.dispose();
    opener?.giveBack();
  }
}

/// What had the focus as a screen opened, by its stop's name.
///
/// The kit gives the focus back to the control itself. That has gone when the
/// page round it was built anew under the screen, and the focus would be
/// nowhere: the one with its name gets it then.
final class _Opener {
  _Opener._(this._engine, this._route, this._routeKey, this._stop);

  /// The one with the focus now; null when no stop has it.
  static _Opener? ofFocus() {
    final context = focusedContext;
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    if (context == null || stop == null) return null;
    return _Opener._(
      FocusEngine.of(context),
      ModalRoute.of(context),
      FocusMemory.routeKeyOf(context),
      stop,
    );
  }

  final FocusEngineController _engine;
  final ModalRoute<Object?>? _route;
  final Object _routeKey;
  final String _stop;

  /// Gives it the focus after the frame in which the screen goes, unless
  /// something has it, or lies over the page, by then.
  void giveBack() => afterFrameFocus(() {
    final focused = FocusManager.instance.primaryFocus;
    final isNowhere = focused == null || focused is FocusScopeNode;
    if (!isNowhere || !focusShows || !_engine.isShown(_route)) return;
    _engine.focusStop(_routeKey, _stop);
  });
}

/// Opens the overlay [session]'s windows ask for, and completes with why it
/// went: null when something else took it away.
Future<CloudStreamScreenExit?> _present(
  BuildContext context,
  CloudStreamUiSession session,
  ValueListenable<bool> closing,
) {
  final strings = AppLocalizations.of(context)!;
  final controller = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(cloudStreamScreenControllerProvider(session).notifier);
  final device = context.nf.device;
  final fullScreen = CloudStreamScreen.fillsScreen(session.windows, device);
  return showNfWindow<CloudStreamScreenExit>(
    context,
    title: inOwnDirection(context, session.name),
    fullScreen: fullScreen,
    exit: NfWindowExit(
      label: strings.extensionSheetClose,
      forceLabel: strings.extensionSheetForceClose,
      closing: closing,
      forceAfter: cloudStreamPatience,
      onClose: controller.close,
      onForce: controller.force,
      onBack: () => controller.back(
        fullScreen: fullScreen,
        byKeys: device == DeviceClass.tv || focusShows,
      ),
      stopId: 'cs.close',
    ),
    builder: (_) => CloudStreamScreen(session: session, fullScreen: fullScreen),
  );
}
