import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridProvider;
import 'package:skystream/common/extensions/debrid_settings.dart'
    show DebridRefused, debridStandingProvider;

part 'debrid_news.g.dart';

/// The debrid service that has just said that the saved code is wrong, until a
/// title page has told it, else null (6G-R16).
///
/// It is there for as long as a title page is. What is found out while there is
/// none, by a download say, is told where that shows.
@riverpod
class DebridNews extends _$DebridNews {
  @override
  DebridProvider? build() {
    ref.listen(debridStandingProvider, (_, now) {
      state = now is DebridRefused ? now.service : null;
    });
    return null;
  }

  /// Takes the news, to tell it. False for all but the first: of several title
  /// pages that lie over one another one tells it.
  bool take() {
    if (state == null) return false;
    state = null;
    return true;
  }
}
