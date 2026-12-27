import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase;
// The picture library keeps its records with sqflite on Android, iOS and
// macOS, and this is the only way to its factory on a test's host.
// ignore: depend_on_referenced_packages
import 'package:sqflite_platform_interface/sqflite_platform_interface.dart'
    show SqflitePlatform;

/// Answers sqflite's channel with a real SQLite in memory for one test, so that
/// SQL which goes through the plugin on a device runs on the host too. One
/// database at a time; it is empty at the start.
void useSqfliteOnHost() {
  const channel = MethodChannel('com.tekartik.sqflite');
  // The app's database class only lends its connection: none of its tables is
  // touched, and its version is kept from the plugin's user.
  final sqlite = AppDatabase(NativeDatabase.memory());
  SqflitePlatform.initWithDatabaseFactoryMethodChannel();

  List<Variable> variables(Object? arguments) => [
    for (final value in (arguments as List<Object?>?) ?? const <Object?>[])
      Variable<Object>(value),
  ];

  Future<Object?> answer(MethodCall call) async {
    final arguments = (call.arguments as Map<Object?, Object?>?) ?? const {};
    final sql = arguments['sql'] as String? ?? '';
    if (sql.startsWith('PRAGMA user_version')) {
      return call.method == 'query'
          ? [
              {'user_version': 0},
            ]
          : null;
    }
    final values = variables(arguments['arguments']);
    return switch (call.method) {
      'getDatabasesPath' => '/nowhere',
      'openDatabase' => 1,
      'query' => [
        for (final row
            in await sqlite.customSelect(sql, variables: values).get())
          row.data,
      ],
      'insert' => await sqlite.customInsert(sql, variables: values),
      'update' => await sqlite.customUpdate(sql, variables: values),
      'execute' => await sqlite.customStatement(sql).then((_) => null),
      'closeDatabase' || 'options' => null,
      _ => throw MissingPluginException('${call.method} is not stood in for'),
    };
  }

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(channel, answer);
  addTearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await sqlite.close();
  });
}
