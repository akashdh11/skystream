import 'package:dio/dio.dart';
import 'package:sky_net/sky_net.dart' show ClearanceHook;

import '../../core/network/clearance/clearance.dart';

/// The app's bot-check clearances, for the HTTP client: [ClearanceHook] over
/// v2's `Clearance.instance`, the one store and solver every client and every
/// extension kind shares.
///
/// It holds nothing of its own. `ready` is `Clearance.init`, which loads the
/// saved clearances, and which the app also starts at launch; calling it again
/// gives the same loading. `interceptorFor` is `Clearance.interceptorFor`, which
/// gives no interceptor until `init` has built the solver. A client asks again
/// request by request (`ClearanceGate`), so one that was built before then
/// still gets its clearances.
///
/// `ready` completes later than [ClearanceHook.ready] says, "when the saved
/// clearances are loaded": `Clearance.init` loads them, builds the solver, and
/// then waits for `Clearance.fitToBrowser`, which asks the platform about its
/// browser. `interceptorFor` gives an interceptor as soon as the solver is
/// built, so while those platform calls run, the hook already has an
/// interceptor and `ready` is still pending.
///
/// The interceptor is v2's `ClearanceInterceptor`, and it keeps to what
/// [ClearanceHook.interceptorFor] asks of an interceptor: the answers it puts in
/// place of a response keep the request's response type, so a request of
/// `ResponseType.bytes`, the shared call of coalesced requests, is answered with
/// bytes; and a request it sends again keeps its `extra`. Tests pin both.
///
/// This file imports `clearance.dart`, one of the files the player imports, and
/// leaves `lib/core/network/clearance/*` as it is.
class AppClearanceHook implements ClearanceHook {
  const AppClearanceHook();

  @override
  Future<void> ready() => Clearance.instance.init();

  @override
  Interceptor? interceptorFor(Dio dio) =>
      Clearance.instance.interceptorFor(dio);
}
