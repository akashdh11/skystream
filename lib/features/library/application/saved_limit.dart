/// How far the person has come in one of Library's grids (plan 5A, 5A-R18 and
/// 5A-R19).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show LibraryTab;

part 'saved_limit.g.dart';

/// How many titles a grid of Library's begins with, and how many more it gets
/// each time the person comes near its end.
const int kSavedPage = 120;

/// How many titles the grid of a tab shows at most.
///
/// It lives as long as the app, so that a person who comes back finds the place
/// they had scrolled to.
@Riverpod(keepAlive: true)
class SavedLimit extends _$SavedLimit {
  @override
  int build(LibraryTab tab) => kSavedPage;

  /// Makes room for one more page.
  void grow() => state += kSavedPage;
}
