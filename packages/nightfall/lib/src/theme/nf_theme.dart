import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../adaptive/adaptive_types.dart' show DeviceClass;
import '../tokens/nf_colors.dart' show NfColors;
import '../tokens/nf_tokens.dart' show NfTokens;
import '../tokens/nf_type.dart' show NfType;
import 'nf_fonts.dart' show NfFonts;
import 'nf_page_transitions.dart' show NfPageTransitionsBuilder;

/// Nightfall's theme: one dark `ThemeData` per device class, built from the
/// tokens (System-Foundations). There is no light theme.
///
/// [build] installs [NfTokens] and each of its eight parts as theme
/// extensions, so `context.nf` and `Theme.of(context).extension<NfColors>()`
/// both answer. Material's own widgets read the colour scheme, the text theme
/// and the component themes, which come from the same tokens.
///
/// The theme names Instrument Sans but loads nothing: in the app the engine
/// registers the family from the font manifest before Dart runs, and the app
/// lists its licence with [NfFonts.registerLicence]; tests load it with
/// `loadNfFonts`.
abstract final class NfTheme {
  // `ThemeData` takes the platform when it is built, so a theme belongs to one
  // platform as well as one device. Tests change the platform.
  static final Map<(DeviceClass, TargetPlatform), ThemeData> _cache = {};

  /// The theme of [device] on the current platform.
  ///
  /// The same object comes back for the same device and platform, so a widget
  /// tree whose device has not changed never gets a new theme.
  static ThemeData build({required DeviceClass device}) =>
      _cache[(device, defaultTargetPlatform)] ??= _build(
        NfTokens.forDevice(device),
      );

  static ThemeData _build(NfTokens tokens) {
    final c = tokens.colors, states = tokens.states, ty = tokens.typography;
    final tv = tokens.device == DeviceClass.tv;
    final fieldRadius = BorderRadius.all(Radius.circular(tokens.radii.card));
    OutlineInputBorder field(Color color, double width) => OutlineInputBorder(
      borderRadius: fieldRadius,
      borderSide: BorderSide(color: color, width: width),
    );
    return ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      colorScheme: _colorScheme(c),
      scaffoldBackgroundColor: c.base,
      extensions: [
        tokens,
        c,
        states,
        tokens.spacing,
        tokens.radii,
        ty,
        tokens.elevation,
        tokens.motion,
        tokens.sizes,
      ],
      // Every text style Material draws is Instrument Sans; the roles the
      // boards define are the type ramp's.
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      textTheme: _textTheme(ty),
      // The state layers (IX-03, IX-06): the text colour at the hover, focus
      // and pressed alphas. The ripple is InkRipple, which needs no shader,
      // and a TV, which shows focus by fill and scale, has none (spec §6).
      hoverColor: c.text1.withValues(alpha: states.hover),
      focusColor: c.text1.withValues(alpha: states.focus),
      highlightColor: c.text1.withValues(alpha: states.pressed),
      splashColor: c.text1.withValues(alpha: states.pressed),
      splashFactory: tv ? NoSplash.splashFactory : InkRipple.splashFactory,
      // The 48 dp touch target applies off TV only.
      materialTapTargetSize: tv
          ? MaterialTapTargetSize.shrinkWrap
          : MaterialTapTargetSize.padded,
      // One design, sized by the tokens: the platform default would make
      // macOS, Windows and Linux compact, so a part Material builds would be
      // smaller there than on Android (1C Ruling 44).
      visualDensity: VisualDensity.standard,
      // iOS and macOS keep their native transition and its swipe-back.
      // Everywhere else pages fade, and Android phones and tablets add
      // predictive back during a back gesture.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          TargetPlatform.android: NfPageTransitionsBuilder(
            predictiveBack:
                tokens.device == DeviceClass.phone ||
                tokens.device == DeviceClass.tablet,
          ),
          TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: const CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: const NfPageTransitionsBuilder(),
          TargetPlatform.linux: const NfPageTransitionsBuilder(),
          TargetPlatform.fuchsia: const NfPageTransitionsBuilder(),
        },
      ),
      // Sheets and dialogs are solid #101010 with no Material elevation; the
      // kit's surfaces cast the shadows of NfElevation.
      dialogTheme: DialogThemeData(backgroundColor: c.sheet, elevation: 0),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.sheet,
        elevation: 0,
      ),
      // A field (KC-FIELDS, IX-25): surface-2 at the card radius, the hairline
      // at rest (`NfSizes.hairline`), 2 dp text-1 with focus and 2 dp
      // danger-text on error.
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: c.surface2,
        border: field(c.hairline, tokens.sizes.hairline),
        enabledBorder: field(c.hairline, tokens.sizes.hairline),
        focusedBorder: field(c.text1, 2),
        errorBorder: field(c.dangerText, 2),
        focusedErrorBorder: field(c.dangerText, 2),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.trackSurface,
        circularTrackColor: c.trackSurface,
      ),
      // Appendix A §2 (IX-22): a tooltip shows 500 ms into a hover, leaves
      // 100 ms after the pointer, and stays 1.5 s after a long press is let
      // go. A TV shows none.
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.surface4,
          border: Border.fromBorderSide(
            BorderSide(color: c.hairline, width: tokens.sizes.hairline),
          ),
          borderRadius: const BorderRadius.all(Radius.circular(8)),
        ),
        textStyle: ty.label.copyWith(color: c.text1),
        waitDuration: const Duration(milliseconds: 500),
        exitDuration: const Duration(milliseconds: 100),
        showDuration: const Duration(milliseconds: 1500),
        triggerMode: tv ? TooltipTriggerMode.manual : null,
      ),
    );
  }

  // Material's colour roles on the Nightfall colours. The accent is the
  // primary; screens are base; the surface containers climb the surface
  // ladder; nothing tints a surface.
  static ColorScheme _colorScheme(NfColors c) => ColorScheme(
    brightness: Brightness.dark,
    primary: c.accent,
    onPrimary: c.onWhite1,
    secondary: c.accent,
    onSecondary: c.onWhite1,
    secondaryContainer: c.surface4,
    onSecondaryContainer: c.text1,
    error: c.danger,
    onError: c.liveText,
    errorContainer: c.dangerTonal,
    onErrorContainer: c.dangerText,
    surface: c.base,
    onSurface: c.text1,
    onSurfaceVariant: c.text2,
    surfaceContainerLowest: c.base,
    surfaceContainerLow: c.surface1,
    surfaceContainer: c.surface2,
    surfaceContainerHigh: c.surface3,
    surfaceContainerHighest: c.surface4,
    outline: c.outline,
    outlineVariant: c.hairline,
    inverseSurface: c.text1,
    onInverseSurface: c.onWhite1,
    surfaceTint: Colors.transparent,
  );

  // The roles the boards define, as Material's text slots, unchanged. Each
  // style sets its own tracking and leading, so none takes Material's Roboto
  // geometry when `Theme.of` localizes the theme (0.5 on bodyLarge).
  // bodyMedium is Material's default text (its DefaultTextStyle, SnackBar and
  // dialog content, ListTile subtitles), so it is body 400; the 600 label is
  // labelMedium (1C Ruling 43).
  static TextTheme _textTheme(NfType ty) => TextTheme(
    displayLarge: ty.display,
    titleLarge: ty.titleL,
    titleMedium: ty.titleM,
    bodyLarge: ty.body,
    bodyMedium: ty.body,
    bodySmall: ty.caption,
    labelLarge: ty.buttonM,
    labelMedium: ty.label,
  );
}
