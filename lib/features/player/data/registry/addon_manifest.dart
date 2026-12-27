/// v2's `ManagedAddon` (plan 2I, Task 2I-5; Rulings 2I-3 and 2I-6): the
/// runtime's `StremioAddon`, under v2's name, with v2's `displayName`.
library;

import 'package:sky_extensions/sky_extensions.dart' show StremioAddon;

/// An add-on the person installed, from its row, or a built-in: the
/// runtime's [StremioAddon], under v2's name. Its `manifestUrl` is the
/// normalised address an add-on's item names (`MultimediaItem.addonUrl`).
typedef ManagedAddon = StremioAddon;

/// v2's name for an add-on's name.
extension ManagedAddonName on StremioAddon {
  /// [StremioAddon.name]: the manifest's, else the address's host, else
  /// `Add-on`.
  String get displayName => name;
}
