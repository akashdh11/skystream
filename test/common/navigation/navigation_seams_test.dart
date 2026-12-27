// Task 1E-2: the seams the features see of navigation. The app navigator is
// supplied by lib/app, the default home tab is Home until the saved preference
// overrides it, and the shell's insets are zero until a shell publishes them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';

void main() {
  test('appNavigatorProvider throws until lib/app overrides it', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(
      () => c.read(appNavigatorProvider),
      throwsA(
        isA<ProviderException>().having(
          (e) => e.exception,
          'exception',
          isA<StateError>(),
        ),
      ),
    );
    expect(c.read(defaultHomeDestinationProvider), AppDestination.home);
  });

  testWidgets(
    'ShellInsets is zero without a scope and carries its value with one',
    (tester) async {
      late EdgeInsetsDirectional bare, given;
      await tester.pumpWidget(
        Column(
          children: [
            Builder(
              builder: (c) {
                bare = ShellInsets.of(c);
                return const SizedBox();
              },
            ),
            ShellInsets(
              insets: const EdgeInsetsDirectional.only(bottom: 84),
              child: Builder(
                builder: (c) {
                  given = ShellInsets.of(c);
                  return const SizedBox();
                },
              ),
            ),
          ],
        ),
      );
      expect(bare, EdgeInsetsDirectional.zero);
      expect(given.bottom, 84);
    },
  );
}
