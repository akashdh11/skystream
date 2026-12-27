/// Sign-ins on a computer whose own secure store takes none (plan 6E, ruling
/// 6E-R5): a Linux without a key ring, a Mac app signed as the release is, ad
/// hoc and without entitlements. The app has to keep them all the same, over a
/// restart, and to say where.
///
/// Two launches of one build, one after the other, under a test identity whose
/// data was cleared before the first. Whoever starts the app says which one it is
/// (`COPIES_LAUNCH`, 1 or 2): the app can't tell a first launch from one after
/// which everything is lost.
///
/// ```
/// COPIES launch 1    makes up a value for each name and saves it
/// COPIES launch 2    has to find every one, and then deletes them
/// COPIES ok | WRONG  what was as it should be, or wasn't
/// COPIES end         the last line: whoever started the app ends it
/// ```
///
/// It does nothing under any other identity than a trial's, since the second
/// launch deletes every sign-in: on a Mac that is an app id of its own, on Linux a
/// data folder of its own (`XDG_DATA_HOME`). Nor does it go on where the system's
/// store takes a value.
///
/// The lines also go into the file that `COPIES_LOG` names in the environment.
/// With `COPIES_FEW` there it takes two names: a store that never answers costs
/// each of them ten seconds.
///
/// It is no `_test.dart`: CI's smoke runs every test of this folder on systems
/// whose store works, and there it has nothing to show.
// The printed lines are the report.
// ignore_for_file: avoid_print
library;

import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:sky_data/sky_data.dart' show AppSecrets, SecureKeys;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/settings/presentation/settings_page_view.dart'
    show SettingsPageView;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../cloudstream/support.dart';

/// The Mac app's id in this trial.
const _macId = 'dev.akash.skystream.copiestrial';

/// Why this app may not be tried, or null if it is a trial's own.
Future<String?> _refusal(int? launch) async {
  if (launch != 1 && launch != 2) return 'COPIES_LAUNCH is neither 1 nor 2';
  if (Platform.isMacOS) {
    final id = (await PackageInfo.fromPlatform()).packageName;
    return id == _macId ? null : 'this is $id, and not the trial\'s app';
  }
  if (!Platform.isLinux) return 'this system is not one of the trial\'s';
  return Platform.environment['XDG_DATA_HOME'] == null
      ? 'the data folder is a person\'s'
      : null;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'what the system refuses is kept over a restart',
    timeout: const Timeout(Duration(minutes: 5)),
    (tester) async {
      final launch = int.tryParse(Platform.environment['COPIES_LAUNCH'] ?? '');
      if (await _refusal(launch) case final why?) {
        _say('WRONG refused: $why');
        _say('end 1 wrong');
        fail(why);
      }
      await withApp(tester, (container) => _walk(tester, container, launch!));
    },
  );
}

void _say(String line) {
  print('COPIES $line');
  final log = Platform.environment['COPIES_LOG'];
  if (log == null) return;
  File(log)
      .writeAsStringSync('COPIES $line\n', mode: FileMode.append, flush: true);
}

Future<void> _walk(
  WidgetTester tester,
  ProviderContainer container,
  int launch,
) async {
  final wrong = <String>[];
  void check(String what, bool isRight) {
    if (!isRight) wrong.add(what);
    _say('${isRight ? 'ok' : 'WRONG'} $what');
  }

  final secrets = container.read(secureStoreProvider) as AppSecrets;
  final names = Platform.environment.containsKey('COPIES_FEW')
      ? SecureKeys.all.take(2).toList()
      : SecureKeys.all.toList();
  String valueOf(int i) => 'made-up-sign-in-$i';

  Future<int> found() async {
    var count = 0;
    for (final (i, name) in names.indexed) {
      try {
        if (await secrets.read(name) == valueOf(i)) count++;
      } on Object {
        // Without a copy the store is asked, and its no is the answer.
      }
    }
    return count;
  }

  // Under a name that nobody has.
  const question = 'skystream_copies_trial';
  final store = container.read(platformSecureStoreProvider);
  Object? refusal;
  await whilePumping(
    tester,
    store
        .write(question, 'asked')
        .timeout(const Duration(seconds: 20))
        .then(
          (_) {},
          onError: (Object error) {
            refusal = error;
          },
        ),
  );
  final why = refusal;
  _say(
    'say the system answers: '
    '${why is PlatformException ? why.code : why?.runtimeType}',
  );
  check("the system's store takes nothing", why != null);
  if (why == null) {
    // There would be sign-ins in it, perhaps a person's.
    await whilePumping(tester, store.delete(question));
    _say('end ${wrong.length} wrong');
    fail('the system keeps values: nothing to try here');
  }

  final before = await whilePumping(tester, found());
  final isFirst = launch == 1;
  _say('launch $launch: $before of ${names.length} found');
  if (isFirst) {
    check('nothing is there yet', before == 0);
    await whilePumping(tester, () async {
      for (final (i, name) in names.indexed) {
        await secrets.write(name, valueOf(i));
      }
    }());
    check(
      'all can be read',
      await whilePumping(tester, found()) == names.length,
    );
  } else {
    check('all are there after a restart', before == names.length);
  }
  check('the app knows that they lie in the open', secrets.unprotected);

  // On a Mac they are the user's defaults, whose folder is the system's.
  if (Platform.isLinux) {
    final support = await getApplicationSupportDirectory();
    final mode = (await support.stat()).mode & 511;
    check(
      "their folder is its owner's alone: ${mode.toRadixString(8)}",
      mode == 448,
    );
  }

  container.read(appNavigatorProvider).openSettings(SettingsPage.accounts);
  await pumpFor(tester, const Duration(seconds: 2));
  final l10n = AppLocalizations.of(
    tester.element(find.byType(SettingsPageView).first),
  )!;
  check(
    'the page of the accounts says so',
    find.text(l10n.accountUnprotected).evaluate().isNotEmpty,
  );

  if (!isFirst) {
    await whilePumping(tester, () async {
      for (final name in names) {
        await secrets.delete(name);
      }
    }());
    check(
      'a sign-out takes them away',
      await whilePumping(tester, found()) == 0,
    );
  }
  _say('end ${wrong.length} wrong');
  expect(wrong, isEmpty);
}
