import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _tools = 'tool/libmpv';
const _framework = 'darwin/sky_player_darwin/Frameworks/SkyMpv.xcframework';
const _sums = '$_tools/SHA256SUMS';

/// What differs between [package] and the sums that `build.sh` wrote there: each
/// file that is missing, changed or in no line of them.
Future<Set<String>> _differences(String package) async {
  final wanted = {
    for (final line in await File('$package/$_sums').readAsLines())
      line.substring(66): line.substring(0, 64),
  };
  // The framework for the Mac has links in it, and what they lead to is there by
  // its own name.
  final there = {
    for (final folder in [_framework, _tools])
      if (Directory('$package/$folder') case final it when it.existsSync())
        for (final file in it.listSync(recursive: true, followLinks: false))
          if (file is File && !file.path.endsWith('/.DS_Store'))
            file.path.substring(package.length + 1),
  }..remove(_sums);
  final files = there.intersection(wanted.keys.toSet()).toList();
  final sums = <String, String>{};
  if (files.isNotEmpty) {
    final run = await Process.run('shasum', [
      '-a',
      '256',
      ...files,
    ], workingDirectory: package);
    expect(run.exitCode, 0, reason: '${run.stderr}');
    for (final line in const LineSplitter().convert('${run.stdout}')) {
      sums[line.substring(66)] = line.substring(0, 64);
    }
  }
  return {
    for (final it in wanted.keys.toSet().difference(there)) 'missing: $it',
    for (final it in files)
      if (sums[it] != wanted[it]) 'changed: $it',
    for (final it in there.difference(wanted.keys.toSet())) 'added: $it',
  };
}

void main() {
  test('the committed SkyMpv, and what it was built with, are what build.sh sealed', () async {
    expect(
      await _differences(Directory.current.path),
      isEmpty,
      reason:
          'Only a build changes the framework: tool/libmpv/build.sh, which '
          'writes $_sums anew. If a script alone has changed, its line there '
          'has to follow.',
    );
  }, skip: Platform.isWindows ? 'There is no shasum' : null);

  test('a file that is missing, changed or added is found', () async {
    final package = await Directory.systemTemp.createTemp('libmpv_sums');
    addTearDown(() => package.delete(recursive: true));
    File file(String path) => File('${package.path}/$path');
    Future<void> write(String path, String text) async {
      await file(path).create(recursive: true);
      await file(path).writeAsString(text);
    }

    for (final (path, text) in [
      ('$_framework/Info.plist', 'one'),
      ('$_framework/macos/SkyMpv.framework/Versions/A/SkyMpv', 'two'),
      ('$_tools/build.sh', 'three'),
      ('$_tools/patches/a.patch', 'four'),
    ]) {
      await write(path, text);
    }
    await Link(
      '${package.path}/$_framework/macos/SkyMpv.framework/Versions/Current',
    ).create('A');
    // As build.sh writes it.
    final run = await Process.run('bash', [
      '-c',
      'find $_framework $_tools -type f | sort | xargs shasum -a 256',
    ], workingDirectory: package.path);
    await write(_sums, '${run.stdout}');
    expect(await _differences(package.path), isEmpty);

    await write('$_framework/Info.plist', 'another');
    await file('$_tools/patches/a.patch').delete();
    await write('$_framework/ios/SkyMpv.framework/SkyMpv', 'new');
    await write('$_tools/more.sh', 'new');
    expect(await _differences(package.path), {
      'changed: $_framework/Info.plist',
      'missing: $_tools/patches/a.patch',
      'added: $_framework/ios/SkyMpv.framework/SkyMpv',
      'added: $_tools/more.sh',
    });
    await Directory('${package.path}/$_framework').delete(recursive: true);
    expect(
      await _differences(package.path),
      contains('missing: $_framework/Info.plist'),
    );
  }, skip: Platform.isWindows ? 'There is no shasum' : null);
}
