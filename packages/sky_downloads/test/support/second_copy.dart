// A second copy of the app, as far as the engine's folder is concerned: it
// takes the folder that it is given and says what it got. Then it keeps it
// until its input ends.

import 'dart:io';

import 'package:sky_downloads/sky_downloads.dart';

Future<void> main(List<String> arguments) async {
  final folder = EngineFolder(const RealDisk(), arguments.single);
  stdout.writeln((await folder.take()).name);
  await stdout.flush();
  await stdin.drain<void>();
  await folder.letGo();
}
