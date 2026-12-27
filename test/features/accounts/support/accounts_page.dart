// Settings' Accounts page with the four services on it (plan 6E, task 6E-7), and TMDB
// (batch 2, part B), over sign-ins that a test changes and the services in the network's
// place.
import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfToastHost;
import 'package:sky_data/sky_data.dart' show TmdbEndpoints;
import 'package:sky_net/sky_net.dart' show DohSettings;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, preferencesProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbEndpointsProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohSettingsProvider, skyDioProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_clients.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider, traktClientSecretProvider;
import 'package:skystream/features/accounts/accounts.dart' show trackerRow;
import 'package:skystream/features/accounts/application/accounts_providers.dart'
    show trackerReportsProvider;
import 'package:skystream/features/accounts/application/tracker_reports.dart';
import 'package:skystream/features/accounts/application/tracker_teller.dart';
import 'package:skystream/features/accounts/presentation/service_page.dart'
    show servicePageProvider;
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage;

import '../../../app/support/test_preferences.dart';
import '../../../support/app_golden.dart';
import 'code_service.dart';
import 'reports_rig.dart' show StandInSession;

/// The page, and all that stands behind it.
final class AccountsPage {
  AccountsPage(this.tester);

  final WidgetTester tester;

  final Map<SignInService, StandInSession> sessions = {
    for (final tracker in Tracker.values) tracker: StandInSession(),
    TitleAccount.tmdb: StandInSession(),
  };
  final CodeService trakt = CodeService(Tracker.trakt);
  final CodeService simkl = CodeService(Tracker.simkl);
  final TmdbPages tmdb = TmdbPages();

  /// What MyAnimeList and AniList answer, and whether nothing comes from there.
  CodeReply toCode = CodeService(Tracker.trakt).allowed();
  bool down = false;

  /// Each page that the app's own browser showed, and what somebody does there:
  /// the address it goes on to, or null when they close it.
  final List<Uri> shown = [];
  Future<Uri?> Function(Uri page) atPage = (_) async => null;

  /// The queue, with nothing in it.
  late final TrackerReports reports = TrackerReports(
    readKept: () async => null,
    keep: (_) async {},
    session: (tracker) => sessions[tracker]!,
    teller: TrackerTeller(
      session: (tracker) => sessions[tracker]!,
      trakt: () => throw StateError('nobody is told here'),
      simkl: () => throw StateError('nobody is told here'),
      mal: () => throw StateError('nobody is told here'),
      aniList: () => throw StateError('nobody is told here'),
    ),
    networkReturns: () => const Stream.empty(),
  );

  /// Shows it. Without [ids] the build has no service's id, and no key for TMDB.
  Future<void> open({
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    double textScale = 1,
    Locale? locale,
    bool ids = true,
    bool dns = false,
  }) async {
    final prefs = await testPreferences(const {'doh_enabled': false});
    addTearDown(reports.close);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final id = ids ? 'app' : '';
    await pumpAppScreen(
      tester,
      SettingsPlacePage(
        tree: SettingsTree([
          [
            SettingsSection(
              id: 'accounts',
              title: (_) => 'Accounts',
              line: (_, _) => '',
              icon: trackerRow(Tracker.trakt).icon,
              page: SettingsPageSpec(
                id: 'accounts',
                title: (_) => 'Accounts',
                groups: [
                  SettingsGroup(
                    id: 'tracking',
                    rows: [
                      for (final each in Tracker.values) trackerRow(each),
                      trackerRow(TitleAccount.tmdb),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ]),
        place: SettingsPlace.tryParse('accounts')!,
        onGo: (_) {},
      ),
      preset: preset,
      locale: locale,
      around: (navigator) => NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: navigator,
      ),
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        dataReadyProvider.overrideWith((ref) async {}),
        dohSettingsProvider.overrideWithValue(DohSettings(enabled: dns)),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +50'),
        skyDioProvider.overrideWithValue(Dio()..httpClientAdapter = _Net(this)),
        traktClientIdProvider.overrideWithValue(id),
        traktClientSecretProvider.overrideWithValue('stand-in'),
        simklClientIdProvider.overrideWithValue(id),
        simklOldClientIdProvider.overrideWithValue(id),
        malClientIdProvider.overrideWithValue(id),
        malClientSecretProvider.overrideWithValue('stand-in'),
        aniListClientIdProvider.overrideWithValue(id),
        tmdbAccountKeyProvider.overrideWithValue(id),
        tmdbEndpointsProvider.overrideWithValue(
          const TmdbEndpoints(api: 'https://tmdb.example/3'),
        ),
        for (final MapEntry(:key, :value) in sessions.entries)
          trackerSessionProvider(key).overrideWithValue(value),
        trackerReportsProvider.overrideWithValue(reports),
        servicePageProvider.overrideWithValue((
          context, {
          required service,
          required page,
          required redirect,
          required tv,
        }) {
          shown.add(page);
          return atPage(page);
        }),
      ],
    );
    await tester.pumpAndSettle();
    _isTv = preset.isTv;
  }

  bool _isTv = false;

  /// Presses [service]'s row, with the remote on a TV.
  Future<void> press(SignInService service) async {
    if (!_isTv) {
      await tester.tap(find.text(service.title));
      return;
    }
    final stop = 'settings-accounts.${service.storedName}';
    for (var i = 0; i < 6 && focusedStopId() != stop; i++) {
      await _key('D');
    }
    expectFocus(stop);
    await _key('O');
  }

  Future<void> _key(String key) => pressKeys(tester, key);

  /// Presses it, and waits until nothing moves any more.
  Future<void> connect(SignInService service) async {
    await press(service);
    await tester.pumpAndSettle();
  }

  bool isIn(SignInService service) =>
      sessions[service]!.account == TrackerAccount.connected;
}

/// [press] of `sky_test`, which [AccountsPage.press] hides.
const pressKeys = press;

final class _Net implements HttpClientAdapter {
  _Net(this._page);

  final AccountsPage _page;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final host = options.uri.host;
    if (host == 'tmdb.example') return _page.tmdb.answer(options);
    for (final service in [_page.trakt, _page.simkl]) {
      if (host.contains(service.tracker.name)) {
        return service.fetch(options, requestStream, cancelFuture);
      }
    }
    if (!const {'myanimelist.net', 'anilist.co'}.contains(host)) {
      throw StateError('${options.method} to $host');
    }
    if (_page.down) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'no network',
      );
    }
    if (options.method == 'HEAD') return ResponseBody.fromString('', 403);
    final answer = _page.toCode;
    return ResponseBody.fromString(
      jsonOf(answer),
      answer.status,
      headers: {
        Headers.contentTypeHeader: [
          answer.body is String ? 'text/html' : Headers.jsonContentType,
        ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// TMDB for a sign-in, in the network's place: it gives a page to allow the app on, and
/// says to each question whether somebody has.
final class TmdbPages {
  /// Whether somebody has allowed the app on the page that was given last.
  bool isAllowed = false;

  /// What it says next, before its own answers: a status, and TMDB's code beside it.
  final List<(int, int)> next = [];

  /// What it was asked: a method and a path each, and nothing of what they carry.
  final List<String> asked = [];

  int _pages = 0;

  /// The page that was given last.
  String get page => 'https://www.themoviedb.org/authenticate/standin$_pages';

  /// The same as somebody would type it.
  String get address => 'www.themoviedb.org/authenticate/standin$_pages';

  /// How often it was asked whether somebody has allowed the app.
  int get asks => asked.where((one) => one.endsWith('session/new')).length;

  ResponseBody answer(RequestOptions options) {
    asked.add('${options.method} ${options.uri.path}');
    final (status, body) = next.isNotEmpty
        ? _said(next.removeAt(0))
        : options.uri.path.endsWith('token/new')
        ? (200, {'success': true, 'request_token': 'standin${++_pages}'})
        : isAllowed
        ? (200, {'success': true, 'session_id': 'a stand-in'})
        : _said((401, 17));
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  static (int, Map<String, Object>) _said((int, int) what) => (
    what.$1,
    {'success': false, 'status_code': what.$2, 'status_message': 'No.'},
  );
}
