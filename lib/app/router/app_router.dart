import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/widgets.dart'
    show BuildContext, RouteInformation, WidgetsBinding;
import 'package:go_router/go_router.dart'
    show
        GoRouter,
        ImperativeRouteMatch,
        RouteBase,
        RouteMatchBase,
        ShellRouteMatch;
import 'package:nightfall/nightfall.dart' show FormFactor;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show LibraryTab, PlayerLaunch, TitleTarget;
import 'package:skystream/app/router/grid_links.dart' show gridLinkRedirect;
import 'package:skystream/app/router/library_links.dart'
    show libraryLinkRedirect, libraryOverTitleRedirect;
import 'package:skystream/app/router/party_links.dart' show partyLinkRedirect;
import 'package:skystream/app/router/remote_links.dart' show remoteLinkRedirect;
import 'package:skystream/app/router/route_extra_codec.dart';
import 'package:skystream/app/router/routes.dart';
import 'package:skystream/app/router/settings_location.dart'
    show kSettingsOverTitlePath, settingsLocationOf, settingsPlaceOverTitle;
import 'package:skystream/app/router/settings_spelling.dart'
    show settingsLocationHere;
import 'package:skystream/app/router/sync_links.dart' show syncLinkRedirect;
import 'package:skystream/app/router/title_links.dart'
    show titleLinkRedirect, titleLocation;
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/features/party/party.dart' show showParty;
import 'package:skystream/features/remote/remote.dart'
    show RemoteInvitation, openInvitationProvider;
import 'package:skystream/features/library/library.dart'
    show libraryTabProvider;
import 'package:skystream/features/sync/sync.dart' show joinByLink;

part 'app_router.g.dart';

// It chooses the app's own Library tab, by its container (`chooseLibraryTab`), and
// has none in its scope.
// ignore: riverpod_lint/provider_dependencies
/// Builds the app's router from the route table.
///
/// - **The start.** The router starts on the Default Home Screen tab, as the
///   setting stands when the router is built. A link that opened the app wins,
///   as go_router has it by default: when the platform starts the app at a
///   location other than `/`, that location comes first. Only the launch's
///   first router starts on it ([ColdLink]): the router a Restart builds
///   starts on the tab.
/// - **Unknown locations.** A location that no route has goes to the Default
///   Home Screen tab (`onException`), as the setting stands then, and never to
///   an error page.
/// - **A link that does not parse.** go_router reads the platform's initial
///   route with `Uri.parse`, in its constructor, so a link such as
///   `skystreamapp://open:abc/x` (Android's filter does not admit it on API 36,
///   but an explicit intent can carry it) would throw there and leave
///   [appRouterProvider] in error, with no router and no app. When the
///   platform's route fails `Uri.tryParse`, the router ignores it and starts
///   on the Default Home Screen tab, as for no link (1E Ruling 55). A link that
///   parses is go_router's as before, and so is `/`.
/// - **A player with nothing to play.** A `/player` whose extra is not a
///   [PlayerLaunch], reached by a link or by a stray `go`, goes to the same
///   tab: `redirect` sends it before any page is built (1E Ruling 43). Left to
///   `PlayerRouteHost`, the `go` would replace the shell by the player, and
///   the host's way out would build the shell again within the player's fade,
///   which mounts the shell's one `GlobalKey` twice. The redirect builds
///   neither the host nor a second shell, and every tab keeps its stack. A
///   `/player` that is pushed has its launch, so it passes. A restored one is
///   not redirected either: it is an imperative match whose uri is the page
///   that pushed it, and the host pops it back to that page.
/// - **A link to a title.** A `/title` whose extra is not [TitlePushed],
///   reached by a link, warm or cold, or by a stray `go`, goes to the same tab
///   for the same reason, and its title is pushed over the tab once the frame
///   that lands there is done (`titleLinkRedirect`, Ruling 2J-2). The push is
///   made on this router, which the redirect holds: `GoRouter.of` finds the
///   router inside a redirect, through go_router's zone, but not in a callback
///   after the frame (Ruling 2J-23, M19). A frame is asked for, though the
///   router's own rebuild after the parse asks for one too. A title is queued
///   once for its frame (Ruling 2J-27 (2)): a refresh of the router,
///   `refresh()` or a `refreshListenable` tick, parses the router's
///   information again, which until the frame ends is still the link itself,
///   and the redirect sees the link a second time. A title that is pushed has
///   its marker, so it passes, and a restored one, being pushed, is not
///   redirected.
/// - **A link to a grid.** A grid location, `<tab>/grid?…`, whose extra is
///   not `GridPushed`, reached by a link or a stray `go`, lands on its tab's
///   root with nothing pushed (`gridLinkRedirect`, Ruling 3B-4): a `go` keys a
///   page by its path pattern, so grids reached that way would share one page.
///   Nothing in the app makes a grid link, so no grid is pushed after the
///   frame. A grid that is pushed has its marker, so it passes; a restored
///   one, a tab switch's included, is not redirected, since the redirect runs
///   on its tab's own location, which passes.
/// - **A link to a tab of Library.** `/library?tab=<tab>` chooses the tab and
///   lands on `/library` (`libraryLinkRedirect`, plan 5A, 5A-R20). The redirect
///   may run while the tree builds, when no provider may change, so the tab is
///   chosen right after it: before the next frame for a link to a running app,
///   and after the first for one that opened it.
/// - **A link that connects a phone to a TV or a computer.** It holds the digits
///   from that screen, which no saved location may: `/settings/remote` stays
///   (`remoteLinkRedirect`).
/// - **A link that lets this device into the sync of others.** It holds their
///   code, which no saved location may: `/settings/backup` stays, and the
///   question about it comes over that page once its frame is done
///   (`syncLinkRedirect`).
/// - **An invitation to a watch party on somebody's own server.** It holds the
///   party's code: `/settings/general` stays, and the form with it comes over that
///   page (`partyLinkRedirect`).
/// - **An address in Settings.** One that leads to nothing on this device goes
///   to the nearest page that is there, and one that is spelled for another
///   layout gets this one's spelling (`settingsLocationHere`; plan 6A, R1 and
///   R2). It is the only thing here that reads Settings' tree, and only for an
///   address with a place in it. It asks the rows' conditions once and follows
///   none, and nor does it follow the window: a router that did would read its
///   location again at each step of a resize. The shell looks at the spelling
///   when the layout changes.
///   The location in force stays as it is while a page that was pushed lies over
///   it (R3). The router reads it again as another page over it is popped, and a
///   new location would drop everything that was pushed. The shell respells it
///   when it is on show again. An app that comes back in another layout than it
///   was closed in loses what lay over Settings, for at that moment the router
///   doesn't say that anything did. The player closes by itself then anyway.
/// - **A link to a page of Settings over a title.** One whose extra is not
///   [SettingsPushed], reached by a link or a stray `go`, has no title under it:
///   it goes to the same page in the Settings tab, and from there as any address
///   in Settings does.
/// - **A link to Library over a title.** It goes to the same tab in the Library
///   tab, for the same reason (`libraryOverTitleRedirect`).
/// - **Saved state.** It is saved under `router`, and a player launch is saved
///   as a marker only, a title's push without its auto-play
///   ([AppRouteExtraCodec]).
/// - **Logs.** go_router's diagnostics are on in a debug build.
///
/// [routes] are the app's own, [$appRoutes], unless a test gives others.
///
/// Read the router from [appRouterProvider], which keeps the one router of the
/// app and disposes it.
GoRouter buildAppRouter(Ref ref, {List<RouteBase>? routes}) {
  // Assigned as the constructor returns, before the router parses anything:
  // that waits for the router's widget to mount.
  late final GoRouter router;
  String home() => ref.read(defaultHomeDestinationProvider).path;

  // The link's title waiting for the end of the frame, if any: the same title
  // is not queued again before it is pushed.
  TitleTarget? queued;
  void pushAfterThisFrame(TitleTarget target) {
    if (target == queued) return;
    queued = target;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        queued = null;
        unawaited(
          router.push<void>(titleLocation(target), extra: const TitlePushed()),
        );
      })
      ..scheduleFrame();
  }

  // The code of a link, until the end of the frame, for the same reason.
  String? asked;
  void afterThisFrame(String code, Future<void> Function(BuildContext) open) {
    if (code == asked) return;
    asked = code;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        asked = null;
        final context = rootNavigatorKey.currentContext;
        if (context != null) unawaited(open(context));
      })
      ..scheduleFrame();
  }

  // The app's own tab, not the one that Library over a title has in a scope of
  // its own: so it is the container that is asked, for a provider may read one
  // that can be scoped only where it can be scoped itself.
  // ignore: riverpod_lint/provider_dependencies
  void chooseLibraryTab(LibraryTab tab) => scheduleMicrotask(() {
    if (!ref.mounted) return;
    ref.container.read(libraryTabProvider.notifier).choose(tab);
  });
  void invite(RemoteInvitation invitation) => scheduleMicrotask(() {
    if (ref.mounted) ref.read(openInvitationProvider.notifier).put(invitation);
  });

  return router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: home(),
    overridePlatformDefaultLocation:
        !ref.read(coldLinkProvider).take() || _platformRouteDoesNotParse(),
    routes: routes ?? $appRoutes,
    extraCodec: const AppRouteExtraCodec(),
    restorationScopeId: 'router',
    redirect: (context, state) {
      if (state.matchedLocation == kPlayerPath &&
          state.extra is! PlayerLaunch) {
        return home();
      }
      if (state.matchedLocation == kSettingsOverTitlePath &&
          state.extra is! SettingsPushed) {
        return settingsLocationOf(settingsPlaceOverTitle(state.uri));
      }
      return titleLinkRedirect(
            state,
            home: home(),
            pushLater: pushAfterThisFrame,
          ) ??
          gridLinkRedirect(state) ??
          libraryOverTitleRedirect(state) ??
          libraryLinkRedirect(state, choose: chooseLibraryTab) ??
          remoteLinkRedirect(state, invite: invite) ??
          syncLinkRedirect(
            state,
            ask: (code, server) => afterThisFrame(
              code,
              (context) => joinByLink(context, code, server: server),
            ),
          ) ??
          partyLinkRedirect(
            state,
            open: (invitation) => afterThisFrame(
              invitation.code,
              (context) => showParty(context, invitation: invitation),
            ),
          ) ??
          switch (settingsLocationHere(
            state.uri,
            formFactor: FormFactor.peek(context),
            read: ref.read,
          )) {
            final to? when !_liesUnderAPage(router, state.uri) => to,
            _ => null,
          };
    },
    onException: (context, state, router) => router.go(home()),
    debugLogDiagnostics: kDebugMode,
  );
}

/// Whether [uri] is the location that [router] is at, with a page that was
/// pushed over it, on the tab or over the shell.
bool _liesUnderAPage(GoRouter router, Uri uri) {
  final inForce = router.routerDelegate.currentConfiguration;
  return inForce.uri == uri && _anyPushed(inForce.matches);
}

/// Whether one of [matches], or of those of a shell among them, is a page that
/// was pushed.
bool _anyPushed(List<RouteMatchBase> matches) => matches.any(
  (match) =>
      match is ImperativeRouteMatch ||
      (match is ShellRouteMatch && _anyPushed(match.matches)),
);

/// The app's one router, built by [buildAppRouter] and disposed with the
/// provider.
///
/// It reads the Default Home Screen tab and does not watch it. The setting only
/// matters to the router when it starts, and when it meets a location it cannot
/// show, an unknown one or a player with nothing to play, which reads the
/// setting again. A router built anew for each change would drop every tab's
/// stack under a person who is using the app.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final router = buildAppRouter(ref);
  ref.onDispose(router.dispose);
  return router;
}

/// The link that opened the app, the platform's initial route, as the routers
/// of one launch read it: only the first starts on it (the whole-phase
/// review's Minor 4).
///
/// The error panel's Restart tears the app's root down and mounts it again,
/// with a new router, while the platform's initial route stays what it was. A
/// router that started on it again would open the link again, and a link whose
/// page crashes would loop through Restart. So start-up keeps one of these for
/// the launch, across its Restarts (it overrides [coldLinkProvider]), and the
/// routers after the first start on the Default Home Screen tab. A link that
/// comes while the app runs is not this one: it reaches the router as ever.
///
/// Nor is one that comes while no router is there, as during the import or while
/// somebody says who they are. It waits here too ([hold]), since the root may be
/// another one by the time that there is a router again.
final class ColdLink {
  /// Whether a router of the launch has asked ([take]).
  bool _taken = false;

  /// Whether the router built last starts on the platform's initial route: the
  /// launch's first. False before any router is built.
  bool _latestStartsOnIt = false;

  /// Whether the router being built may start on the platform's initial
  /// route: true for the launch's first router, and false for every one after
  /// it.
  bool take() {
    _latestStartsOnIt = !_taken;
    _taken = true;
    return _latestStartsOnIt;
  }

  /// Whether the router built last started on the platform's initial route,
  /// as [take] said for it: a router built since a Restart did not.
  bool get latestStartsOnIt => _latestStartsOnIt;

  /// The next router starts on the link that opened the app, if the last one was
  /// to and never showed: somebody chose another profile first.
  void giveBack() {
    if (_latestStartsOnIt) _taken = false;
  }

  RouteInformation? _held;

  /// Keeps [link], which came while no router was there to take it. The latest
  /// one counts.
  void hold(RouteInformation link) => _held = link;

  /// Whether one waits for a router.
  bool get holdsLink => _held != null;

  /// Gives out the one that waits, once.
  RouteInformation? takeHeld() {
    final link = _held;
    _held = null;
    return link;
  }
}

/// The launch's [ColdLink]. Start-up overrides it with one kept across the
/// launch's Restarts. Without that, each container has its own, and its router
/// is the first.
@Riverpod(keepAlive: true)
ColdLink coldLink(Ref ref) => ColdLink();

/// Whether the platform's initial route is a link that does not parse: the one
/// go_router's own `Uri.parse` would throw on (1E Ruling 55).
bool _platformRouteDoesNotParse() =>
    Uri.tryParse(WidgetsBinding.instance.platformDispatcher.defaultRouteName) ==
    null;
