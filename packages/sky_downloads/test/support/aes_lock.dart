import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'package:sky_downloads/testing.dart' show SmallLock;

/// AES-128 as a site locks its parts, with [key]. Somebody else's code does it:
/// the engine's own only unlocks, and is to be checked by another hand.
SmallLock aesLock(Uint8List key) => (
  key: key,
  close: (part, start) =>
      (PaddedBlockCipher('AES/CBC/PKCS7')..init(
            true,
            PaddedBlockCipherParameters(
              ParametersWithIV(KeyParameter(key), start),
              null,
            ),
          ))
          .process(part),
);
