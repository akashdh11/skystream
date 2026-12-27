/// What a person reads of a service's answer.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/accounts/service_answer_text.dart';
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

void main() {
  final l10n = AppLocalizationsEn();

  test('a pause is told in minutes as long as anybody waits for it', () {
    for (final (pause, said) in const [
      (Duration(seconds: 20), 'Try again in a minute.'),
      (Duration(seconds: 61), 'Try again in 2 minutes.'),
      (Duration(hours: 2), 'Try again in 120 minutes.'),
      (Duration(hours: 9), 'Try again later.'),
      (null, 'Try again later.'),
    ]) {
      expect(
        serviceSilentText(
          l10n,
          'SubSource',
          ServiceNotChecked(ServiceSilence.tooOften, retryAfter: pause),
        ),
        'SubSource asks for a pause. $said',
      );
    }
  });

  test('the way round a network is named only where it is still there', () {
    const blocked = ServiceNotChecked(ServiceSilence.blocked);
    expect(
      serviceSilentText(l10n, 'SubDL', blocked, dns: true),
      contains('DNS over HTTPS'),
    );
    expect(
      serviceSilentText(l10n, 'SubDL', blocked),
      isNot(contains('DNS over HTTPS')),
    );
  });
}
