import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// Cancel tokens tied to the provider that makes a request.
extension RefCancelToken on Ref {
  /// A new [CancelToken] that is cancelled when this provider is disposed or
  /// rebuilt.
  ///
  /// Pass it to the request the provider makes, and the request ends with the
  /// provider's state instead of running on for nobody:
  ///
  /// ```dart
  /// @riverpod
  /// Future<Object?> results(Ref ref, String query) async {
  ///   final response = await ref.watch(skyDioProvider).get<dynamic>(
  ///     '/search',
  ///     queryParameters: {'q': query},
  ///     cancelToken: ref.cancelToken(),
  ///   );
  ///   return response.data;
  /// }
  /// ```
  ///
  /// An auto-dispose provider is disposed when its last listener leaves, for
  /// example when the screen that watched it is left. Riverpod also disposes a
  /// provider before it rebuilds, because a provider it watches changed or
  /// because it was invalidated, so the request of the build before is
  /// cancelled then too. A cancelled request fails with a `DioException` of
  /// type `DioExceptionType.cancel`.
  ///
  /// Each call gives a token of its own, so that a provider that makes several
  /// requests can cancel them one by one. All of them are cancelled with the
  /// provider. A token that the provider's own code has cancelled by then is
  /// left as it is, with its own reason: cancelling it again would have dio log
  /// a warning in debug builds.
  ///
  /// Call it while the provider is current: before the first `await` of
  /// `build`, or after checking `ref.mounted`. Once the provider has been
  /// rebuilt or disposed, the call throws an `UnmountedRefException`.
  ///
  /// Each call registers an `onDispose` callback, which lives until the
  /// provider is next rebuilt or disposed. Call it in `build`. In the methods of
  /// a keep-alive notifier, which can run many times between two rebuilds, each
  /// call would add one more, so give the requests made there a `CancelToken`
  /// of their own instead.
  ///
  /// The app's client shares one network call between identical GET requests
  /// that are in flight together (`CoalescingInterceptor`). Cancelling stays
  /// per request there: the shared call goes on while another request still
  /// waits for it, and is cancelled only when every request that waits for it
  /// has cancelled.
  CancelToken cancelToken() {
    final token = CancelToken();
    onDispose(() {
      if (!token.isCancelled) {
        token.cancel();
      }
    });
    return token;
  }
}
