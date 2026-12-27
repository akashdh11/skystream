// Plan 3E (Ruling 3E-36, M4; Ruling 3E-47(b)): the one rule that takes a
// section name's leading U+FEFF off, which Home's View all, Home's sources
// and SkyStream's worker share, here in sky_core, which the app and
// sky_extensions both use.
import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

/// The byte-order mark, U+FEFF.
const _mark = '\u{FEFF}';

void main() {
  test('sectionNameOf takes off every leading U+FEFF: one mark, several, '
      'none, and a name of marks alone', () {
    expect(sectionNameOf('${_mark}Popular'), 'Popular');
    expect(sectionNameOf('$_mark$_mark${_mark}Popular'), 'Popular');
    expect(sectionNameOf('Popular'), 'Popular');
    expect(sectionNameOf('$_mark$_mark'), '');
    expect(sectionNameOf(''), '');
    // A mark that doesn't lead stays, as the name holds it.
    expect(sectionNameOf('Pop${_mark}ular$_mark'), 'Pop${_mark}ular$_mark');
    expect(
      sectionNameOf('$_mark Popular'),
      ' Popular',
      reason: 'only the marks: a space is the name',
    );
  });
}
