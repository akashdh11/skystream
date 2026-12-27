import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TitleTarget;
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;

/// The seed the app of [page] holds for [target]'s title page, taken as that
/// page takes it (plan 4A, contract 4), or null when it holds another's or
/// none.
TitleSeed? takeTitleSeed(WidgetTester tester, Type page, TitleTarget target) =>
    ProviderScope.containerOf(
      tester.element(find.byType(page).first),
      listen: false,
    ).read(titleSeedsProvider).take(target);
