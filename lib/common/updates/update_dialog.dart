import 'package:flutter/widgets.dart' show BuildContext;
import 'package:nightfall/nightfall.dart' show showNfAlert;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/updates/app_update.dart';
import 'package:skystream/common/updates/release.dart' show AppRelease;
import 'package:skystream/common/updates/update_alert.dart' show UpdateAlert;
import 'package:skystream/common/updates/update_download.dart';

part 'update_dialog.g.dart';

/// The app's one dialog about a newer version of itself (plan 6F, rulings R15
/// and R16; board "Update dialog"): the prompt opens it by itself, and the row
/// in About when a person asks.
@Riverpod(keepAlive: true)
UpdateDialog updateDialog(Ref ref) => UpdateDialog._(ref);

class UpdateDialog {
  UpdateDialog._(this._ref);

  final Ref _ref;

  /// Whether it is on the screen, where nobody needs a toast beside it.
  bool get isOpen => _isOpen;
  bool _isOpen = false;

  /// The tag it has something to say of: the one that is on its way, else the
  /// newest there is. Null when the app is up to date, as far as it knows.
  String? get subject => switch (_file) {
    UpdateFileComing(:final tag) => tag,
    _ => _ref.read(appUpdateProvider).newer,
  };

  UpdateFile get _file => _ref.read(appFetchesUpdatesProvider)
      ? _ref.read(updateDownloadProvider)
      : const NoUpdateFile();

  /// Whether it can say it now. After a start only the tag of a newer version is
  /// known, and a check has to bring its notes and files, unless its file is
  /// there already.
  bool get isReady => switch (_file) {
    UpdateFileComing() => true,
    UpdateFileReady(:final tag) when tag == subject => true,
    _ => _release?.tag == subject && subject != null,
  };

  AppRelease? get _release => _ref.read(appUpdateProvider).release;

  /// Opens it over [context], if there is something to say, and completes when
  /// it has closed. One that is open stays the only one.
  ///
  /// [unasked] is for one that comes by itself: it takes no press for its first
  /// half second, since that was meant for the page below. With [installing] the
  /// system's installer opens at once.
  Future<void> show(
    BuildContext context, {
    bool unasked = false,
    bool installing = false,
  }) async {
    final tag = subject;
    if (_isOpen || tag == null || !isReady || !context.mounted) return;
    _isOpen = true;
    try {
      await showNfAlert<void>(
        context,
        // A tap beside it is no answer.
        dismissible: false,
        builder: (_) => UpdateAlert(
          tag: tag,
          release: _release?.tag == tag ? _release : null,
          unasked: unasked,
          installing: installing,
        ),
      );
    } finally {
      _isOpen = false;
    }
  }
}
