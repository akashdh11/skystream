// What stands round CloudStream's hub beside a `HubStage` (plan 6D-6): the door
// to the extensions' own windows, what each extension brings and keeps, who
// added a repository, and a runtime without an engine. The door's own tests are
// `test/common/extensions/extension_windows_test.dart`: this one only says what
// it is told to, and keeps what it was asked for. A test of the windows in their
// frame takes the app's own door and an engine of its own
// (`CloudStreamSide.hasOwnDoor`).
//
// Every extension and host is made up. An id begins with what the app makes of
// its repository's address, as CloudStream's do.
import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionIds, ExtensionRepositoryStore;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show extensionRepositoryStoreProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_contents.dart';
import 'package:skystream/common/extensions/extension_windows.dart';

import '../../../app/support/test_cloudstream.dart'
    show MemoryFailureStore, testCloudStreamRuntime;
import '../domain/support/hub_shelf.dart' show addressOf;

/// The id that the extension [name] has from the repository [from].
ExtensionId cloudIdOf(String name, {String from = 'one'}) =>
    ExtensionIds.cloudStream(addressOf(from), name);

/// The token of that extension.
String cloudTokenOf(String name, {String from = 'one'}) =>
    shelfTokenOf(cloudIdOf(name, from: from).key);

/// [view], which the tests' shelf fills with SkyStream's extensions, with
/// CloudStream's ids: an extension is one repository's, and has no copy in
/// another.
ShelfView cloudStreamed(ShelfView view) {
  final repositories = view.repositories;
  String? addressBehind(String? token) {
    for (final one in repositories ?? const <ShelfRepository>[]) {
      if (one.token == token) return one.url;
    }
    return null;
  }

  ShelfItem item(ShelfItem one, String? address) {
    final id = ExtensionIds.cloudStream(address ?? addressOf('one'), one.id.id);
    return ShelfItem(
      id: id,
      token: shelfTokenOf(id.key),
      name: one.name,
      searchText: one.searchText,
      version: one.version,
      description: one.description,
      icon: one.icon,
      authors: one.authors,
      languages: one.languages,
      types: one.types,
      formats: one.formats,
      marks: one.marks,
      bytes: one.bytes,
      status: one.status,
      isNew: one.isNew,
    );
  }

  return ShelfView(
    installed: [
      for (final one in view.installed)
        ShelfInstalled(
          item: item(one.item, addressBehind(one.repository)),
          version: one.version,
          enabled: one.enabled,
          filesMissing: one.filesMissing,
          repository: one.repository,
          fromOwn: one.fromOwn,
          listedNowhere: one.listedNowhere,
          offered: one.offered,
          failure: one.failure,
        ),
    ],
    repositories: repositories == null
        ? null
        : [
            for (final one in repositories)
              ShelfRepository(
                token: one.token,
                url: one.url,
                kind: one.kind,
                position: one.position,
                enabled: one.enabled,
                name: one.name,
                description: one.description,
                host: one.host,
                checkedAt: one.checkedAt,
                fault: one.fault,
                from: one.from,
                items: switch (one.items) {
                  final items? => [for (final it in items) item(it, one.url)],
                  null => null,
                },
                follows: one.follows,
              ),
          ],
  );
}

/// What a hub of CloudStream has round it that SkyStream's hasn't.
final class CloudStreamSide {
  /// Whether each extension has a window for its settings; one that isn't here
  /// is one that nobody can say it of.
  final ValueNotifier<Map<ExtensionId, bool>> hasWindow = ValueNotifier(
    const {},
  );

  /// How many messages each keeps.
  final ValueNotifier<Map<ExtensionId, int>> messages = ValueNotifier(const {});

  /// What each brings.
  final ValueNotifier<Map<ExtensionId, ExtensionContents>> contents =
      ValueNotifier(const {});

  final StagedWindows windows = StagedWindows();
  final StagedCloudStream runtime = StagedCloudStream();
  final StagedAdders adders = StagedAdders();

  /// Whether the windows come through the app's own door, over [runtime] and
  /// the engine it starts, in place of [windows].
  bool hasOwnDoor = false;

  List<Override> get overrides => [
    extensionsWithWindowsProvider.overrideWith(
      (ref) => _followed(ref, hasWindow),
    ),
    extensionMessagesProvider.overrideWith(() => _Messages(messages)),
    cloudStreamContentsProvider.overrideWith((ref) => _followed(ref, contents)),
    if (!hasOwnDoor)
      extensionWindowsProvider.overrideWith(() => _Windows(windows)),
    cloudStreamRuntimeProvider.overrideWith(runtime._make),
    extensionRepositoryStoreProvider.overrideWithValue(adders),
  ];
}

T _followed<T>(Ref ref, ValueNotifier<T> from) {
  from.addListener(ref.invalidateSelf);
  ref.onDispose(() => from.removeListener(ref.invalidateSelf));
  return from.value;
}

class _Messages extends ExtensionMessages {
  _Messages(this._from);

  final ValueNotifier<Map<ExtensionId, int>> _from;

  @override
  Map<ExtensionId, int> build() => _followed(ref, _from);
}

/// The door to the windows: what it was asked for, and what stands with each
/// extension, which the test says.
final class StagedWindows {
  /// Each press that was let through, in order.
  final List<({ExtensionId id, ExtensionWindowKind kind})> asked = [];

  /// Each opening that was given up.
  final List<ExtensionId> cancelled = [];

  /// Whose end was seen.
  final List<ExtensionId> seen = [];

  /// Who was asked whether it has a window, and what gives each question up.
  final List<ExtensionId> questions = [];
  final List<CallScope> scopes = [];

  /// How each question ends; at once when null.
  Future<void> Function(ExtensionId id)? onAsk;

  _Windows? _shown;
  final Map<ExtensionId, Completer<void>> _presses = {};

  /// [window] is what stands with [id] now. One that says how it ended ends the
  /// press as well.
  void say(ExtensionId id, ExtensionWindow window) {
    _shown?._say(id, window);
    if (window is! ExtensionWindowOpening &&
        window is! ExtensionWindowOpen &&
        window is! ExtensionWindowApplying) {
      _presses.remove(id)?.complete();
    }
  }
}

class _Windows extends ExtensionWindows {
  _Windows(this._stage);

  final StagedWindows _stage;

  @override
  Map<ExtensionId, ExtensionWindow> build() {
    _stage._shown = this;
    return const {};
  }

  @override
  Future<void> open(ExtensionId id) => _ask(id, ExtensionWindowKind.settings);

  @override
  Future<void> support(ExtensionId id) =>
      _ask(id, ExtensionWindowKind.messages);

  Future<void> _ask(ExtensionId id, ExtensionWindowKind kind) {
    _stage.asked.add((id: id, kind: kind));
    _say(id, ExtensionWindowOpening(kind));
    return (_stage._presses[id] = Completer()).future;
  }

  @override
  Future<void> ask(ExtensionId id, {required CallScope scope}) async {
    _stage.questions.add(id);
    _stage.scopes.add(scope);
    await _stage.onAsk?.call(id);
  }

  @override
  void cancel(ExtensionId id) {
    if (state[id] is! ExtensionWindowOpening) return;
    _stage.cancelled.add(id);
    // A moment later, as the app's own.
    scheduleMicrotask(
      () => _stage.say(
        id,
        const ExtensionWindowNone(ended: ExtensionWindowEnd.cancelled),
      ),
    );
  }

  @override
  void seen(ExtensionId id) {
    _stage.seen.add(id);
    super.seen(id);
  }

  void _say(ExtensionId id, ExtensionWindow window) {
    if (ref.mounted) state = Map.unmodifiable({...state, id: window});
  }
}

/// The app's own runtime, whose engine never starts unless a test gives one: a
/// load of what is [register]ed asks for one, and fails.
final class StagedCloudStream {
  /// How often an engine was asked for.
  int starts = 0;

  /// Starts the engine a test plays.
  Cs3EngineStarter? startEngine;

  /// Where the file of the extension [name] is.
  static String pathOf(String name) => '/made/up/$name.cs3';

  final List<ExtensionId> _registered = [];

  void register(ExtensionId id) => _registered.add(id);

  CloudStreamRuntime _make(Ref ref) {
    final runtime = testCloudStreamRuntime(
      ref,
      failures: MemoryFailureStore(),
      startEngine: () async {
        starts++;
        if (startEngine case final start?) return start();
        throw StateError('no engine here');
      },
    );
    for (final id in _registered) {
      runtime.register(
        CloudStreamPluginSource(
          id: id,
          name: cloudStreamNameIn(id),
          version: '1',
          repositoryUrl: addressOf('one'),
          filePath: pathOf(cloudStreamNameIn(id)),
          providers: const [],
        ),
      );
    }
    return runtime;
  }
}

/// Who added each repository: the id of an extension, by the address.
final class StagedAdders extends Fake implements ExtensionRepositoryStore {
  Map<String, String> _by = const {};
  final List<MultiStreamController<Map<String, String>>> _readers = [];

  /// [adder] brought the repository [name].
  void put(String name, ExtensionId adder) {
    _by = {..._by, addressOf(name): adder.id};
    for (final reader in _readers) {
      reader.add(_by);
    }
  }

  @override
  Stream<Map<String, String>> addedBy(ExtensionSystem system) =>
      Stream.multi((reader) {
        _readers.add(reader);
        reader
          ..onCancel = (() => _readers.remove(reader))
          ..add(_by);
      });
}
