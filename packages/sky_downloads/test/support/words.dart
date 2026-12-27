import 'package:sky_downloads/sky_downloads.dart';

/// A verdict in a few words.
String inWords(Verdict verdict) => switch (verdict) {
  TheFilm(:final size, :final ranges) =>
    'the film, ${size ?? '?'}${ranges ? ', ranges' : ''}',
  AnotherFilm(:final size, :final ranges) =>
    'another film, $size${ranges ? ', ranges' : ''}',
  ToCompare(:final from, :final ranges) =>
    'compare from $from${ranges ? ', ranges' : ''}',
  AskAgain(from: null) => 'ask without a range',
  AskAgain(:final from) => 'ask from $from',
  Refused(:final inCompany) => inCompany ? 'refused in company' : 'refused',
  BotCheck() => 'bot check',
  PlaylistInstead() => 'playlist',
  TryAgain(:final why) => 'again: ${why.name}',
};
