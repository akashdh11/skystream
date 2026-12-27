/// v2's `kAddonItemSource` (plan 2I, Task 2I-5; Ruling 2I-3): the marker on
/// an item an add-on described, which is the runtime's own.
library;

import 'package:sky_extensions/sky_extensions.dart' show kStremioItemSource;

/// `MultimediaItem.source` for anything an add-on described: the runtime's
/// [kStremioItemSource], `'addon'`, as v2's was. 2J's title service stamps
/// it, and the player tells an add-on's item by it.
const String kAddonItemSource = kStremioItemSource;
