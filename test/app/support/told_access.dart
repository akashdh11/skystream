import 'package:skystream/app/desktop/system_access.dart';

/// A computer that says [said] of the person at it, and nothing after.
final class ToldAccess implements SystemAccessSource {
  ToldAccess(this.said);

  final SystemAccess said;

  /// How many times somebody listened.
  int asked = 0;

  @override
  Stream<SystemAccess> watch() {
    asked++;
    return Stream.value(said);
  }
}
