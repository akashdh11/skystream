// Plan 5D (Task 5D-6; R13): a provider is asked for a download's next link
// while nobody waits. So it is asked at the lowest priority, at which an
// extension shows no check and no screen of its own. Over the runtimes as the
// app builds them, like sources_calls_test.dart: SkyStream needs the host's
// QuickJS library (LIBQUICKJSC_TEST_PATH, which tool/check.sh sets).
@Timeout(Duration(seconds: 60))
library;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase, ExtensionDataStore;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;

import '../../app/support/test_cloudstream.dart';
import '../../app/support/test_js_pool.dart';
import '../../support/fake_cs3_engine.dart';
import '../../support/recording_scheduler.dart';

const _facts = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

(ProviderContainer, RecordingScheduler, ProviderLinks) _app(
  List<Override> overrides,
) {
  final scheduler = RecordingScheduler.sizedFor(_facts);
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_facts),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      ...overrides,
    ],
  );
  addTearDown(() async {
    container.dispose();
    await scheduler.close();
  });
  final links = providerLinksOf(
    skyStream: () => container.read(skyStreamRuntimeProvider),
    cloudStream: () => container.read(cloudStreamRuntimeProvider),
  );
  return (container, scheduler, links);
}

void main() {
  test('a SkyStream provider; one that is gone is a failure', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final (container, scheduler, links) = _app([
      jsPoolProvider.overrideWith(
        (ref) => testJsPool(ref, data: ExtensionDataStore(db)),
      ),
      skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
    ]);
    addTearDown(() async {
      await container.read(skyStreamRuntimeProvider).close();
      await container.read(jsPoolProvider).close();
    });
    const package = 'com.test.single';
    await container
        .read(skyStreamRuntimeProvider)
        .register(
          SkyStreamPluginSource(
            packageName: package,
            version: 1,
            manifest: const {
              'packageName': package,
              'name': 'Single',
              'baseUrl': 'https://single.test',
            },
            script: '''
function loadStreams(url, cb) {
  cb({ success: true, data: [{ url: url + '.mkv', source: '1080p' }] });
}
''',
          ),
        );
    const plugin = ExtensionId(ExtensionSystem.skystream, package);
    final found = await links(
      const ProviderOrigin(plugin: plugin),
      'https://single.test/watch/1',
      scope: CallScope(),
    );
    expect(found.single.url, 'https://single.test/watch/1.mkv');
    expect(scheduler.on(ExtensionLane.js), isNotEmpty);
    expect(
      scheduler.on(ExtensionLane.js),
      everyElement(CallPriority.background),
    );
    await expectLater(
      links(
        const ProviderOrigin(plugin: plugin, provider: 'gone'),
        'https://single.test/watch/1',
        scope: CallScope(),
      ),
      throwsA(isA<ExtensionFailure>()),
    );
  });

  test('a CloudStream provider, also one that wants to show its own '
      'screen', () async {
    final engine = FakeCs3Engine()..held.add('loadLinks');
    addTearDown(engine.close);
    final (container, scheduler, links) = _app([
      cloudStreamRuntimeProvider.overrideWith(
        (ref) => testCloudStreamRuntime(
          ref,
          startEngine: () => Cs3Client.start(
            dataDir: '/data/support/extensions/cloudstream/engine',
          ),
        ),
      ),
    ]);
    const plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Alpha');
    container
        .read(cloudStreamRuntimeProvider)
        .register(
          const CloudStreamPluginSource(
            id: plugin,
            name: 'Alpha',
            version: '1',
            repositoryUrl: 'https://repo.test/plugins.json',
            filePath: '/data/support/extensions/cloudstream/plugins/Alpha.cs3',
            providers: [CloudStreamProviderInfo(name: 'Alpha')],
          ),
        );
    for (final (answer, count) in <(Map<String, Object?>, int)>[
      (
        {
          'links': [
            {'url': 'https://alpha.test/v.mkv', 'name': 'Server'},
          ],
        },
        1,
      ),
      ({'links': <Object>[], 'fullScreen': true}, 0),
    ]) {
      final asked = engine.requestsOf('loadLinks').length;
      final found = links(
        const ProviderOrigin(plugin: plugin, provider: 'Alpha'),
        CloudStreamTokens.episode('made-up-data'),
        scope: CallScope(),
      );
      await engine.until(() => engine.requestsOf('loadLinks').length > asked);
      engine.requestsOf('loadLinks').last.answer(answer);
      expect(await found, hasLength(count));
    }
    expect(scheduler.on(ExtensionLane.cloudstream), isNotEmpty);
    expect(
      scheduler.on(ExtensionLane.cloudstream),
      everyElement(CallPriority.background),
    );
  });
}
