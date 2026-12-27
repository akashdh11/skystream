import 'dart:async' show Timer;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;

part 'providers_unread.g.dart';

/// How long a list that is read again by itself has for coming right, before
/// anybody says that it can't be read: longer than the rest before the second
/// read, so one failure alone is never seen.
const _aMoment = Duration(milliseconds: 500);

/// Whether the person's providers can't be read, and never were: nobody knows
/// then which ones they have.
@riverpod
class ProvidersUnread extends _$ProvidersUnread {
  Timer? _moment;

  @override
  bool build() {
    ref
      ..onDispose(_endMoment)
      ..listen(searchableProvidersProvider, (_, next) => state = _isIt(next));
    return _isIt(ref.read(searchableProvidersProvider));
  }

  bool _isIt(AsyncValue<SearchableProviders> list) {
    if (list.value != null || !list.hasError) {
      _endMoment();
      return false;
    }
    // Once it has been said it stands until the list is there.
    if ((stateOrNull ?? false) || !list.isLoading) {
      _endMoment();
      return true;
    }
    _moment ??= Timer(_aMoment, () => state = true);
    return false;
  }

  void _endMoment() {
    _moment?.cancel();
    _moment = null;
  }
}
