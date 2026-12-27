// What the player knows between two videos, and what the one line over the
// picture makes of it.
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/application/player_capabilities.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/view_models/startup_facts.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

const _links = [
  StreamResult(url: 'https://a.test/1', source: 'Orbit 1080p'),
  StreamResult(url: 'https://a.test/2', source: 'Nimbus 2160p'),
];
const _second = PlayerStartupModel(sources: _links, currentIndex: 1);

const _videos = [
  TorrentFile(index: 4, name: 'Show.S01E01.mkv'),
  TorrentFile(index: 7, name: 'Show.S01E02.mkv'),
];

StartupModel _between(
  PlayerStartupModel startup, {
  PlayerStage stage = PlayerStage.playing,
  PlayerNotice? notice,
  PlayerFailure? failure,
  String? file,
  StartupCheck? check,
}) => StartupModel.of(
  factsBetween(
    PlayerViewState(
      item: MultimediaItem(title: 'Film', url: 'film', posterUrl: ''),
      capabilities: PlayerCapabilities.resolve(
        platform: TargetPlatform.windows,
        form: PlayerFormFactor.desktop,
        obeysOrientationRequests: false,
      ),
      stage: stage,
      notice: notice,
      failure: failure,
      startup: startup,
      torrentFileLabel: file,
    ),
    _l10n,
    check: check,
  ),
  _l10n,
  device: DeviceClass.desktop,
);

void main() {
  test('the line names what is tried, and nobody is needed', () {
    final model = _between(_second);
    expect(model.line, contains('Nimbus'));
    expect(model.full, isFalse);
  });

  test('a file that was picked goes before the link it is in', () {
    expect(
      _between(_second, file: 'Show.S01E02.mkv').line,
      contains('Show.S01E02.mkv'),
    );
  });

  test('what goes on with it goes before its name', () {
    expect(
      _between(_second, notice: const ReconnectingNotice()).line,
      _l10n.playerReconnecting,
    );
  });

  test('the extension is named until there are links', () {
    final asked = _between(
      const PlayerStartupModel(pluginName: 'Lumen'),
      stage: PlayerStage.resolving,
    );
    expect(asked.line, _l10n.playerGettingLinks('Lumen'));
    expect(asked.full, isFalse);
    expect(
      _between(
        const PlayerStartupModel(pluginName: 'Lumen', sources: _links),
        stage: PlayerStage.resolving,
      ).line,
      isNot(contains('Lumen')),
    );
  });

  group('the app is needed', () {
    test('to choose a file of a torrent', () {
      final model = _between(
        const PlayerStartupModel(sources: _links, files: _videos),
        stage: PlayerStage.resolving,
      );
      expect(model.phase, StartupPhase.choosing);
      expect(model.full, isTrue);
    });

    test('for a check that only a person passes', () {
      StartupModel checked({required bool person}) => _between(
        const PlayerStartupModel(pluginName: 'Lumen'),
        stage: PlayerStage.resolving,
        check: StartupCheck('a check', needsPerson: person),
      );
      expect(checked(person: false).line, 'a check');
      expect(checked(person: false).full, isFalse);
      expect(checked(person: true).phase, StartupPhase.needsYou);
      expect(checked(person: true).full, isTrue);
    });

    test('once nothing plays any more', () {
      final model = _between(
        _second,
        stage: PlayerStage.failed,
        failure: const NetworkDroppedFailure(),
      );
      expect(model.phase, StartupPhase.failed);
      expect(model.full, isTrue);
    });
  });
}
