import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/signs.dart';
import 'support/trial.dart';

/// E08 again and again, for a machine that does nothing else: a film with many
/// moving signs, by turns with them and without. It needs no test server and no
/// Flutter tool: built with `flutter build windows --profile -t` this file, it
/// begins when it is started, and closes itself. From the environment it takes
///
/// - `SIGNS_FILM`, the path of `accept/ass_heavy.mkv`,
/// - `SIGNS_RESULT`, the file that gets a line of JSON for each run,
/// - `SIGNS_PAIRS`, how many, and `SIGNS_MINUTES`, after which no pair begins.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final environment = Platform.environment;
  final film = environment['SIGNS_FILM'];
  final result = File(environment['SIGNS_RESULT'] ?? 'signs.txt');
  test('signs by turns', skip: film == null, timeout: Timeout.none, () async {
    void tell(Object? what) =>
        result.writeAsStringSync('${jsonEncode(what)}\n', mode: .append);
    tell('begun');
    await playByTurns(
      newAppPlayer,
      film: film!,
      pairs: int.parse(environment['SIGNS_PAIRS'] ?? '5'),
      atMost: Duration(
        minutes: int.parse(environment['SIGNS_MINUTES'] ?? '20'),
      ),
      tell: tell,
    );
    tell('done');
    exit(0);
  });
}
