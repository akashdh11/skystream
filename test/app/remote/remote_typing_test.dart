// A text that is typed on a phone while no field here waits for one: Search
// opens for it, with the cursor in its field, whatever stood there before.
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusMemory;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/remote/remote_overrides.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/search/search_field_call.dart'
    show searchFieldCallProvider;
import 'package:skystream/features/remote/application/remote_app.dart';
import 'package:skystream/features/remote/data/field_typer.dart';
import 'package:skystream/features/remote/domain/remote_message.dart'
    show FieldNews;
import 'package:skystream/features/search/presentation/search_screen.dart';

import '../../support/pump_router_app.dart';

void main() {
  for (final preset in [
    FormFactorPreset.tv,
    FormFactorPreset.desktop,
    FormFactorPreset.phonePortrait,
  ]) {
    testWidgets('it goes into the field of Search (${preset.name})', (
      tester,
    ) async {
      final app = await pumpRouterApp(
        tester,
        preset: preset,
        overrides: remoteOverrides(),
      );
      final heard = <FieldNews>[];
      final typer = FieldTyper(onChange: heard.add)..start();
      addTearDown(typer.stop);
      final RemoteApp here = app.container.read(remoteAppProvider);
      final field = find.descendant(
        of: find.byType(SearchScreen),
        matching: find.byType(EditableText),
      );
      String text() => tester.widget<EditableText>(field).controller.text;

      // From another tab.
      here.openSearchField();
      await tester.pumpAndSettle();
      expect(heard.last.isOpen, isTrue);
      expect(typer.type('glass', isDone: false), isTrue);
      await tester.pumpAndSettle();
      expect(text(), 'glass');
      expect(app.container.read(searchFieldCallProvider), isFalse);
      // What is for one field alone.
      final number = heard.last.number;
      expect(typer.type('gl', isDone: false, only: number - 1), isFalse);
      expect(text(), 'glass');
      expect(typer.type('glass', isDone: false, only: number), isTrue);

      // While Search shows and something else in it has the focus, and after a
      // tab between that was left there.
      for (final leaves in [false, true]) {
        final page = tester.element(find.byType(SearchScreen));
        expect(
          FocusEngine.of(page)
              .focusStop(FocusMemory.routeKeyOf(page), 'search-extensions'),
          isTrue,
        );
        await tester.pumpAndSettle();
        expect(heard.last.isOpen, isFalse);
        if (leaves) {
          app.container
              .read(appNavigatorProvider)
              .openTab(AppDestination.library);
          await tester.pumpAndSettle();
        }
        here.openSearchField();
        await tester.pumpAndSettle();
        expect(heard.last.isOpen, isTrue, reason: 'left: $leaves');
        expect(typer.type('harbor $leaves', isDone: false), isTrue);
        await tester.pumpAndSettle();
        expect(text(), 'harbor $leaves');
      }
    });
  }
}
