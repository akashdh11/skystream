/// Whether a link can be saved (plan 5B, R11).
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_downloads/sky_downloads.dart' show StreamWish;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;

/// What a check found.
@immutable
final class LinkAnswer {
  const LinkAnswer({
    this.problem,
    this.bytes,
    this.isStream = false,
    this.wantsCheck = false,
  });

  /// Why the link can't be saved, or null when it can.
  final DownloadProblem? problem;

  /// How large the film is, when that is known.
  final int? bytes;

  /// Whether the link leads to a stream: many small parts that a list names.
  /// Nobody says how large they are together, so [bytes] is a guess then.
  final bool isStream;

  /// Whether its site wants a bot check passed first, and more isn't known: only
  /// for one that was asked quietly.
  final bool wantsCheck;

  @override
  bool operator ==(Object other) =>
      other is LinkAnswer &&
      other.problem == problem &&
      other.bytes == bytes &&
      other.isStream == isStream &&
      other.wantsCheck == wantsCheck;

  @override
  int get hashCode => Object.hash(problem, bytes, isStream, wantsCheck);

  @override
  String toString() => [
    'LinkAnswer(${problem?.name}, $bytes',
    if (isStream) ', a stream',
    if (wantsCheck) ', wants a check',
    ')',
  ].join();
}

/// Finds out whether a link can be saved.
abstract interface class LinkCheck {
  /// Asks for [link]. With [inCompany] another film from its site is on its way:
  /// a refusal is no news then, since some sites give one film at a time.
  ///
  /// Of a stream the size of what would be saved is told: by [wish], where the
  /// download has one already, else by the person's choice as it is now, with
  /// [room] for so many bytes.
  ///
  /// [quietly] is for a link that nobody has picked yet: a bot check of its site is
  /// not tried then, which can open a page over the app
  /// ([LinkAnswer.wantsCheck]). A site that says nothing counts as a busy one, and
  /// is never asked for two things at once.
  Future<LinkAnswer> ask(
    StreamResult link, {
    required bool inCompany,
    int? room,
    StreamWish? wish,
    bool quietly = false,
    required CallScope scope,
  });
}
