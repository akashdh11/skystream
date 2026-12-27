import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfContext, NfTheme;
import 'package:skystream/features/player/presentation/screen/player_look.dart';

void main() {
  testWidgets('Over the picture the colours are the dark ones, also in an app '
      'that is light', (tester) async {
    late BuildContext inside;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: PlayerLook(
          device: DeviceClass.tv,
          child: Builder(
            builder: (context) {
              inside = context;
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    final own = NfTheme.build(device: DeviceClass.tv);
    expect(Theme.of(inside).brightness, Brightness.dark);
    expect(Theme.of(inside).colorScheme, own.colorScheme);
    expect(DefaultTextStyle.of(inside).style.color, inside.nf.colors.text1);
  });
}
