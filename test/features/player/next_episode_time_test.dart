/// When the next episode's links are asked for.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/next_episode_time.dart';

void main() {
  const minute = Duration(minutes: 1);

  test('after four fifths of the episode, or 45 s before credits that begin '
      'sooner', () {
    expect(nextLinksFrom(minute * 60), minute * 48);
    expect(nextLinksFrom(minute * 60, outro: minute * 55), minute * 48);
    expect(
      nextLinksFrom(minute * 60, outro: minute * 40),
      minute * 40 - kNextLinksOutroLead,
    );
  });

  test('and again two minutes before the end, in a short episode in its last '
      'tenth', () {
    expect(nextLinksAgainFrom(minute * 60), minute * 58);
    expect(nextLinksAgainFrom(minute * 22), minute * 20);
    expect(nextLinksAgainFrom(minute * 10), minute * 9);
  });

  test('45 s before the credits, when they begin earlier than that', () {
    const lead = Duration(seconds: 45);
    for (final (outro, from) in [
      (minute * 55, minute * 55 - lead),
      (minute * 58, minute * 58 - lead),
      (minute * 59, minute * 58),
    ]) {
      expect(nextLinksAgainFrom(minute * 60, outro: outro), from);
    }
  });
}
