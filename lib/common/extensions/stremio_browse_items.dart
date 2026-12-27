import 'package:sky_core/sky_core.dart' show StremioTitle;
import 'package:sky_extensions/sky_extensions.dart' show StremioMetaPreview;
import 'package:skystream/common/browse/browse_item.dart';

/// [preview], an entry of a catalog of the add-on [addonRef] names
/// (`stremioAddonRef`), as a card shows it: for Search, Explore's rows and a
/// catalog's grid alike.
///
/// - **Its art:** a blank address is none. Its picture is a landscape one only
///   when the add-on says `landscape`; `square`, and nothing said, are
///   posters, as the protocol has it.
/// - **Its years** are what the add-on wrote as its release info, or else as
///   its year, while that is a range (`2021–2024`, `2024–`).
/// - **Its type** is what the title is, as far as a preview says
///   ([StremioMetaPreview.contentType]): a livestream for `tv` and `channel`,
///   and none for a type nobody knows. Its target keeps the type as sent, which
///   is what the add-on answers to.
BrowseItem stremioBrowseItemOf(
  StremioMetaPreview preview, {
  required String addonRef,
}) => BrowseItem(
  title: preview.name,
  target: StremioTitle(
    preview.type,
    preview.id,
    addonRef: addonRef,
    name: preview.name,
  ),
  posterUrl: _addressOf(preview.poster),
  backdropUrl: _addressOf(preview.background),
  logoUrl: _addressOf(preview.logo),
  type: preview.contentType,
  year: preview.year,
  years: _rangeOf(preview.releaseInfo) ?? _rangeOf(preview.yearText),
  landscape: preview.posterShape?.trim().toLowerCase() == 'landscape',
);

/// [address], or null when it is missing or blank.
String? _addressOf(String? address) =>
    address == null || address.trim().isEmpty ? null : address;

/// A year, a dash, and another year or none.
final _range = RegExp(r'^\d{4}\s*[-–—]\s*(\d{4})?$');

/// [text], trimmed, when it is a range of years, else null.
String? _rangeOf(String? text) {
  final trimmed = text?.trim();
  return trimmed != null && _range.hasMatch(trimmed) ? trimmed : null;
}
