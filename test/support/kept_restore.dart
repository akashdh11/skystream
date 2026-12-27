import 'dart:typed_data' show Uint8List;

import 'package:sky_data/sky_data.dart' show PortableKind, Profile;
import 'package:skystream/common/profiles/last_restore.dart';

/// Keeps a restore of everything, as if a backup had just been taken in: there is
/// something to undo. Whoever calls it ends with `LastRestore.forget`.
void keepRestore() => LastRestore.keep(
  LastRestore(
    packed: Uint8List(0),
    kinds: const {...PortableKind.values},
    profiles: const {Profile.firstId},
    leavesSecrets: false,
  ),
);
