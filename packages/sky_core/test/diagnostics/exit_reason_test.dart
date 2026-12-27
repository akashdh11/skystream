import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

final t = DateTime.utc(2026, 10, 20);
void main() {
  test('a crash, a native crash, an ANR and an unclean exit are abnormal', () {
    for (final kind in [
      ExitReasonKind.crash,
      ExitReasonKind.nativeCrash,
      ExitReasonKind.anr,
      ExitReasonKind.unclean,
    ]) {
      expect(
        ExitReason(kind: kind, time: t).isAbnormal,
        isTrue,
        reason: kind.name,
      );
    }
  });
  test('a low-memory kill counts only when the app was in front', () {
    expect(
      ExitReason(kind: ExitReasonKind.lowMemory, time: t).isAbnormal,
      isTrue,
    );
    expect(
      ExitReason(
        kind: ExitReasonKind.lowMemory,
        time: t,
        foreground: false,
      ).isAbnormal,
      isFalse,
    );
  });
  test('other exits are not abnormal', () {
    expect(ExitReason(kind: ExitReasonKind.other, time: t).isAbnormal, isFalse);
  });

  // Beyond the three above. Each test pins a clause they leave unchecked.
  test('only a low-memory kill cares whether the app was in front', () {
    for (final kind in ExitReasonKind.values) {
      if (kind == ExitReasonKind.lowMemory) continue;
      expect(
        ExitReason(kind: kind, time: t, foreground: false).isAbnormal,
        ExitReason(kind: kind, time: t).isAbnormal,
        reason: kind.name,
      );
    }
  });
}
