import 'dart:math' as math;

import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart' show Material, MaterialType;
import 'package:nightfall/nightfall.dart' show FormFactor, NfContext;
import 'package:skystream/features/player/player.dart'
    show
        sideCarLookFrom,
        subtitleFontSize,
        subtitleFrameHeight,
        subtitleOutlineWidth,
        subtitleWeight;
import 'package:skystream/features/settings/settings.dart'
    show subtitleSettingsShown;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// One line of subtitles on a picture, as the player will draw it on this
/// screen: in its size, and with the settings as they are being set
/// (Ruling 6B-R7).
///
/// Nothing is shrunk to fit. The strip is as high as a line of the largest size
/// needs, and a line too wide for it is cut at both ends. It is drawn as
/// `PlayerSubtitles` draws a line of a subtitle file, and a test compares
/// the two, so that neither drifts from the other.
class SubtitlePreview extends ConsumerWidget {
  /// The strip, as wide as it may be.
  const SubtitlePreview({super.key});

  /// The strip's share of the window's shorter side: a line of size 80 with its
  /// box and the room over it, and nothing more.
  static const double _share = 0.22;

  /// Its least height. Small windows draw small subtitles.
  static const double _least = 120;

  /// The room under a line at the bottom, as a share of the strip.
  static const double _margin = 0.08;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = FormFactor.of(context).windowSize;
    final l10n = AppLocalizations.of(context)!;
    final text = l10n.subtitlePreviewSample;
    final settings = subtitleSettingsShown(ref.watch);

    final height = math.max(_least, subtitleFrameHeight(window) * _share);
    final size = subtitleFontSize(settings, window);
    final look = sideCarLookFrom(settings);
    final outline = subtitleOutlineWidth(settings.subtitleOutline);
    final base = TextStyle(
      fontSize: size,
      fontFamily: look.fontFamily,
      fontWeight: subtitleWeight(settings),
      height: _lineHeight,
    );
    // The style is the span's, as the player has it: the system's Bold Text
    // puts its own weight over a Text's.
    Widget drawn(TextStyle paint) => Text.rich(
      TextSpan(text: text, style: base.merge(paint)),
      textAlign: TextAlign.center,
      textDirection: Bidi.detectRtlDirectionality(text)
          ? TextDirection.rtl
          : TextDirection.ltr,
      // Its size is what is being set. The system's text size has no part in
      // it.
      textScaler: TextScaler.noScaling,
      softWrap: false,
    );
    final line = Padding(
      padding: EdgeInsets.only(top: size * _over),
      child: DecoratedBox(
        decoration: BoxDecoration(color: look.backgroundColor),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: size * 0.3,
            vertical: size * _inBox,
          ),
          child: Stack(
            children: [
              // A Text can't outline its glyphs, so the outline is a stroked
              // copy underneath.
              if (outline > 0)
                drawn(
                  TextStyle(
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = outline
                      ..strokeJoin = StrokeJoin.round
                      ..color = look.outlineColor,
                  ),
                ),
              drawn(TextStyle(color: look.color)),
            ],
          ),
        ),
      ),
    );

    // How high it stands, a share of the strip as it will be of the picture,
    // and never so high that its top is cut.
    final free = math.max<double>(
      0,
      height - size * (_lineHeight + 2 * _inBox + _over),
    );
    final bottom = math.min(
      free,
      height * (_margin + settings.subtitleRaise.clamp(0.0, 0.5)),
    );

    return Semantics(
      container: true,
      image: true,
      // What it is. What the line says has no meaning.
      label: l10n.settingsSubtitlesPreview,
      child: ExcludeSemantics(
        // The rows scroll under it and don't draw it again.
        child: RepaintBoundary(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(context.nf.radii.card),
            child: SizedBox(
              height: height,
              // What the player's text starts from: a Material of the app,
              // whose theme gives the letters of "Default".
              child: Material(
                type: MaterialType.transparency,
                child: DecoratedBox(
                  decoration: const BoxDecoration(gradient: _sky),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(gradient: _ground),
                    child: Padding(
                      padding: EdgeInsets.only(bottom: bottom),
                      child: OverflowBox(
                        alignment: Alignment.bottomCenter,
                        minWidth: 0,
                        maxWidth: double.infinity,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        fit: OverflowBoxFit.max,
                        child: line,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What `PlayerSubtitles` gives a line, in shares of its font size: its
  /// height, the room over it, and the room over and under the text in its box.
  static const double _lineHeight = 1.2;
  static const double _over = 0.15;
  static const double _inBox = 0.05;

  /// The picture, painted: a bright sky at dusk over dark ground, so that light
  /// letters, dark ones, an outline and a box can all be told apart from it.
  static const _sky = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF33476B), Color(0xFF8A6F7C), Color(0xFFC79A7B)],
    stops: [0, 0.6, 1],
  );
  static const _ground = LinearGradient(
    begin: Alignment(0, 0.1),
    end: Alignment.bottomCenter,
    colors: [Color(0x00141A24), Color(0xD9141A24)],
  );
}
