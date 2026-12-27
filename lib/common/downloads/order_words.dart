/// What the system's notifications say of a download: iOS shows the words by
/// itself, and Android's engine without a screen shows the name of them (plans
/// 5B, R21, and 5C, R3).
library;

import 'dart:math';

import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:sky_data/sky_data.dart' show DownloadEpisode, DownloadRecord;
import 'package:sky_downloads/sky_downloads.dart' show OrderWords;
import 'package:skystream/common/downloads/download_text.dart' show cutName;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How many letters of a name the system gets. It cuts by itself, but a site can
/// give a name that is a whole page.
const int _longestName = 100;

/// What the system says of the download [record], in the app's language.
///
/// iOS shows which episode it is under the name of the show. Android's engine
/// keeps the name alone, so the episode has to stand in it: [isNameWhole].
OrderWords orderWordsFor(
  AppLocalizations l10n,
  DownloadRecord record, {
  bool isNameWhole = false,
}) {
  final episode = switch (record.episode) {
    final episode? => _episodeIn(l10n, episode),
    null => '',
  };
  String said(String what) => episode.isEmpty ? what : '$episode · $what';
  return OrderWords(
    name: isNameWhole && episode.isNotEmpty
        ? _nameWith(episode, record)
        : cutName(record.title.title, _longestName),
    running: said(l10n.libraryNoticeRunning),
    finished: said(l10n.libraryNoticeFinished),
    stopped: said(l10n.libraryNoticeStopped),
  );
}

/// "The Long Road S2 E5", or "The Long Road: Finale" for one without a number.
/// It is the name of the show that is cut.
String _nameWith(String episode, DownloadRecord record) {
  final DownloadEpisode(episode: number, :numberIsPlace) = record.episode!;
  final between = number <= 0 || numberIsPlace ? ': ' : ' ';
  // One letter is for the sign that it was cut.
  final room = _longestName - 1 - episode.characters.length - between.length;
  return '${cutName(record.title.title, max(room, _longestName ~/ 2))}'
      '$between$episode';
}

String _episodeIn(AppLocalizations l10n, DownloadEpisode episode) {
  final DownloadEpisode(:season, episode: number, :numberIsPlace) = episode;
  if (number <= 0 || numberIsPlace) return cutName(episode.name, _longestName);
  return season > 0
      ? l10n.playerSeasonEpisode(season, number)
      : l10n.playerEpisodeNumber(number);
}
