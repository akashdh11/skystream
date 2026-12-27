// providerFailureCause: what a provider failed with, out of the
// ProviderExceptions Riverpod wraps it in, one for each provider it is
// rethrown through. The exceptions are Riverpod's own, from providers that
// fail: their constructor is Riverpod's to call.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/riverpod/provider_failure.dart';

void main() {
  test('an error wrapped in ProviderExceptions two deep gives the inner '
      'error', () {
    final inner = StateError('no support folder at /secret/path');
    // An Error, which Riverpod never retries: no timer is left.
    final failing = Provider<int>((ref) => throw inner);
    final over = Provider<int>((ref) => ref.watch(failing) + 1);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    Object? read;
    try {
      container.read(over);
    } on Object catch (error) {
      read = error;
    }
    expect(
      read,
      isA<ProviderException>().having(
        (outer) => outer.exception,
        'exception',
        isA<ProviderException>().having(
          (wrapped) => wrapped.exception,
          'exception',
          same(inner),
        ),
      ),
      reason: 'two deep: rethrown through the provider over it',
    );
    expect(providerFailureCause(read!), same(inner));
  });

  test('a plain error is returned as is', () {
    final error = StateError('not a provider');
    expect(providerFailureCause(error), same(error));
    const exception = FormatException('nor this');
    expect(providerFailureCause(exception), same(exception));
  });
}
