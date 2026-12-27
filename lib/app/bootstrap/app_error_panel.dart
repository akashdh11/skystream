import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show ErrorDescription, FlutterError, FlutterErrorDetails, kReleaseMode;
import 'package:flutter/rendering.dart'
    show
        ContainerParentDataMixin,
        ContainerRenderObjectMixin,
        RenderObjectWithChildMixin,
        RenderProxyBox,
        RenderSliver,
        RenderSliverToBoxAdapter;
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfIcons, NfTheme;
import 'package:sky_core/sky_core.dart' show redactSecrets;
import 'package:skystream/common/diagnostics/error_display.dart';
import 'package:skystream/common/l10n/app_texts.dart' show englishTexts;
import 'package:skystream/core/utils/app_utils.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Replaces Flutter's red screen in debug and its grey box in release with
/// [AppErrorPanel], for every widget that throws while it builds.
///
/// Bootstrap installs it once, with the rest of the error handling (1G-14).
void installAppErrorWidget() {
  ErrorWidget.builder = _panelFor;
}

Widget _panelFor(FlutterErrorDetails details) =>
    AppErrorPanel(details: details);

/// What the app shows where a widget threw while it was built: a plain account
/// of what went wrong, a way back when the route can pop, and Restart.
///
/// The panel is ported from v2's `AppErrorView`. The hard constraint on it is
/// that it is dropped into whatever slot the widget that threw was occupying,
/// which may be a 20 dp row in a list, an unbounded column or the whole window,
/// and it must never itself throw or overflow, because a second exception here
/// builds another panel through [ErrorWidget.builder]. Hence:
///
/// * It assumes no [Directionality], [MediaQuery], [Theme] or [Localizations]
///   above it, because the widget that threw may be above all of them: it adds
///   a direction and a media query when there are none, takes Nightfall's theme
///   when there is no theme (Material's own fallback is light, with a purple
///   button, in an app that has no light), and takes English when there are no
///   localisations.
/// * Below 260 x 200 it shows one line, [AppLocalizations.generalError] and a
///   glyph, because the full form cannot fit and a second overflow painted on
///   the first helps nobody. That line is at most 320 x 40 where the slot sets
///   no limit, so an item of a horizontal rail, which has none along it, gets
///   a line and no layout error. From 260 x 200 it shows the full form, which
///   scrolls in a bounded slot and is the size of its content in an unbounded
///   one, where a scroll view cannot sit. Where the slot sets no width, as a
///   tall item of a rail does, the full form is no wider than 480 dp, so its
///   longest line wraps and a row it stands in does not overflow.
/// * One `catch` around the build shows a plain dark box instead of throwing.
///   What the error says and its stack are each read inside a `catch` of their
///   own, so an error that cannot print itself still gets the title and
///   Restart. There is none around the layout, which would leave a dark box
///   with no control, a dead end on a TV.
/// * What throws further down in it, a button for one, the framework answers
///   with another panel, inside this one. That is the plain dark box and
///   nothing more, which holds nothing that could throw, and the rest of this
///   panel stands.
/// * It is a render object itself, and no widget that builds. Its place may
///   refuse that render object, as a place among slivers does a box, and the
///   framework hands such an error to the nearest widget round it that builds,
///   which answers with another panel. Were that one inside this panel, there
///   would be a panel in a panel without end, in a frame that never ends
///   (seen on 23 December, in Library on a TV). So it stands as a sliver where
///   slivers are, and from a place that takes neither the error goes on to what
///   is round it, whose place has the panel then.
///
/// The full form is the error glyph, [AppLocalizations.generalError], the
/// summary of the error ([describeErrorForDisplay]) and the buttons: Go back,
/// which shows only when the route above can pop, and Restart, which
/// [AppUtils.restartApp] answers. Restart has `autofocus`, so a TV remote
/// reaches it in the first frame and OK restarts. Where [showDiagnostics] is on
/// the stack of the error shows under the summary, redacted.
///
/// Its colours come from the theme the app builds with `NfTheme`: the surface,
/// the error colour of the glyph and the two text colours. At rest nothing in
/// it animates, so Reduce Motion has nothing to stop. After the first D-pad key
/// Material draws its focus highlight with a fade of about a tenth of a second,
/// whatever Reduce Motion says, and the panel does not turn that off. The
/// buttons are Material's own `FilledButton` and `TextButton`, and not the
/// kit's: the panel can be built above the `MaterialApp`, where the kit's
/// tokens are not there to read.
class AppErrorPanel extends SingleChildRenderObjectWidget {
  /// A panel for the error in [details]. Pass [showDiagnostics] to show the
  /// stack under the summary or to hide it.
  AppErrorPanel({
    super.key,
    required this.details,
    this.showDiagnostics = !kReleaseMode,
  }) : super(
         child: _Panel(details: details, showDiagnostics: showDiagnostics),
       );

  /// The error the framework reports.
  final FlutterErrorDetails details;

  /// Whether to append the stack of the error under the summary. Off in
  /// release, where the one-line summary is all a person needs to quote.
  final bool showDiagnostics;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _holdsSlivers(context.findAncestorRenderObjectOfType<RenderObject>())
      ? RenderSliverToBoxAdapter()
      : RenderProxyBox();

  /// Whether what is in [round] has to be a sliver.
  static bool _holdsSlivers(RenderObject? round) =>
      round is RenderObjectWithChildMixin<RenderSliver> ||
      round
          is ContainerRenderObjectMixin<
            RenderSliver,
            ContainerParentDataMixin<RenderSliver>
          >;
}

/// What an [AppErrorPanel] shows.
class _Panel extends StatelessWidget {
  const _Panel({required this.details, required this.showDiagnostics});

  final FlutterErrorDetails details;
  final bool showDiagnostics;

  /// Below either of these the full form cannot fit, so the compact one is used
  /// instead of overflowing.
  static const double _minFullWidth = 260;
  static const double _minFullHeight = 200;

  /// What the compact form takes along an axis its slot sets no limit on.
  static const double _compactMaxWidth = 320;
  static const double _compactMaxHeight = 40;

  /// The widest the full form is in a slot that sets no width.
  static const double _fullMaxWidth = 480;

  @override
  Widget build(BuildContext context) {
    // Inside another panel, of which something has thrown.
    if (context.findAncestorWidgetOfExactType<_Panel>() != null) {
      return _plainBox;
    }
    try {
      return _build(context);
    } catch (_) {
      // Never recurse into ErrorWidget.builder from the error widget itself.
      return _plainBox;
    }
  }

  Widget _build(BuildContext context) {
    // With no Theme above, Material's own fallback is light, with a purple
    // button, in an app that has no light. Nightfall's theme needs no context
    // to build, and it is cached, so the panel brings it (1G-10's review).
    final ownTheme = context.findAncestorWidgetOfExactType<Theme>() == null
        ? NfTheme.build(device: DeviceClass.phone)
        : null;
    final colors = (ownTheme ?? Theme.of(context)).colorScheme;

    Widget content = Material(
      color: colors.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tooNarrow =
              constraints.hasBoundedWidth &&
              constraints.maxWidth < _minFullWidth;
          final tooShort =
              constraints.hasBoundedHeight &&
              constraints.maxHeight < _minFullHeight;
          return tooNarrow || tooShort
              ? _compact(context, constraints, colors)
              : _full(context, constraints, colors);
        },
      ),
    );

    if (ownTheme != null) content = Theme(data: ownTheme, child: content);

    // Anything under runApp has one, from the view, so this is a safeguard for
    // a panel built outside any view.
    if (MediaQuery.maybeSizeOf(context) == null) {
      content = MediaQuery(data: const MediaQueryData(), child: content);
    }
    return Directionality(
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      child: content,
    );
  }

  /// A slot too small for buttons: say what happened and nothing else.
  ///
  /// [LimitedBox] gives an axis its slot sets no limit on a limit of its own,
  /// so [OverflowBox], which is as big as its constraints allow, is never
  /// handed an infinite size: a horizontal rail gives its items none along it,
  /// and that threw ten layout errors (1G-10's review). [OverflowBox] hands the
  /// row an unbounded height so a 20 dp slot produces a clipped row rather than
  /// a RenderFlex overflow, which would be a second error painted over the
  /// first.
  Widget _compact(
    BuildContext context,
    BoxConstraints constraints,
    ColorScheme colors,
  ) {
    final l10n = _localizations(context);
    return LimitedBox(
      maxWidth: _compactMaxWidth,
      maxHeight: _compactMaxHeight,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.center,
          minWidth: 0,
          maxWidth: constraints.hasBoundedWidth
              ? constraints.maxWidth
              : _compactMaxWidth,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(NfIcons.alert, size: 16, color: colors.error),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l10n.generalError,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colors.onSurface),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _full(
    BuildContext context,
    BoxConstraints constraints,
    ColorScheme colors,
  ) {
    final l10n = _localizations(context);
    final navigator = Navigator.maybeOf(context);

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(NfIcons.alert, size: 40, color: colors.error),
        const SizedBox(height: 12),
        Text(
          l10n.generalError,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _summary(),
          textAlign: TextAlign.center,
          maxLines: showDiagnostics ? 12 : 4,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            height: 1.3,
            color: colors.onSurfaceVariant,
          ),
        ),
        if (showDiagnostics) ...[
          const SizedBox(height: 8),
          Text(
            _stack(),
            maxLines: 8,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontFamily: 'monospace',
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (navigator != null && navigator.canPop())
              TextButton(
                onPressed: () => unawaited(navigator.maybePop()),
                child: Text(l10n.goBack),
              ),
            FilledButton.icon(
              autofocus: true,
              onPressed: () => unawaited(AppUtils.restartApp(context)),
              icon: const Icon(NfIcons.refresh),
              label: Text(l10n.restartApp),
            ),
          ],
        ),
      ],
    );

    final padded = Padding(padding: const EdgeInsets.all(24), child: column);

    // A bounded slot scrolls rather than overflows; an unbounded one must not
    // be handed to a scroll view at all. A slot with no width gives the text no
    // line length, and its longest line would make the panel as wide as it is.
    return LimitedBox(
      maxWidth: _fullMaxWidth,
      child: Center(
        child: constraints.hasBoundedHeight
            ? SingleChildScrollView(child: padded)
            : padded,
      ),
    );
  }

  /// What [describeErrorForDisplay] says of the error, or nothing when it
  /// cannot say anything: the title and Restart do not depend on it (1G-10's
  /// review).
  String _summary() {
    try {
      return describeErrorForDisplay(details);
    } catch (_) {
      return '';
    }
  }

  /// The stack of the error, redacted, or nothing when it cannot be read. That
  /// is reported, as an error of its own.
  String _stack() {
    try {
      return redactSecrets(
        displayableText(details.stack?.toString() ?? '', _stackCap),
      );
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'the error panel',
          context: ErrorDescription('while it read the stack of an error'),
        ),
      );
      return '';
    }
  }

  /// How much of a stack is worth redacting and showing: the same bound the
  /// summary has, so that redacting a stack on the UI thread stays cheap. The
  /// cut keeps surrogate pairs whole ([displayableText]).
  static const int _stackCap = 2000;

  /// What the panel shows when its build throws: the app's black. A box with no
  /// child is as small as its slot allows, so it covers a slot of a fixed size,
  /// the window's, and takes no room in one without.
  static const Widget _plainBox = ColoredBox(color: Color(0xFF000000));

  /// English when the failure happened above [Localizations]: an unlocalised
  /// panel beats a grey rectangle.
  AppLocalizations _localizations(BuildContext context) =>
      AppLocalizations.of(context) ?? englishTexts;
}
