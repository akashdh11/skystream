// What each CloudStream extension brings (plan 6D-5), over the real runtime,
// whose engine is never asked. Every extension here is made up.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart';
import 'package:skystream/common/extensions/extension_contents.dart';

import '../../app/support/test_cloudstream.dart';

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

ExtensionId _id(String name) =>
    ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name');

CloudStreamPluginSource _source(
  String name, {
  List<String> providers = const [],
  int extractors = 0,
  bool? hasSettings,
}) => CloudStreamPluginSource(
  id: _id(name),
  name: name,
  version: '1',
  repositoryUrl: 'https://repo.test/plugins.json',
  filePath: '/plugins/$name@1.cs3',
  providers: [
    for (final provider in providers) CloudStreamProviderInfo(name: provider),
  ],
  extractors: extractors,
  hasSettings: hasSettings,
);

ProviderContainer _container({bool broken = false}) {
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      cloudStreamRuntimeProvider.overrideWith(
        (ref) => broken
            ? throw StateError('no runtime')
            : testCloudStreamRuntime(ref),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('names the providers of each extension in its order, tells one that '
      'brings none, and leaves out one that was never loaded', () {
    final container = _container();
    container.read(cloudStreamRuntimeProvider)
      ..register(_source('Two', providers: ['Zeta', 'Alpha']))
      ..register(_source('Links', extractors: 3, hasSettings: false))
      ..register(_source('Adder', hasSettings: true))
      ..register(_source('Fresh'));
    expect(container.read(cloudStreamContentsProvider), {
      _id('Two'): const ExtensionContents(providers: ['Zeta', 'Alpha']),
      _id('Links'): const ExtensionContents(),
      _id('Adder'): const ExtensionContents(isUtility: true),
    });
  });

  test("a stranger's names are cut, stand on one line and come once", () {
    final container = _container();
    container
        .read(cloudStreamRuntimeProvider)
        .register(
          _source(
            'A',
            providers: ['One\nline', 'One line', ' ', 'x' * 100000, 'Last'],
          ),
        );
    final names = container
        .read(cloudStreamContentsProvider)[_id('A')]!
        .providers;
    expect(names, ['One line', 'x' * 80, 'Last']);
  });

  test('hears of what a load tells and of one that goes, and keeps them while '
      'CloudStream is off', () async {
    final container = _container();
    final runtime = container.read(cloudStreamRuntimeProvider)
      ..register(_source('A', providers: ['Alpha']))
      ..register(_source('B'));
    final heard = <Map<ExtensionId, ExtensionContents>>[];
    container.listen(
      cloudStreamContentsProvider,
      (_, now) => heard.add(now),
      fireImmediately: true,
    );
    expect(heard.single.keys, [_id('A')]);

    runtime.register(_source('B', providers: ['Beta'], hasSettings: false));
    await container.pump();
    await container.pump();
    expect(heard.last[_id('B')]!.providers, ['Beta']);
    expect(
      heard.last[_id('A')],
      same(heard.first[_id('A')]),
      reason: 'what did not change is not made again',
    );

    await runtime.setEnabled(false);
    await container.pump();
    await container.pump();
    expect(container.read(cloudStreamContentsProvider), hasLength(2));

    runtime.unregister(_id('A'));
    await container.pump();
    await container.pump();
    expect(heard.last.keys, [_id('B')]);
  });

  test('is empty when the runtime cannot be built', () {
    expect(_container(broken: true).read(cloudStreamContentsProvider), isEmpty);
  });
}
