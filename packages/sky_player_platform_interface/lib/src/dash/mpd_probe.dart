import 'package:meta/meta.dart';
import 'package:xml/xml.dart' show XmlException;
import 'package:xml/xml_events.dart';

import '../value_type.dart';

/// What delivery needs to know about a DASH manifest.
@immutable
final class MpdSummary with ValueType {
  const MpdSummary({
    required this.isLive,
    required this.periodCount,
    required this.defaultKids,
  });

  final bool isLive;
  final int periodCount;

  /// The key IDs the tracks are encrypted with, in lowercase hex without
  /// dashes. Empty when nothing is encrypted, or the manifest does not say.
  final Set<String> defaultKids;

  @override
  List<Object?> get fields => [isLive, periodCount, defaultKids];
}

/// Reads the few facts about a DASH manifest that decide how it is played.
///
/// Elements and attributes are matched by their local names, so a manifest may
/// use any namespace prefix. It goes through the text once and builds no
/// document: a live manifest can have megabytes, and a TV little memory.
abstract final class MpdProbe {
  /// Throws a [FormatException] when [xml] is not an MPD.
  static MpdSummary parse(String xml) {
    bool? isLive;
    var periods = 0;
    final kids = <String>{};
    try {
      final elements = parseEvents(
        xml,
        validateNesting: true,
        validateDocument: true,
      ).whereType<XmlStartElementEvent>();
      for (final element in elements) {
        if (isLive == null) {
          if (element.localName != 'MPD') break;
          isLive = _attribute(element, 'type') == 'dynamic';
        }
        switch (element.localName) {
          case 'Period':
            periods++;
          case 'ContentProtection':
            kids.addAll(_kids(_attribute(element, 'default_KID') ?? ''));
        }
      }
    } on XmlException catch (error) {
      throw FormatException('Not an MPD: ${error.message}');
    }
    if (isLive == null) throw const FormatException('Not an MPD');
    return MpdSummary(isLive: isLive, periodCount: periods, defaultKids: kids);
  }

  /// The key IDs in one attribute, which may hold several. An ID of zeros names
  /// no key.
  static Iterable<String> _kids(String attribute) => attribute
      .split(_whitespace)
      .map((kid) => kid.replaceAll('-', '').toLowerCase())
      .where((kid) => kid.contains(_notZero));

  static final _whitespace = RegExp(r'\s+');
  static final _notZero = RegExp('[1-9a-f]');

  static String? _attribute(XmlStartElementEvent element, String name) {
    for (final attribute in element.attributes) {
      if (attribute.localName == name) return attribute.value;
    }
    return null;
  }
}
