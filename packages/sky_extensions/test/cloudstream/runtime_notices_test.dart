// The CloudStream runtime's notices (plan 2F-8, Ruling 2F-54): what the
// engine's plugins ask the system for that the app shows itself (a toast, a
// copy, a link), on the runtime's `notices`. Each test runs the client's real
// worker isolate, with the engine played by the rig (cloudstream_rig.dart).
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart';

import 'cloudstream_rig.dart';

/// A notice of [kind] from [plugin] with [text], in its screen or not.
CloudStreamNotice _notice(
  CloudStreamNoticeKind kind,
  String plugin,
  String text, {
  bool inScreen = false,
  ExtensionId? id,
}) => CloudStreamNotice(
  kind: kind,
  plugin: plugin,
  id: id,
  text: text,
  inScreen: inScreen,
);

void main() {
  test("the engine's toast, copy and openUrl reach notices as a toast, a copy "
      'and a link, named after the registered plugin whose path the event '
      'gives, and in its screen when the event names a session', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('Alpha');
      final heard = <CloudStreamNotice>[];
      final listening = rig.runtime.notices.listen(heard.add);
      await rig.loadThroughCall(a);
      final path = rig.pathOf(a);
      rig.engine
        ..emit({'event': 'toast', 'text': 'Saved', 'plugin': path})
        ..emit({'event': 'copy', 'text': 'abc', 'plugin': path, 'session': 4})
        ..emit({
          'event': 'openUrl',
          'url': 'https://a.test/x?code=1',
          'plugin': path,
        })
        ..emit({
          'event': 'openUrl',
          'url': 'https://a.test/y',
          'plugin': path,
          'session': 0,
        });
      await rig.heardEvents();
      expect(heard, [
        _notice(CloudStreamNoticeKind.toast, 'Alpha', 'Saved', id: a),
        _notice(
          CloudStreamNoticeKind.copy,
          'Alpha',
          'abc',
          inScreen: true,
          id: a,
        ),
        _notice(
          CloudStreamNoticeKind.link,
          'Alpha',
          'https://a.test/x?code=1',
          id: a,
        ),
        _notice(
          CloudStreamNoticeKind.link,
          'Alpha',
          'https://a.test/y',
          inScreen: true,
          id: a,
        ),
      ]);
      await listening.cancel();
    });
  });

  test(
    'a path spelled with backslashes names its plugin, as the store and '
    "the engine spell it; an unknown path, or none, is CloudStream's",
    () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final b = rig.register(
          'Beta',
          path: 'C:/data/cloudstream/plugins/B.cs3',
        );
        final heard = <CloudStreamNotice>[];
        final listening = rig.runtime.notices.listen(heard.add);
        await rig.loadThroughCall(b);
        rig.engine
          ..emit({
            'event': 'toast',
            'text': 'one',
            'plugin': r'C:\data\cloudstream\plugins\B.cs3',
          })
          ..emit({
            'event': 'toast',
            'text': 'two',
            'plugin': '/data/cloudstream/plugins/Unknown.cs3',
          })
          ..emit({'event': 'toast', 'text': 'three'});
        await rig.heardEvents();
        expect(heard, [
          _notice(CloudStreamNoticeKind.toast, 'Beta', 'one', id: b),
          _notice(CloudStreamNoticeKind.toast, 'CloudStream', 'two'),
          _notice(CloudStreamNoticeKind.toast, 'CloudStream', 'three'),
        ]);
        await listening.cancel();
      });
    },
  );

  test("the engine's other events, and a notice that carries no text, make "
      'no notice', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('Alpha');
      final heard = <CloudStreamNotice>[];
      final listening = rig.runtime.notices.listen(heard.add);
      await rig.loadThroughCall(a);
      final path = rig.pathOf(a);
      rig.engine
        ..emit({
          'event': 'uiOpened',
          'session': 2,
          'plugin': path,
          'why': 'waiting',
        })
        ..emit({'event': 'uiClosed', 'session': 2, 'plugin': path})
        ..emit({'event': 'toast', 'plugin': path})
        ..emit({'event': 'copy', 'text': 7, 'plugin': path})
        ..emit({'event': 'openUrl', 'text': 'https://a.test', 'plugin': path})
        ..emit({'event': 'toast', 'text': 'last', 'plugin': path});
      await rig.heardEvents();
      expect(heard, [
        _notice(CloudStreamNoticeKind.toast, 'Alpha', 'last', id: a),
      ]);
      await listening.cancel();
    });
  });

  test('notices is a broadcast stream that ends as the runtime closes, and '
      'a notice says neither its text nor its address when printed', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('Alpha');
      final first = rig.runtime.notices.toList();
      final second = rig.runtime.notices.toList();
      await rig.loadThroughCall(a);
      rig.engine.emit({
        'event': 'openUrl',
        'url': 'https://a.test/x?token=s3cret',
        'plugin': rig.pathOf(a),
      });
      await rig.heardEvents();
      await rig.runtime.close();
      final heard = await first.timeout(const Duration(seconds: 5));
      expect(heard, hasLength(1));
      expect(await second.timeout(const Duration(seconds: 5)), heard);
      expect('${heard.single}', isNot(contains('a.test')));
      expect('${heard.single}', contains('Alpha'));
      final slug = heard.single.id!.id.split('/').first;
      expect('${heard.single}'.contains(slug), isFalse);
    });
  });
}
