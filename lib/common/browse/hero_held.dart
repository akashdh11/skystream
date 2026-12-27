import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'hero_held.g.dart';

/// Whether a person stopped the hero with its pause: Home's and Explore's
/// alike, as who wants the one to stand still wants the other to.
///
/// It holds until they start one again, or the app is closed (plan 7C, R7). So
/// it isn't in a page's storage, which goes when memory runs short: the hero of
/// a small phone would move again by itself.
///
/// A hero reads it as it is built, and keeps its own state from there: only one
/// of them is on the screen at a time.
@Riverpod(keepAlive: true)
class HeroHeld extends _$HeroHeld {
  @override
  bool build() => false;

  /// The person stopped a hero, or started it.
  void remember({required bool isHeld}) => state = isHeld;
}
