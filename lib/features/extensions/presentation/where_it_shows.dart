import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart'
    show NavigatorState, Page, Route, RoutePopDisposition;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:nightfall/nightfall.dart'
    show NfOverlayRoute, NfToast, NfToastAction, NfToastKind;
import 'package:sky_core/sky_core.dart'
    show AppDestination, AppNavigator, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart' show shelfText;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart'
    show homeProvidersProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The most characters of a provider's name in a toast, which has two lines.
const int _nameLength = 40;

/// "Home now shows Orbit", with the way there: for the first extension a person
/// installs, which Home takes by itself (`HomeStarter`). Back leads from an
/// extension's page to Settings, and nothing there says that Home is filled.
///
/// Null unless Home went [from] nothing chosen to a provider. [named] sets the
/// provider's own name, and [root] is the navigator over the tabs.
NfToast? homeIsFilled(
  HomeChoiceState? from,
  HomeChoiceState to, {
  required ProviderContainer container,
  required NavigatorState root,
  required AppLocalizations l10n,
  required String Function(String name) named,
}) {
  if (from is! HomeUnchosen || to is! HomeChosen) return null;
  String? name;
  for (final one
      in container.read(homeProvidersProvider).value?.providers ?? const []) {
    if (one.id == to.providerId) name = shelfText(one.name, max: _nameLength);
  }
  if (name == null) return null;
  return NfToast(
    l10n.extHomeShows(named(redactAddresses(name))),
    kind: NfToastKind.success,
    action: NfToastAction(
      label: l10n.home,
      onPressed: () => _leaveFor(
        AppDestination.home,
        root: root,
        navigator: container.read(appNavigatorProvider),
      ),
    ),
  );
}

/// "Its catalogs are in Explore" under [added], "Added Orbit", with the way
/// there. It leads to the add-ons' catalogs, and not to what Explore showed last.
/// [root] is the navigator over the tabs.
NfToast catalogsOnExplore(
  String added, {
  required ProviderContainer container,
  required NavigatorState root,
  required AppLocalizations l10n,
}) => NfToast(
  l10n.extAddonOnExplore,
  title: added,
  kind: NfToastKind.success,
  action: NfToastAction(
    label: l10n.explore,
    onPressed: () {
      final goes = _leaveFor(
        AppDestination.explore,
        root: root,
        navigator: container.read(appNavigatorProvider),
      );
      if (!goes) return;
      container.read(exploreFeedProvider.notifier).setMode(ExploreMode.stremio);
    },
  ),
);

/// Goes to the first page of [tab], and says whether it did.
///
/// A toast lies over all of the app. What is open on [root] over the page that
/// showed it, an extension's detail say, would stay open over the tab, so it
/// closes first. One that refuses to close, as a form with changes in it does,
/// asks what it asks at Back, and nobody goes.
bool _leaveFor(
  AppDestination tab, {
  required NavigatorState root,
  required AppNavigator navigator,
}) {
  while (root.mounted) {
    Route<Object?>? top;
    root.popUntil((route) {
      top = route;
      return true;
    });
    // The app's own pages have one, and what a page opens over itself has none.
    if (top == null || top!.isFirst || top!.settings is Page<Object?>) break;
    if (top!.popDisposition == RoutePopDisposition.doNotPop) {
      unawaited(root.maybePop());
      return false;
    }
    // One that wants an answer, as the news of an update, takes a pop for "no".
    if (top case NfOverlayRoute(dismissible: false)) return false;
    root.pop();
  }
  navigator.openTab(tab);
  return true;
}
