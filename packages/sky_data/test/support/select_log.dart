import 'package:drift/drift.dart' show QueryExecutor, QueryInterceptor;

/// Records the SELECT statements a database runs. drift sends a statement that
/// returns rows through the same call, so a `DELETE ... RETURNING` shows here
/// too, and a plain write does not.
///
/// Wrap a native database with `interceptWith(log)`.
class SelectLog extends QueryInterceptor {
  final statements = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runSelect(executor, statement, args);
  }
}
