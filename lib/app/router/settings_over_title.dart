import 'dart:async' show Completer;

import 'package:flutter/foundation.dart' show ValueKey;
import 'package:go_router/go_router.dart'
    show GoRouter, ImperativeRouteMatch, RouteMatchBase, RouteMatchList;
import 'package:skystream/app/router/route_extra_codec.dart'
    show SettingsPushed;
import 'package:skystream/app/router/settings_location.dart'
    show
        kSettingsOverTitlePath,
        settingsOverTitleLocationOf,
        settingsPlaceOverTitle;
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;
import 'package:skystream/features/settings/settings.dart' show SettingsNote;

/// Whether the page of Settings that is on top over a title shows the one at
/// [place]: as itself, or as the half that something opened in it stands beside
/// ([spellSettingsOverTitle]).
bool settingsOverTitleShows(GoRouter router, SettingsPlace? place) {
  final pages = router.routerDelegate.currentConfiguration.matches;
  final top = pages.isEmpty ? null : _pageIn(pages.last);
  if (top == null) return false;
  if (top.place == place) return true;
  return place != null &&
      top.place?.parent == place &&
      !_isAt(pages[pages.length - 2], place);
}

/// Has the pages over a title stand as a window with room for two halves shows
/// them, or as one with room for one does. [place] is where the page on top is,
/// one that was opened in another page and can stand beside it
/// (`SettingsPageSpec.beside`).
///
/// - **For both halves** it is one page of the router's, with the page it was
///   opened in as its first half, so Back closes the two together.
/// - **For one** it lies over the page that it was opened in, as any other, and
///   Back or a swipe from the edge leads there.
///
/// Nothing on the screen moves: the page on top stays, and the one below it comes
/// or goes unseen. Where that one is scrolled to is in the note of the page on
/// top, which has it from the opening on (`SettingsRouteHost`). The router has no
/// call for that, so its delegate is given the list of pages.
void spellSettingsOverTitle(
  GoRouter router,
  SettingsPlace place, {
  required bool isInTwo,
}) {
  final delegate = router.routerDelegate;
  final list = delegate.currentConfiguration;
  final pages = list.matches;
  final top = _pageIn(pages.last);
  if (top == null || pages.length < 2) return;
  final parent = place.parent!;
  final below = pages[pages.length - 2];
  if (_isAt(below, parent) != isInTwo) return;
  final List<RouteMatchBase> under;
  if (isInTwo) {
    under = pages.sublist(0, pages.length - 2);
  } else {
    under = [
      ...pages.take(pages.length - 1),
      ImperativeRouteMatch(
        pageKey: ValueKey('${pages.last.pageKey.value}-below'),
        matches: router.configuration.findMatch(
          Uri.parse(settingsOverTitleLocationOf(parent)),
          extra: SettingsPushed(SettingsNote()..continueFrom(top.note, parent)),
        ),
        completer: Completer<Object?>(),
      ),
    ];
  }
  delegate.setNewRoutePath(
    RouteMatchList(
      matches: [...under, pages.last],
      uri: list.uri,
      extra: list.extra,
      error: list.error,
      pathParameters: list.pathParameters,
    ),
  );
}

bool _isAt(RouteMatchBase match, SettingsPlace place) =>
    _pageIn(match)?.place == place;

/// The place and the note of a page of Settings over a title; null for any other
/// page.
({SettingsPlace? place, SettingsNote note})? _pageIn(RouteMatchBase match) =>
    switch (match) {
      ImperativeRouteMatch(
        matchedLocation: kSettingsOverTitlePath,
        matches: RouteMatchList(:final uri, extra: SettingsPushed(:final note)),
      ) =>
        (place: settingsPlaceOverTitle(uri), note: note),
      _ => null,
    };
