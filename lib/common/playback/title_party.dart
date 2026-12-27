/// The way from a title's page into a watch party, for the page's menu.
library;

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:skystream/common/browse/shared_title.dart';

part 'title_party.g.dart';

/// `lib/app` gives the one there is. Without one no page offers a party.
@Riverpod(keepAlive: true)
TitleParty? titleParty(Ref ref) => null;

abstract interface class TitleParty {
  /// Whether a party runs now: [open] shows that one then.
  bool get isOn;

  /// Begins one that watches [title], and shows who comes. [launch] opens it in the
  /// player, where that is known without a pick by hand. No title is needed for the
  /// party that runs.
  Future<void> open(
    BuildContext context, {
    SharedTitle? title,
    PlayerLaunch? launch,
  });
}
