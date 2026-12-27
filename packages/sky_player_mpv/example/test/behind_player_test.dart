import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:sky_player_mpv_example/behind_player.dart';

void main() {
  final binding = _Binding();
  tearDown(() {
    binding.isBehindPlayer = () => false;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('behind the player the app goes on drawing', (_) async {
    binding.isBehindPlayer = () => true;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(binding.lifecycleState, AppLifecycleState.inactive);
    expect(binding.framesEnabled, isTrue);
  });

  testWidgets('an app the viewer has left does not', (_) async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(binding.lifecycleState, AppLifecycleState.hidden);
    expect(binding.framesEnabled, isFalse);
  });
}

final class _Binding extends AutomatedTestWidgetsFlutterBinding
    with BehindPlayer {}
