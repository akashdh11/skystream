/// The app counts as in front while its window is hidden behind the player's,
/// and only then.
library;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/desktop/app_binding.dart';

import '../support/fake_window_manager.dart' show FakeWindowManager;

class _Binding extends AutomatedTestWidgetsFlutterBinding
    with AppBehindFilmBinding {}

void main() {
  final binding = _Binding();
  final heard = <AppLifecycleState>[];
  late AppLifecycleListener listener;

  /// [body], in an app that draws and is in front.
  void inFront(String description, Future<void> Function() body) =>
      testWidgets(description, (tester) async {
        await tester.pumpWidget(const SizedBox());
        await FakeWindowManager.say(AppLifecycleState.resumed);
        heard.clear();
        // It asserts that no state is jumped over.
        listener = AppLifecycleListener(onStateChange: heard.add);
        await body();
        listener.dispose();
        binding.isBehindFilm = false;
        await FakeWindowManager.say(AppLifecycleState.resumed);
      });

  inFront('a hidden window is a hidden app, as ever', () async {
    await FakeWindowManager.say(AppLifecycleState.hidden);
    expect(heard, [AppLifecycleState.inactive, AppLifecycleState.hidden]);
    expect(SchedulerBinding.instance.framesEnabled, isFalse);
  });

  inFront('behind the player it is only not in focus, and draws', () async {
    binding.isBehindFilm = true;
    await FakeWindowManager.say(AppLifecycleState.hidden);
    expect(heard, [AppLifecycleState.inactive]);
    expect(binding.lifecycleState, AppLifecycleState.inactive);
    expect(SchedulerBinding.instance.framesEnabled, isTrue);

    await FakeWindowManager.say(AppLifecycleState.resumed);
    expect(heard, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
  });

  inFront('one that was hidden before the film came up counts again', () async {
    await FakeWindowManager.say(AppLifecycleState.hidden);
    heard.clear();
    binding.isBehindFilm = true;
    expect(heard, [AppLifecycleState.inactive]);
    expect(SchedulerBinding.instance.framesEnabled, isTrue);
  });

  inFront('an app that ends behind the player leaves no step out', () async {
    binding.isBehindFilm = true;
    await FakeWindowManager.say(AppLifecycleState.hidden);
    await FakeWindowManager.say(AppLifecycleState.paused);
    expect(heard, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
  });

  testWidgets("a system whose first word is that it is hidden isn't left "
      'without one', (tester) async {
    expect(binding.lifecycleState, isNull);
    binding.isBehindFilm = true;
    await FakeWindowManager.say(AppLifecycleState.hidden);
    expect(binding.lifecycleState, AppLifecycleState.inactive);
    binding.isBehindFilm = false;
  });
}
