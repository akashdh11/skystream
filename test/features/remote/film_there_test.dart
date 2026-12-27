// What the bar over the phone's navigation is told: the film on the device that
// the phone steers, a moment after somebody wants to know, and no gap between two
// episodes.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/remote/application/film_there.dart';
import 'package:skystream/features/remote/application/remote_providers.dart';
import 'package:skystream/features/remote/application/remote_session.dart';

import 'support/remote_pages.dart';

void main() {
  void under(
    FakeSession session,
    void Function(ProviderContainer container, FakeAsync time) body, {
    bool isSteered = false,
  }) => fakeAsync((time) {
    final container = ProviderContainer(
      overrides: [
        isSteeredProvider.overrideWithValue(isSteered),
        remoteSessionProvider.overrideWith(() => session),
      ],
    );
    container.listen(filmThereProvider, (_, _) {});
    body(container, time);
    container.dispose();
    expect(time.pendingTimers, isEmpty);
  });

  test('it comes a moment after the first page, with its device', () {
    final session = FakeSession(playingRemote);
    under(session, (container, time) {
      time.elapse(const Duration(seconds: 2));
      expect(container.read(filmThereProvider), isNull);
      expect(session.done, isEmpty, reason: 'nobody is asked at the start');
      time.elapse(const Duration(seconds: 1));
      final film = container.read(filmThereProvider)!;
      expect(film.name, 'Glass Harbor');
      expect(film.deviceName, 'Living room TV');
      expect(session.watches, 1);
    });
  });

  test('it stays between two episodes and over a short break of the line, and '
      'goes when nothing comes', () {
    final session = FakeSession(playingRemote);
    under(session, (container, time) {
      time.elapse(const Duration(seconds: 3));
      for (final gap in [
        connected(),
        RemoteSessionState(device: pairedTv, link: RemoteLink.connecting),
      ]) {
        session.becomes(gap);
        time.elapse(const Duration(seconds: 2));
        expect(container.read(filmThereProvider)?.name, 'Glass Harbor');
        session.becomes(playingRemote);
        time.elapse(const Duration(seconds: 5));
        expect(container.read(filmThereProvider)?.name, 'Glass Harbor');
      }
      session.becomes(connected());
      time.elapse(const Duration(seconds: 3));
      expect(container.read(filmThereProvider), isNull);
    });
  });

  test('a TV and a computer ask nobody', () {
    final session = FakeSession(playingRemote);
    under(session, isSteered: true, (container, time) {
      time.elapse(const Duration(minutes: 1));
      expect(container.read(filmThereProvider), isNull);
      expect(session.done, isEmpty);
    });
  });
}
