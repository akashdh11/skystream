import 'package:flutter/painting.dart' show FontWeight, TextSpan, TextStyle;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Padding,
        Semantics,
        StatelessWidget,
        Text,
        Widget,
        Wrap,
        WrapAlignment,
        WrapCrossAlignment;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut;
import '../../tokens/nf_units.dart' show tvPx;

/// The caption over a group of settings rows (KC-SETTINGS; plan 6A §4): a few
/// words in the person's accent, in the label style.
///
/// It is an item of the page's list like the rows under it, and draws the space
/// between itself and them, `NfSizes.rowCaptionPadding`. The space over it,
/// `NfSizes.groupsApart`, is the page's.
///
/// A screen reader hears it as a heading, so a person can go from group to
/// group. It is no focus stop. It wraps, and is never cut. The kit holds no
/// texts, so its [text] is a parameter.
///
/// On a TV it also names the page: a page has no header there. A page opened
/// from another shows the way to it, "App Data & Developer › Developer
/// options", with the [parents] in text-3 and its own name in the accent. The
/// arrows point on, in right-to-left text too.
///
/// At the end of the line there is room for a few quiet words, [aside], such as
/// when the things under it were asked for last. They go under the caption where
/// both have no room beside each other, and are no part of the heading.
class NfRowCaption extends StatelessWidget {
  /// A caption that says [text], after the names of its [parents] if it has
  /// any, and [aside] at its end.
  const NfRowCaption(
    this.text, {
    super.key,
    this.parents = const [],
    this.aside,
  });

  /// What the group under it is about, or the name of the page.
  final String text;

  /// The pages that lead to the one it names, outermost first.
  final List<String> parents;

  /// What is said at the end of the line, or null for nothing.
  final String? aside;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final label = tokens.typography.label.copyWith(color: tokens.colors.accent);
    // A TV's board sets it in a line of 28 px for its 22.
    final style = tokens.device == DeviceClass.tv
        ? label.copyWith(height: tvPx(28) / tvPx(22))
        : label;
    final heading = Semantics(
      container: true,
      // A heading twice over: Linux reads the flag, and Android and iOS the
      // level alone, which is the one under a page's title. On macOS and
      // Windows this Flutter gives no heading, whatever is set here.
      header: true,
      headingLevel: 2,
      child: Text.rich(
        TextSpan(
          children: [
            for (final parent in parents)
              TextSpan(
                // Flutter mirrors the arrow in a right-to-left line.
                text: '$parent › ',
                style: TextStyle(color: tokens.colors.text3),
              ),
            TextSpan(text: text),
          ],
        ),
        style: style,
        strutStyle: lineStrut(style),
      ),
    );
    final aside = this.aside;
    final quiet = style.copyWith(
      color: tokens.colors.text2,
      fontWeight: FontWeight.w400,
    );
    return Padding(
      padding: tokens.sizes.rowCaptionPadding,
      child: aside == null
          ? heading
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: tokens.spacing.s16,
              children: [
                heading,
                Text(aside, style: quiet, strutStyle: lineStrut(quiet)),
              ],
            ),
    );
  }
}
