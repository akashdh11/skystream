// A newer version of the app and its file, as a test says they are.
import 'dart:io';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:skystream/common/updates/app_update.dart';
import 'package:skystream/common/updates/release.dart';
import 'package:skystream/common/updates/update_check.dart';
import 'package:skystream/common/updates/update_download.dart';
import 'package:skystream/common/updates/update_file.dart';

/// The release [tag] with [files], a file for every Android device unless given.
AppRelease releaseOf(
  String tag, {
  String notes = '## Changes\n- Faster search\n- [A link](https://a.example)',
  List<ReleaseFile>? files,
}) => AppRelease(
  tag: tag,
  version: versionOfTag(tag)!,
  page: Uri.parse('https://github.example/releases/$tag'),
  notes: notes,
  files:
      files ??
      [
        ReleaseFile(
          name: 'skystream-android-universal.apk',
          address: Uri.parse('https://github.example/$tag.apk'),
          size: 85000000,
        ),
      ],
);

/// What the app knows of a newer version.
final class FakeUpdates {
  /// What it knows from the start.
  FakeUpdates({UpdateState state = const UpdateState()}) : _state = state;

  /// A device that fetches the file itself, on which [release] is newer.
  FakeUpdates.newer(AppRelease release)
    : _state = UpdateState(
        checkedAt: DateTime(2026, 12, 22, 9),
        newer: release.tag,
        release: release,
      );

  final UpdateState _state;

  /// What GitHub says when it is asked: [published], or that this is the newest
  /// version. With [problem] it says nothing, and what was known stays.
  AppRelease? published;
  UpdateProblem? problem;
  int checks = 0;

  /// What was fetched, by the names of the files.
  final List<String> fetched = [];

  /// What the way to the installer comes to, and how often it was taken. After
  /// [InstallAnswer.gone] the file is no longer there.
  InstallAnswer installs = InstallAnswer.begun;
  int installed = 0;

  late _Update _update;
  late _Download _download;

  /// The state of the download, as if it had gone on.
  set file(UpdateFile file) => _download.state = file;

  /// Says that [release] is newer, as a check of the app's own does.
  void find(AppRelease release) => _update.state = UpdateState(
    checkedAt: DateTime(2026, 12, 22, 9),
    newer: release.tag,
    release: release,
  );

  /// The app on a device that fetches the file itself, or with [byBrowser] on
  /// one whose browser does.
  List<Override> overrides({bool byBrowser = false}) => [
    appUpdatesOfferedProvider.overrideWithValue(true),
    appFetchesUpdatesProvider.overrideWithValue(!byBrowser),
    updateTargetProvider.overrideWith(
      (ref) async =>
          byBrowser ? const NoFileTarget() : const AndroidTarget(['arm64-v8a']),
    ),
    appUpdateProvider.overrideWith(() => _update = _Update(this)),
    updateDownloadProvider.overrideWith(() => _download = _Download(this)),
  ];

  static final UpdateFileReady _readyFor31 = UpdateFileReady(
    'v3.1.0',
    File('/none/update.apk'),
  );

  /// The file of v3.1.0, there and whole.
  static UpdateFileReady get ready => _readyFor31;
}

class _Update extends AppUpdate {
  _Update(this._fake);

  final FakeUpdates _fake;

  @override
  UpdateState build() => _fake._state;

  @override
  Future<UpdateAnswer> check() async {
    _fake.checks++;
    if (_fake.problem case final problem?) {
      state = UpdateState(
        checkedAt: state.checkedAt,
        newer: state.newer,
        release: state.release,
        problem: problem,
      );
      return NoUpdateAnswer(problem);
    }
    final published = _fake.published;
    state = UpdateState(
      checkedAt: DateTime(2026, 12, 22, 10),
      newer: published?.tag,
      release: published,
    );
    return published == null ? const UpToDate() : NewerRelease(published);
  }
}

class _Download extends UpdateDownload {
  _Download(this._fake);

  final FakeUpdates _fake;

  @override
  UpdateFile build() => const NoUpdateFile();

  @override
  Future<void> fetch(String tag, ReleaseFile file) async {
    _fake.fetched.add(file.name);
    state = UpdateFileComing(tag, 0);
  }

  @override
  Future<InstallAnswer> install(String tag) async {
    _fake.installed++;
    if (_fake.installs == InstallAnswer.gone) state = const NoUpdateFile();
    return _fake.installs;
  }
}
