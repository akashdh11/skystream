import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  test('the stack is half the worker thread stack: 512 KiB on 64-bit, 256 KiB on 32-bit', () {
    expect(JsStackPolicy.maxStackBytes(wordSize: 8), 524288);
    expect(JsStackPolicy.maxStackBytes(wordSize: 4), 262144);
  });

  test('the default word size is the running platform\'s', () {
    expect(
      JsStackPolicy.maxStackBytes(),
      JsStackPolicy.maxStackBytes(wordSize: sizeOf<IntPtr>()),
    );
  });
}
