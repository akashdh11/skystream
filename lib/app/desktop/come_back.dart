import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show writeFileAtomically;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show WindowFrame;
import 'package:skystream/app/desktop/two_windows.dart' show WindowStand;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// The file in the support folder in which an app that starts itself again
/// leaves for the new one where it was.
const String kComeBackFile = 'come_back.json';

/// How old it can be. The new app starts seconds after it was written.
const Duration kComeBackLimit = Duration(minutes: 1);

/// How the app's window stood.
typedef ComeBackWindow = ({WindowStand stand, bool isMinimized});

/// Where the app was as it started itself again (`graphics_loss.dart`), for the
/// new one to go on there. What nobody knows is null.
///
/// It goes through a file, since every program can read another one's command
/// line. The [page] can hold the address that a provider lists a title by, so
/// none of this is logged.
final class ComeBack {
  const ComeBack({this.page, this.profile, this.window});

  /// The location of the page that was open.
  final Uri? page;

  /// Who was there: the id of the profile that somebody had opened.
  final String? profile;

  final ComeBackWindow? window;

  /// Writes it into [support].
  Future<void> leaveIn(Directory support) => writeFileAtomically(
    _fileIn(support),
    jsonEncode({
      'at': clock.now().toUtc().toIso8601String(),
      'page': ?page?.toString(),
      'profile': ?profile,
      if (window case (:final stand, :final isMinimized))
        'window': {
          if (stand.frame case final it?)
            'frame': [it.x, it.y, it.width, it.height],
          'maximized': stand.maximized,
          'fullscreen': stand.fullscreen,
          'minimized': isMinimized,
        },
    }),
  );

  /// Takes what lies in [support], so that nobody finds it again. Null in an app
  /// that somebody has started, which begins as ever: only [isWanted] says that
  /// it comes in place of another one. That one may have left nothing, or
  /// nothing that can be read. It never throws.
  static Future<ComeBack?> takeFrom(
    Directory support, {
    required bool isWanted,
  }) async {
    var left = const ComeBack();
    final file = _fileIn(support);
    try {
      if (await file.exists()) {
        final text = await file.readAsString();
        await file.delete();
        if (isWanted) left = _read(text);
      }
    } on Object catch (error) {
      talker.warning(
        'Come back: what the app left could not be taken '
        '(${error.runtimeType})',
      );
    }
    return isWanted ? left : null;
  }

  static File _fileIn(Directory support) =>
      File(p.join(support.path, kComeBackFile));

  static ComeBack _read(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return const ComeBack();
    }
    if (json is! Map<String, Object?>) return const ComeBack();
    final at = switch (json['at']) {
      final String at => DateTime.tryParse(at),
      _ => null,
    };
    if (at == null || clock.now().difference(at).abs() > kComeBackLimit) {
      return const ComeBack();
    }
    return ComeBack(
      page: switch (json['page']) {
        final String page when page.startsWith('/') => Uri.tryParse(page),
        _ => null,
      },
      profile: switch (json['profile']) {
        final String profile => profile,
        _ => null,
      },
      window: switch (json['window']) {
        {
              'maximized': final bool maximized,
              'fullscreen': final bool fullscreen,
              'minimized': final bool isMinimized,
            } &&
            final Map<String, Object?> window =>
          (
            stand: (
              frame: switch (window['frame']) {
                [final int x, final int y, final int width, final int height]
                    when width > 0 && height > 0 =>
                  WindowFrame(x: x, y: y, width: width, height: height),
                _ => null,
              },
              maximized: maximized,
              fullscreen: fullscreen,
            ),
            isMinimized: isMinimized,
          ),
        _ => null,
      },
    );
  }
}
