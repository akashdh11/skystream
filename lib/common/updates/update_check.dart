import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:sky_net/sky_net.dart';
import 'package:version/version.dart';

import 'package:skystream/common/updates/release.dart';

/// What came of asking whether there is a newer version (plan 6F, ruling R14).
@immutable
sealed class UpdateAnswer {
  const UpdateAnswer();
}

/// The app is the newest version, or a newer one than was published.
final class UpToDate extends UpdateAnswer {
  const UpToDate();
}

final class NewerRelease extends UpdateAnswer {
  const NewerRelease(this.release);

  final AppRelease release;
}

/// Nobody knows, for the reason [problem].
final class NoUpdateAnswer extends UpdateAnswer {
  const NoUpdateAnswer(this.problem);

  final UpdateProblem problem;
}

/// Why a check came to nothing. Each has its words in the row.
enum UpdateProblem {
  /// GitHub couldn't be reached.
  noNetwork,

  /// It was reached and didn't answer, or not in time.
  noAnswer,

  /// Its limit for this network: 60 questions an hour from one address, which a
  /// provider's customers may share.
  tooMany,

  /// An answer without a release we can read.
  unreadable,
}

/// Asks GitHub for the app's newest release.
final class UpdateCheck {
  const UpdateCheck({required this._dio, required this._own});

  /// Where the newest release stands that is no pre-release.
  static final Uri address = Uri.https(
    'api.github.com',
    '/repos/akashdh11/skystream/releases/latest',
  );

  /// How long the whole question may take, its second tries included.
  static const Duration patience = Duration(seconds: 20);

  final Dio _dio;

  /// The version that asks.
  final Version _own;

  /// It never fails, and is not to be asked more than a person or a day asks
  /// for: a request that fails is sent again twice by the client itself.
  Future<UpdateAnswer> ask() async {
    final giveUp = CancelToken();
    try {
      final response = await _dio
          .getUri<Object?>(
            address,
            cancelToken: giveUp,
            options: Options(
              // The form GitHub's guide asks clients to name, and the version
              // of it that this was written for.
              headers: {
                Headers.acceptHeader: 'application/vnd.github+json',
                'X-GitHub-Api-Version': '2022-11-28',
              },
              responseType: ResponseType.json,
            ),
          )
          .timeout(patience);
      final release = AppRelease.tryParse(response.data);
      if (release == null) {
        return const NoUpdateAnswer(UpdateProblem.unreadable);
      }
      // A pre-release is for who looks for it, also when it was published
      // without GitHub's mark for one.
      return release.version > _own && !release.isPreRelease
          ? NewerRelease(release)
          : const UpToDate();
    } on DioException catch (error) {
      return NoUpdateAnswer(_problemOf(error));
    } on Object {
      // The time is over, or the answer broke off in a way dio doesn't name.
      giveUp.cancel();
      return const NoUpdateAnswer(UpdateProblem.noAnswer);
    }
  }

  static UpdateProblem _problemOf(DioException error) {
    final response = error.response;
    if (response != null) {
      // A limit is a 403 or a 429: "x-ratelimit-remaining is 0", or a
      // Retry-After for the second, shorter limit.
      final limited =
          response.statusCode == 429 ||
          response.statusCode == 403 &&
              (response.headers.value('x-ratelimit-remaining') == '0' ||
                  retryAfterOfResponse(response) != null);
      return limited ? UpdateProblem.tooMany : UpdateProblem.noAnswer;
    }
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => UpdateProblem.noAnswer,
      // JSON that doesn't parse arrives as this, without a response.
      DioExceptionType.unknown when error.error is FormatException =>
        UpdateProblem.unreadable,
      _ when isTransientOutage(error) => UpdateProblem.noNetwork,
      _ => UpdateProblem.noAnswer,
    };
  }
}

/// When the app asks by itself after it asked at [last]: 20 to 28 hours later.
///
/// Never at a fixed hour or after a fixed time, or a hundred thousand copies
/// would ask GitHub in waves. The moment is drawn from [last] itself, so a
/// restart keeps it without a note of its own.
DateTime nextUpdateCheck(DateTime last) {
  const spread = Duration(hours: 8);
  final drawn = Random(last.millisecondsSinceEpoch)
      .nextInt(spread.inMilliseconds);
  return last.add(const Duration(hours: 20) + Duration(milliseconds: drawn));
}
