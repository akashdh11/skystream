// app.json: what the app leaves for an engine without a screen (plan 5C, R3),
// and name.json: what a film is called there.
import 'dart:convert';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;
import 'package:test/test.dart';

import '../support/disk_contract.dart' show bytesOf;
import '../support/examples.dart';

AppBrief _brief({
  int filmsAtOnce = 2,
  String language = 'hi',
  int withoutLink = 0,
}) => AppBrief(
  settings: ExecutorSettings(
    filmsAtOnce: filmsAtOnce,
    connections: 4,
    connectionsInAll: 16,
    names: const DohSettings(enabled: true, provider: DohProvider.quad9),
    aheadBytes: 1000,
  ),
  witnesses: [
    Uri.parse('https://one.example/3'),
    Uri.parse('https://two.example/'),
  ],
  language: language,
  noMemory: 'डिवाइस',
  waiting: 'अपने आप',
  paused: 'रुका',
  withoutLink: withoutLink,
);

void main() {
  final file = p.join(engine, 'app.json');
  late LossyDisk disk;
  late EngineFolder folder;
  setUp(() {
    disk = LossyDisk(folders: ['/app', films]);
    folder = EngineFolder(disk, engine);
  });

  /// The brief that lies there. It has to be one that can be read.
  Future<AppBrief> there() async =>
      (await folder.brief() as FileFound<AppBrief>).value;

  Future<void> put(List<int> bytes) async {
    await disk.makeFolder(engine, below: '/app');
    final open = await disk.open(file, create: true);
    await open.cutTo(0);
    await open.write(0, bytesOf(bytes));
    await open.sync();
    await open.close();
  }

  test('a brief is read as it was written', () {
    final read = AppBrief.read(_brief().toBytes());
    final back = (read as FileFound<AppBrief>).value;
    expect(back, _brief());
    expect(back.settings.names.provider, DohProvider.quad9);
    expect(back.witnesses.first.host, 'one.example');
    expect(back.noMemory, 'डिवाइस');
    expect((back.waiting, back.paused), ('अपने आप', 'रुका'));
    // Kotlin reads these itself, by their names.
    final plain = jsonDecode(utf8.decode(_brief().toBytes())) as Map;
    expect((plain['version'], plain['noMemory']), (1, 'डिवाइस'));
    expect((plain['waiting'], plain['paused']), ('अपने आप', 'रुका'));
  });

  test('it says how many films still need a link, and none when it is '
      'silent', () {
    AppBrief read(List<int> bytes) =>
        (AppBrief.read(Uint8List.fromList(bytes)) as FileFound<AppBrief>).value;
    final some = _brief(withoutLink: 10);
    expect(read(some.toBytes()).withoutLink, 10);
    expect(some, isNot(_brief()));
    final plain = jsonDecode(utf8.decode(some.toBytes())) as Map;
    plain.remove('withoutLink');
    expect(read(utf8.encode(jsonEncode(plain))), _brief());
  });

  test('one that is missing, cut off, of a newer app, or that says what nobody '
      'here knows, is no brief', () {
    expect(AppBrief.read(null), isA<FileMissing<AppBrief>>());
    final bytes = _brief().toBytes();
    for (var cut = 0; cut < bytes.length; cut++) {
      final read = AppBrief.read(Uint8List.sublistView(bytes, 0, cut));
      expect(read, isA<FileBroken<AppBrief>>(), reason: 'after $cut bytes');
    }
    final plain = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    final settings = plain['settings']! as Map<String, Object?>;
    FileRead<AppBrief> having(Map<String, Object?> other) =>
        AppBrief.read(utf8.encode(jsonEncode({...plain, ...other})));
    expect(having({'version': 2}), isA<FileNewer<AppBrief>>());
    for (final wrong in <Map<String, Object?>>[
      // Never another provider in its place: the person has chosen that one.
      {
        'settings': {
          ...settings,
          'names': {'enabled': true, 'provider': 'unheard', 'customUrl': ''},
        },
      },
      {'settings': null},
      {'witnesses': null},
      {
        'witnesses': ['one.example'],
      },
      {
        'witnesses': [7],
      },
      {'language': 7},
      {'noMemory': null},
      {'waiting': null},
      {'paused': null},
    ]) {
      expect(having(wrong), isA<FileBroken<AppBrief>>(), reason: '$wrong');
    }
  });

  test('it lies beside the recipes for good, and is written only when it says '
      'something else', () async {
    expect(await folder.brief(), isA<FileMissing<AppBrief>>());
    await folder.writeBrief(_brief());
    disk.powerCut();
    expect(await there(), _brief());
    // It is no download.
    expect(await folder.all(), isEmpty);
    expect(await folder.away(), isEmpty);

    disk.refuseNext(DiskStep.write, DiskTrouble.noSpace);
    await folder.writeBrief(_brief());
    await expectLater(
      folder.writeBrief(_brief(filmsAtOnce: 3)),
      throwsA(isA<DiskException>()),
    );
    // The old one still counts.
    disk.powerCut();
    expect(await there(), _brief());
    await folder.writeBrief(_brief(filmsAtOnce: 3));
    disk.powerCut();
    expect(await there(), _brief(filmsAtOnce: 3));
    expect(disk.paths, [file]);
  });

  test('one that is damaged or of a newer app is written over: without it '
      'nothing runs', () async {
    for (final bytes in [
      utf8.encode('{"version":1,"sett'),
      utf8.encode('{"version":9,"all":"new"}'),
    ]) {
      await put(bytes);
      expect(await folder.brief(), isNot(isA<FileFound<AppBrief>>()));
      await folder.writeBrief(_brief());
      expect(await there(), _brief());
    }
  });

  test('the app writes it while the engine has the folder, and takes nothing '
      'from it', () async {
    await folder.take();
    await EngineFolder(disk, engine).writeBrief(_brief());
    await folder.writeRecipe(recipeOf('v3-a'));
    expect(await there(), _brief());
    await folder.letGo();
    expect(await there(), _brief());
  });

  test('the name of a film lies beside its recipe for good, and goes with '
      'it', () async {
    expect(await folder.name('v3-a'), isNull);
    expect(() => folder.writeName('v3-a', 'x'), throwsStateError);
    await folder.take();
    await folder.writeName('v3-a', 'नाम');
    await folder.writeRecipe(recipeOf('v3-a'));
    await folder.writeRecipe(recipeOf('v3-b'));
    disk.powerCut();
    folder = EngineFolder(disk, engine);
    expect(await folder.name('v3-a'), 'नाम');
    expect(await folder.name('v3-b'), isNull);
    expect((await folder.known('v3-a')).recipe, isA<FileFound<Recipe>>());

    await folder.take();
    disk.refuseNext(DiskStep.write, DiskTrouble.noSpace);
    await folder.writeName('v3-a', 'नाम');
    disk.powerCut();
    folder = EngineFolder(disk, engine);
    await folder.take();
    await folder.forget('v3-a');
    expect(await folder.name('v3-a'), isNull);
    expect(await disk.hasFolder(p.join(engine, 'v3-a')), isFalse);
  });
}
