import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/l10n/own_direction.dart';

/// What stands over an extension's detail: its tile, what it is [called], its
/// [version] and [badges], [under] them where it comes from, and the way out.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.called,
    required this.monogram,
    this.picture,
    this.version,
    this.badges = const [],
    this.under,
    required this.closeLabel,
    required this.closeStop,
  });

  final String called;
  final String monogram;
  final Widget? picture;
  final String? version;
  final List<Widget> badges;
  final String? under;
  final String closeLabel;
  final String closeStop;

  @override
  Widget build(BuildContext context) {
    final NfTokens(:colors, :spacing, :typography, :device) = context.nf;
    final quiet = typography.label.copyWith(
      fontWeight: FontWeight.w400,
      color: colors.text2,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: spacing.s12,
      children: [
        NfExtensionTile(picture: picture, monogram: monogram),
        Expanded(
          // A name alone stands in the middle of the tile.
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: NfExtensionTile.sideOf(device),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: spacing.s4,
              children: [
                Wrap(
                  spacing: spacing.s8,
                  runSpacing: spacing.s4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      headingLevel: 1,
                      namesRoute: true,
                      child: Text(
                        called,
                        style: typography.titleM.copyWith(color: colors.text1),
                      ),
                    ),
                    if (version case final version?)
                      Text(version, style: quiet),
                    ...badges,
                  ],
                ),
                if (under case final under?) Text(under, style: quiet),
              ],
            ),
          ),
        ),
        NfIconButton(
          icon: NfIcons.close,
          tooltip: closeLabel,
          onPressed: () => Navigator.of(context).pop(),
          stopId: closeStop,
          order: 0,
        ),
      ],
    );
  }
}

/// How a [DetailState] looks.
enum DetailTone { quiet, good, waiting, locked, wrong }

/// How it stands with an extension, and why, over its buttons. With [isNews] a
/// screen reader says it by itself.
class DetailState extends StatelessWidget {
  const DetailState({
    super.key,
    required this.title,
    this.more,
    required this.tone,
    required this.isNews,
  });

  final String title;
  final String? more;
  final DetailTone tone;
  final bool isNews;

  @override
  Widget build(BuildContext context) {
    final NfTokens(:colors, :spacing, :radii, :typography) = context.nf;
    final (icon, color, fill) = switch (tone) {
      DetailTone.wrong => (
        NfIcons.alert,
        colors.dangerText,
        colors.dangerTonal,
      ),
      DetailTone.waiting => (NfIcons.shieldCheck, colors.skip, colors.surface3),
      DetailTone.locked => (NfIcons.key, colors.skip, colors.surface3),
      DetailTone.good => (NfIcons.check, colors.success, colors.surface3),
      DetailTone.quiet => (NfIcons.info, colors.text2, colors.surface3),
    };
    final style = typography.label.copyWith(color: colors.text1);
    final line = MediaQuery.textScalerOf(context)
        .scale(style.fontSize! * (style.height ?? 1));
    return Semantics(
      container: true,
      liveRegion: isNews,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(radii.popover),
        ),
        child: Padding(
          padding: EdgeInsets.all(spacing.s12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: spacing.s12,
            children: [
              SizedBox(
                height: line,
                child: Icon(icon, size: 20, color: color),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing.s4,
                  children: [
                    Text(title, style: style),
                    if (more case final more?)
                      Text(
                        more,
                        style: style.copyWith(
                          fontWeight: FontWeight.w400,
                          color: colors.text2,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A stranger's own words about an extension, each line in its own direction.
class DetailWords extends StatelessWidget {
  const DetailWords(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final NfTokens(:colors, :typography) = context.nf;
    return Text(
      linesInOwnDirection(context, text),
      style: typography.body.copyWith(color: colors.text2),
    );
  }
}
