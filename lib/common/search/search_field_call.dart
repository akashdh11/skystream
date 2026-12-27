import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'search_field_call.g.dart';

/// Whether somebody who opened Search wants the cursor in its field: the phone
/// remote does, where a text is typed and no field waits for it, and Home's sign that
/// searches its provider.
///
/// Search answers it as soon as it shows, also over what it has found before.
@Riverpod(keepAlive: true)
final class SearchFieldCall extends _$SearchFieldCall {
  @override
  bool build() => false;

  /// Has Search put the cursor in its field. Whoever asks opens Search too.
  void ask() => state = true;

  /// Search has done it.
  void answered() => state = false;
}
