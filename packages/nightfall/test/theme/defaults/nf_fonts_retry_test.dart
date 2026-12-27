import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/theme/nf_fonts.dart';

import 'asset_channel.dart';

/// A first `loadNfFonts` that fails, at keys the bundle has no asset for, is
/// not kept: the next call loads, and the licence it registers is read from
/// that call's key, not the failed one's (1C-2 review; 1C Ruling 163). It has
/// an isolate of its own, where nothing has loaded.
void main() {
  final channel = AssetChannel();
  setUpAll(channel.install);

  test('a first load that fails is not kept: the next call loads, and registers the licence at its own key', () async {
    await expectLater(
      loadNfFonts(assetPrefix: 'elsewhere/'),
      throwsA(isA<Object>()),
    );
    expect(advanceOfH(), isNot(closeTo(736, 0.5)));
    channel.asked.clear();
    await loadNfFonts();
    expect(advanceOfH(), closeTo(736, 0.5));
    // And it is kept now: a later call loads nothing more.
    final before = channel.asked.length;
    await loadNfFonts();
    expect(channel.asked, hasLength(before));
    // The licence page lists the family once, read from the retry's key.
    final entries = await LicenseRegistry.licenses.toList();
    final ours = entries.where((e) => e.packages.contains(NfFonts.family));
    expect(ours, hasLength(1));
    expect(
      ours.single.paragraphs.map((p) => p.text).join('\n'),
      contains('SIL OPEN FONT LICENSE Version 1.1'),
    );
    expect(channel.asked, contains('${nightfallPrefix}fonts/OFL.txt'));
    expect(channel.asked, isNot(contains('elsewhere/fonts/OFL.txt')));
  });
}
