import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfAlert,
        NfArtwork,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfIcons,
        showNfDialog,
        tvPx;
import 'package:skystream/common/links/open_link.dart';
import 'package:skystream/features/settings/domain/about_links.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Shows who makes the app, as an alert on every device: the photo, the name,
/// where to find them, and Close (plan 6A, Task 6A-10).
///
/// A link opens over the card ([openLink]), which stays. The focus starts on
/// Close. On a TV ↑ leads from there to the first link, ← and → walk the links,
/// and ↓ leads back.
///
/// The photo comes from the network and goes through the app's image cache. A
/// person's glyph stands in for one that can't be loaded.
Future<void> showDeveloperCard(BuildContext context) {
  final sizes = context.nf.sizes;
  return showNfDialog<void>(
    context,
    width: sizes.alertWidth,
    padding: sizes.alertPadding,
    builder: (_) => const _DeveloperCard(),
  );
}

class _DeveloperCard extends StatelessWidget {
  const _DeveloperCard();

  static const String _links = 'developer-links';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final tv = tokens.device == DeviceClass.tv;
    final photo = tv ? tvPx(144) : 100.0;
    final gap = tv ? spacing.tvControlGap : spacing.s8;
    Widget row(List<Widget> children) => Wrap(
      alignment: WrapAlignment.center,
      spacing: gap,
      runSpacing: gap,
      children: children,
    );
    Widget link(String part, String name, Uri address) => NfButton(
      label: name,
      stopId: '$_links.$part',
      onPressed: () => unawaited(openLink(context, address)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipOval(
          child: NfArtwork(
            url: AboutLinks.photo,
            kind: ArtworkKind.avatar,
            width: photo,
            height: photo,
            failedIcon: NfIcons.person,
          ),
        ),
        SizedBox(height: spacing.s16),
        // The dialog's name, which it would draw over the photo itself.
        Semantics(
          container: true,
          header: true,
          headingLevel: 1,
          namesRoute: true,
          child: Text(
            AboutLinks.developer,
            textAlign: TextAlign.center,
            style: tokens.typography.titleL.copyWith(
              color: tokens.colors.text1,
            ),
          ),
        ),
        SizedBox(height: spacing.s16),
        FocusGroup(
          id: _links,
          kind: FocusGroupKind.grid,
          entry: FocusEntry.first,
          order: 0,
          // In twos: four stand in a line, two and two, or one by one, and
          // never three and one.
          child: row([
            row([
              link('github', 'GitHub', AboutLinks.gitHub),
              link('linkedin', 'LinkedIn', AboutLinks.linkedIn),
            ]),
            row([
              link('discord', l10n.discord, AboutLinks.discord),
              link('telegram', l10n.telegram, AboutLinks.telegram),
            ]),
          ]),
        ),
        SizedBox(height: tv ? spacing.s16 : spacing.s24),
        NfButton(
          label: l10n.close,
          style: tv ? NfButtonStyle.tonal : NfButtonStyle.text,
          autofocus: true,
          stopId: 'developer.close',
          order: 1,
          onPressed: () => NfAlert.close(context),
        ),
      ],
    );
  }
}
