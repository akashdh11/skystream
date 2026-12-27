import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/desktop/desktop_window.dart'
    show focusRunningWindow;
import 'package:skystream/app/remote/sent_title.dart';
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/shell/desktop_platform.dart'
    show isDesktopPlatform;
import 'package:skystream/app/shell/shell_back_controller.dart'
    show backDispatcherProvider;
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/remote/play_on.dart' show playOnProvider;
import 'package:skystream/common/search/search_field_call.dart'
    show searchFieldCallProvider;
import 'package:skystream/features/remote/remote.dart'
    show
        RemoteApp,
        isSteeredProvider,
        remoteAppProvider,
        remotePlayOnProvider,
        showRemote;

/// The overrides that join the phone remote to the app: what a phone's orders
/// do here, and "Play on …" of the title pages.
///
/// Only a phone or a tablet has a device to play on. A TV and a computer don't
/// ask for their pairings to say so.
List<Override> remoteOverrides() => [
  remoteAppProvider.overrideWith(_AppUnderRemote.new),
  playOnProvider.overrideWith(
    (ref) =>
        ref.watch(isSteeredProvider) ? null : ref.watch(remotePlayOnProvider),
  ),
];

final class _AppUnderRemote implements RemoteApp {
  _AppUnderRemote(this._ref);

  final Ref _ref;
  late final SentTitle _sent = SentTitle(_ref);
  bool _isRemoteOpen = false;

  @override
  void leavePlayer() => unawaited(
    _ref
        .read(backDispatcherProvider)
        .keyboardBack(_ref.read(appRouterProvider)),
  );

  @override
  Future<void> comeForward() async {
    if (isDesktopPlatform(defaultTargetPlatform)) await focusRunningWindow();
  }

  @override
  void openSearchField() {
    _ref.read(searchFieldCallProvider.notifier).ask();
    _ref.read(appNavigatorProvider).openTab(AppDestination.search);
  }

  @override
  void play(SharedTitle title, {LeftPlace? left}) =>
      unawaited(_sent.open(title, left: left));

  @override
  void openRemote() {
    // The device may have been removed since the message came that offers it.
    if (_isRemoteOpen || _ref.read(remotePlayOnProvider) == null) return;
    final context = _ref
        .read(appRouterProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (context == null) return;
    _isRemoteOpen = true;
    unawaited(showRemote(context).whenComplete(() => _isRemoteOpen = false));
  }
}
