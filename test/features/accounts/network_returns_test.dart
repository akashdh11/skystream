import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/accounts/application/network_returns.dart';

void main() {
  test('says when there is a network again, or another one, and not how things '
      'stand or what is said twice', () async {
    const wifi = ConnectivityResult.wifi;
    const mobile = ConnectivityResult.mobile;
    const none = ConnectivityResult.none;
    final results = StreamController<List<ConnectivityResult>>();
    var returns = 0;
    final heard = networkReturns(results.stream).listen((_) => returns++);
    for (final (result, after) in [
      ([wifi], 0),
      ([wifi], 0),
      ([none], 0),
      (<ConnectivityResult>[], 0),
      ([mobile], 1),
      ([mobile, wifi], 2),
      ([wifi, mobile], 2),
      ([none], 2),
      ([wifi], 3),
    ]) {
      results.add(result);
      await pumpEventQueue();
      expect(returns, after, reason: '$result');
    }
    await heard.cancel();
    await results.close();
  });
}
