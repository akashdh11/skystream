// A slot that is opening as the settings of its extension change hands (plan 6C,
// 6C-13): it has read the old ones already.
@Timeout(Duration(seconds: 120))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'skystream_rig.dart';

void main() {
  test('a slot that was opening as its settings changed hands is not used, for '
      'it has the old ones', () async {
    final rig = skyRig();
    final owner = skyId('com.test.slot');
    await rig.data.set('com.test.slot:k', 'old');
    final slot = SkyStreamSlot(pool: rig.pool, owner: owner);
    // It asks for its snapshot before the swap has its turn in the queue.
    final opening = slot.open().then<Object>(
      (ref) => ref,
      onError: (Object error) => error,
    );
    Object? answer;
    await rig.data.replacing(
      owner,
      repositoryUrl: 'https://b.test/repo.json',
      install: () async {
        answer = await opening.timeout(const Duration(seconds: 60));
        return true;
      },
      isWritten: (_) => true,
    );
    expect(answer, isA<ExtensionCancelled>());
  });
}
