import 'package:flutter/widgets.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfStateLayer, NfStates;

/// The cache of `NfStateLayer.property` lives for the life of the app, keyed by
/// the content colour and the alphas, so it stays small only while the colours
/// are the kit's own. It asserts that it stays under 32 (1C-7 review).
///
/// The cache is static, and this test fills it: it has a file, and so an
/// isolate, of its own.
void main() {
  test('the cache of properties stays under 32: the 32nd pair asserts, as a colour made anew on every build would grow it', () {
    const alphas = NfStates();
    // The kit's handful of content colours, and then some, fit.
    for (var i = 0; i < 31; i++) {
      NfStateLayer.property(content: Color(0xFF000000 + i), alphas: alphas);
    }
    // An equal colour is the same key, and adds nothing.
    expect(
      () => NfStateLayer.property(
        content: const Color(0xFF000000),
        alphas: alphas,
      ),
      returnsNormally,
    );
    expect(
      () => NfStateLayer.property(
        content: const Color(0xFF0000FF),
        alphas: alphas,
      ),
      throwsAssertionError,
    );
  });
}
