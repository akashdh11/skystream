import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Material;
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/presentation/library_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Library over another page of the app, a title's: alone in every window, with
/// a Back of its own off a TV.
///
/// The Library tab may be open below, and stays as it was left: the tab that is
/// chosen here and the downloads that are ticked here are this page's own. What
/// is in Library is the same in both.
class LibraryOverPage extends StatelessWidget {
  /// Library, which opens on [tab], or on the first tab that has something for
  /// null.
  const LibraryOverPage({super.key, required this.tab});

  /// The tab it opens on. What the person chooses afterwards stays.
  final LibraryTab? tab;

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      libraryTabProvider.overrideWithBuild((_, _) => tab),
      downloadsSelectionProvider.overrideWith(DownloadsSelection.new),
    ],
    child: Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: AppLocalizations.of(context)!.library,
      child: Material(
        color: context.nf.colors.base,
        child: Padding(
          // The view's padding, not the media's (1E Ruling 31). Library keeps the
          // other sides clear by itself.
          padding: EdgeInsets.only(top: MediaQuery.viewPaddingOf(context).top),
          child: LibraryScreen(
            onBack: () => unawaited(Navigator.of(context).maybePop()),
          ),
        ),
      ),
    ),
  );
}
