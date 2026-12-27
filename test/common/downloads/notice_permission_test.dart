// Who is asked whether the system may tell of downloads, and when (plan 5C, R9).
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/downloads/notice_permission.dart';

void main() {
  final asked = <String>[];
  setUp(asked.clear);

  NoticePermission permission({
    String system = 'android',
    bool isTv = false,
    bool areShown = true,
    bool isAllowed = false,
    bool wasRefused = false,
    Object? fails,
  }) => NoticePermission(
    isTv: () => isTv,
    system: system,
    areShown: areShown,
    askIos: () async => asked.add('ios'),
    isAllowed: () async => fails == null ? isAllowed : throw fails,
    wasRefused: () async => wasRefused,
    request: () async => asked.add('android'),
  );

  test('a phone is asked once in a run, however many films begin', () async {
    final notices = permission();
    await Future.wait([notices.ask(), notices.ask()]);
    await notices.ask();
    expect(asked, ['android']);
  });

  test(
    'iOS has its own way, and knows by itself whether it has asked',
    () async {
      await permission(system: 'ios', isTv: true, areShown: false).ask();
      expect(asked, ['ios']);
    },
  );

  test('nobody is asked who has said yes or no before', () async {
    await permission(isAllowed: true).ask();
    await permission(wasRefused: true).ask();
    expect(asked, isEmpty);
  });

  test('nobody is asked on a TV, on a desktop, or where Android shows '
      'nothing', () async {
    await permission(isTv: true).ask();
    await permission(areShown: false).ask();
    for (final system in ['macos', 'windows', 'linux']) {
      await permission(system: system).ask();
    }
    expect(asked, isEmpty);
  });

  test('a system that fails to answer stops nothing', () async {
    await permission(fails: StateError('no activity')).ask();
    expect(asked, isEmpty);
  });
}
