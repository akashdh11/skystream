/// A Stremio add-on's ref (plan 2J-5, Ruling 2J-1): how a `StremioTitle` and
/// a search section name the add-on, in place of its address, which can hold
/// the person's key (Review Focus 5).
library;

import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:sky_core/sky_core.dart' show ExtensionId;

/// [addon]'s ref: the first 16 hex characters, lowercase, of the SHA-256 of
/// its key's UTF-8 bytes (`ExtensionId.key`, `stremio:<manifest address>`).
///
/// One add-on always gives the same ref, so a title page matches it against
/// the enabled add-ons' refs. A ref tells nothing of the address.
String stremioAddonRef(ExtensionId addon) =>
    sha256.convert(utf8.encode(addon.key)).toString().substring(0, 16);
