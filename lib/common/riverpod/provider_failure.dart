import 'package:flutter_riverpod/misc.dart' show ProviderException;

/// What a provider failed with, as its reader got it: [error] taken out of the
/// [ProviderException]s Riverpod wraps a provider's own failure in, one for
/// each provider it was rethrown through. Anything else comes back as it is.
///
/// Start-up names a failure by this one's type: a provider that could not be
/// built is warned of by what it threw, never by the wrapper.
Object providerFailureCause(Object error) {
  var cause = error;
  while (cause is ProviderException) {
    cause = cause.exception;
  }
  return cause;
}
