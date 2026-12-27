import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

// What the tests of `NfMediaRow` share: its parts by their keys, the rows of
// CARD-13, and the page they lie in.

/// What stands in for the app's artwork.
const Widget rowArt = ColoredBox(color: Color(0xFF335577));

/// The parts of the row [row], or of the one row on the page.
Finder part(String key, [Finder? row]) => row == null
    ? find.byKey(ValueKey(key))
    : find.descendant(of: row, matching: find.byKey(ValueKey(key)));

/// The box a row fills: its padding included, without the gap to the next.
Finder rowBox([Finder? row]) => part('nf.row', row);
Finder rowArtBox([Finder? row]) => part('nf.art', row);
Finder rowLines([Finder? row]) => part('nf.lines', row);
Finder rowSlot([Finder? row]) => part('nf.progress', row);

const NfMediaRowStatus done = NfMediaRowStatus(
  icon: NfIcons.check,
  text: 'Completed',
  tone: NfMediaRowTone.success,
  detail: '1.9 GB',
);
const NfMediaRowStatus failed = NfMediaRowStatus(
  icon: NfIcons.alert,
  text: 'Failed',
  tone: NfMediaRowTone.danger,
);
const NfMediaRowStatus running = NfMediaRowStatus(
  icon: NfIcons.download,
  text: 'Downloading',
);

NfMediaRowAction playAction([VoidCallback? onPressed]) => NfMediaRowAction(
  id: 'play',
  order: 10,
  icon: NfIcons.play,
  label: 'Play',
  onPressed: onPressed ?? () {},
);
NfMediaRowAction retryAction([VoidCallback? onPressed]) => NfMediaRowAction(
  id: 'retry',
  order: 10,
  icon: NfIcons.refresh,
  label: 'Retry',
  showLabel: true,
  onPressed: onPressed ?? () {},
);
NfMediaRowAction moreAction([VoidCallback? onPressed]) => NfMediaRowAction(
  id: 'more',
  order: 20,
  icon: NfIcons.more,
  label: 'More options',
  onPressed: onPressed ?? () {},
);
NfMediaRowAction deleteAction([VoidCallback? onPressed]) => NfMediaRowAction(
  id: 'delete',
  order: 20,
  icon: NfIcons.trash,
  label: 'Delete',
  danger: true,
  onPressed: onPressed ?? () {},
);

/// How wide a list of rows is on [preset]: the page inside its gutters, and
/// the rows' own padding past them at each side.
double rowWidth(FormFactorPreset preset) {
  final tokens = NfTokens.forDevice(preset.device);
  return preset.logicalSize.width -
      2 * (tokens.spacing.gutter - tokens.sizes.mediaRowPadding);
}

/// [rows] one under the other from the top, as wide as on [preset]'s page.
Widget rowPage(FormFactorPreset preset, List<Widget> rows) => Align(
  alignment: Alignment.topCenter,
  child: SizedBox(
    width: rowWidth(preset),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    ),
  ),
);
