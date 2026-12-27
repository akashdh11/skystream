/// How a download is told, wherever that is: in Library, on a title's page, in
/// the dialogs both open and in a notification (plan 5B, 5B-R18). One wording for
/// each size, speed and reason. An engine without a screen uses it too, so
/// nothing here may lead to a plugin or to a store.
library;

import 'package:flutter/foundation.dart' show Unicode;
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:intl/intl.dart' show NumberFormat;
import 'package:sky_core/sky_core.dart' show DownloadProblem;
import 'package:skystream/common/l10n/byte_size.dart' show ByteSize;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How many letters of a name a sentence takes.
const int _longestName = 120;

const int _kilo = 1000;
const int _mega = 1000 * _kilo;

/// Why a download failed, or why a link can't be saved, in a few words without
/// a full stop.
String downloadProblemText(AppLocalizations l10n, DownloadProblem problem) =>
    switch (problem) {
      DownloadProblem.noSpace => l10n.libraryReasonNoSpace,
      DownloadProblem.tooLarge => l10n.libraryReasonTooLarge,
      // A site that is busy cuts a download off as a bad network does.
      DownloadProblem.noNetwork ||
      DownloadProblem.siteBusy => l10n.libraryReasonConnection,
      DownloadProblem.noPermission => l10n.libraryReasonNoAccess,
      DownloadProblem.linkExpired => l10n.libraryReasonLink,
      DownloadProblem.noLink => l10n.libraryReasonNoLink,
      DownloadProblem.debridSignIn => l10n.libraryReasonDebridSignIn,
      DownloadProblem.debridFetches => l10n.libraryReasonDebridFetch,
      DownloadProblem.debridAccount => l10n.libraryReasonDebridAccount,
      DownloadProblem.unsupported => l10n.libraryReasonUnsupported,
      DownloadProblem.other => l10n.catalogErrorUnexpected,
    };

/// What a download that waits says: why, when that is known, and that it goes
/// on by itself.
String downloadWaitText(AppLocalizations l10n, DownloadProblem? problem) =>
    switch (problem) {
      DownloadProblem.noNetwork => l10n.libraryWaitsNetwork,
      DownloadProblem.siteBusy => l10n.libraryWaitsBusy,
      DownloadProblem.linkExpired => l10n.libraryFindsLink,
      DownloadProblem.debridFetches => l10n.libraryDebridFetches,
      _ => l10n.libraryWaits,
    };

/// [name] with [most] letters at most. A site can give one that is a whole page.
String cutName(String name, int most) {
  final letters = name.trim().characters;
  return letters.length > most
      ? '${letters.take(most).toString().trimRight()}…'
      : letters.toString();
}

/// The numbers and the name of a download in the language of [AppLocalizations].
extension DownloadText on AppLocalizations {
  /// [bytes] as a person reads a size, as everywhere in the app. [isGuess] for
  /// one that is only guessed, as a stream's is: "About 1.9 GB".
  String downloadSize(int bytes, {bool isGuess = false}) => isGuess
      ? inReadingOrder(librarySizeAbout(byteSize(bytes)))
      : byteSize(bytes);

  /// How much has arrived of how much, as far as that is known, or ''. With
  /// [isGuess] nobody knows the [total] for certain.
  ///
  /// Each size keeps its own direction, and the two of them go as the page does.
  /// Kept together they would go as their first letters do, "800 MB" from left to
  /// right, and who reads from the right would read that 6.4 of 800 have come.
  String downloadArrived(int? received, int? total, {bool isGuess = false}) {
    if (total == null) return received == null ? '' : downloadSize(received);
    final say = isGuess ? libraryArrivedAbout : libraryArrived;
    return say(byteSize(received ?? 0), byteSize(total));
  }

  /// How much of [total] has arrived, in percent, never more than is true: 99 %
  /// until all of it is there.
  String downloadPercent(int received, int total) =>
      NumberFormat.percentPattern(localeName)
          .format((received * 100 ~/ total).clamp(0, 100) / 100);

  /// How fast one arrives: "640 KB/s", "3.2 MB/s", "18 MB/s".
  String downloadSpeed(int bytesPerSecond) =>
      inReadingOrder(_speed(bytesPerSecond));

  String _speed(int bytesPerSecond) {
    final kilos = (bytesPerSecond / _kilo).round();
    if (kilos < 1000) return librarySpeedKb(_whole(kilos < 0 ? 0 : kilos));
    final megas = bytesPerSecond / _mega;
    return librarySpeedMb(
      megas < 9.95 ? _tenths(megas) : _whole(megas.round()),
    );
  }

  /// How long one will still take, no more exactly than anybody can tell: "1 h
  /// 12 min", "4 min", "Under a minute".
  String downloadTimeLeft(Duration left) => inReadingOrder(_timeLeft(left));

  String _timeLeft(Duration left) {
    final minutes = left.inMinutes;
    if (minutes < 1) return libraryTimeSoon;
    if (minutes < 60) return libraryTimeMinutes(_whole(minutes));
    return libraryTimeHours(_whole(minutes ~/ 60), _whole(minutes % 60));
  }

  /// [name] as a sentence takes it, '' for none. One that would fill the screen
  /// is cut after the letter [most], and one in another script keeps the sentence
  /// round it in order.
  String downloadNameInText(String name, {int most = _longestName}) {
    final cut = cutName(name, most);
    return cut.isEmpty ? '' : '${Unicode.FSI}$cut${Unicode.PDI}';
  }

  String _whole(int number) =>
      NumberFormat.decimalPattern(localeName).format(number);

  String _tenths(double number) => NumberFormat.decimalPatternDigits(
    locale: localeName,
    decimalDigits: 1,
  ).format(number);
}
