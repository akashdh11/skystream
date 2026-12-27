import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show AnimationStyle, MaterialApp;
import 'package:nightfall/nightfall.dart'
    show InputModalityScope, NfScrollBehavior, NfTheme;
import 'package:sky_core/sky_core.dart' show AppChannel, DeviceFacts;
import 'package:skystream/app/app.dart' show deviceClassFor;
import 'package:skystream/app/desktop/system_access_scope.dart'
    show SystemAccessScope;
import 'package:skystream/app/shell/desktop_title_bar.dart'
    show DesktopTitleBar;
import 'package:skystream/common/l10n/app_locale.dart' show resolveAppLocale;
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// An app of one [page], which stands in the app's place while the app itself
/// can't be there: before start-up has what it needs, and while the data is
/// cleared.
///
/// There is no `ProviderScope`, so it brings what the page needs itself:
/// Nightfall's theme for the class of the device ([facts]), which the page's
/// tokens and buttons read; the language ([locale], or the device's by the app's
/// rule, `resolveAppLocale` with nothing saved); the TV's focus look from the
/// first frame (`InputModalityScope`); what a desktop's screen reader is told
/// (`SystemAccessScope`, which stands over the app's own root and not over this
/// one); and the desktop title bar of Windows and Linux, whose native one the
/// window set-up hides. There is no `Scaffold`: one on screen means the shell is
/// up (contract §3.5).
///
/// **A link changes nothing.** There is no router, so a link that comes while
/// it shows would go to `MaterialApp`'s Navigator as a route name, which
/// nothing names. So the app takes it first, and gives it to [onLink] where
/// somebody wants it: its state
/// is a binding observer whose `didPushRouteInformation` answers true, added
/// in its `initState`, which runs before `WidgetsApp` adds its own, and the
/// binding stops at the first observer that takes a link. The screen stays one
/// page, so one Back leaves, as on any launch (the W2 re-review). The observer
/// goes with the app. `onUnknownRoute` stays as a backstop: a name that reaches
/// the Navigator all the same gets the page again, with no transition, where
/// Flutter would throw and the error capture would record a crash (the W1
/// re-review).
class BareApp extends StatefulWidget {
  /// An app that shows [page] and nothing else.
  const BareApp({
    super.key,
    required this.facts,
    required this.page,
    this.locale,
    this.onLink,
  });

  /// What start-up knows of the device.
  final DeviceFacts facts;

  /// The one page.
  final Widget page;

  /// The language, or null for the device's.
  final Locale? locale;

  /// Keeps a link for the app that comes after this one.
  final void Function(RouteInformation link)? onLink;

  @override
  State<BareApp> createState() => _BareAppState();
}

class _BareAppState extends State<BareApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    // Ahead of MaterialApp's own observer, which its WidgetsApp adds as it is
    // built, below this.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Takes a link that comes meanwhile: there is no app behind the page to open
  /// it in.
  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) {
    widget.onLink?.call(routeInformation);
    return SynchronousFuture<bool>(true);
  }

  @override
  Widget build(BuildContext context) => SystemAccessScope(child: _app(context));

  Widget _app(BuildContext context) => MaterialApp(
    title: AppChannel.current.displayName,
    debugShowCheckedModeBanner: false,
    scrollBehavior: const NfScrollBehavior(),
    theme: NfTheme.build(
      device: deviceClassFor(widget.facts, View.of(context).display),
    ),
    themeAnimationStyle: AnimationStyle.noAnimation,
    locale: widget.locale,
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    localeListResolutionCallback: (locales, _) =>
        resolveAppLocale(saved: null, deviceLocales: locales ?? const []),
    builder: (context, child) => InputModalityScope(
      television: widget.facts.isTv,
      child: DesktopTitleBar(child: child!),
    ),
    home: widget.page,
    onUnknownRoute: (settings) => PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) => widget.page,
    ),
  );
}
