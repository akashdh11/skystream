// Writes licenses/third_party.txt anew. Run it from the repository's root after
// a library of CloudStream's engine or a Go module has changed:
//
//     dart run tool/third_party_licences.dart
import 'dart:io';

import 'src/third_party_licences.dart';

void main() => ThirdPartyLicences(Directory.current).write();
