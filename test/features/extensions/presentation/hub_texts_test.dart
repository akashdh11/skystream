// What an extension hub says (plan 6C, §4 and §6), and that a row has room for
// it: the third line has two lines on a phone of 360 dp at 100 % text, so every
// site's check and every reason must fit them, in three languages.
import 'dart:io' show File;

import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfTheme, NfTokens;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/l10n/site_check_text.dart';
import 'package:skystream/features/extensions/application/install_all.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../domain/support/hub_shelf.dart';
import '../support/scraper_stage.dart' show scraperOf;

HubTexts _in(String language) => HubTexts(
  lookupAppLocalizations(Locale(language)),
  system: ExtensionSystem.skystream,
);

final HubTexts _en = _in('en');

/// What Nuvio's hub says, whose extensions are scrapers.
HubTexts _ofScrapers(String language) =>
    HubTexts.of(lookupAppLocalizations(Locale(language)), HubSystem.nuvio);

final DateTime _now = DateTime(2026, 12, 23, 12);

DateTime _ago(Duration duration) => _now.subtract(duration);

String _status(HubStatus status, [HubTexts? texts]) {
  final said = (texts ?? _en).status(status, _now);
  return [said.text, ?said.when].join(' · ');
}

/// [text] without the marks that keep a stranger's words in their direction.
String _plain(String text) => text.replaceAll(RegExp('[\u2066-\u2069]'), '');

/// A host of 29 letters.
const String _longHost = 'nimbus-providers.example.test';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppTestFonts);

  group('the hub', () {
    test('has captions over its repositories, which are all of them where '
        'nothing is in use', () {
      expect(_en.caption(HubSectionKind.inUse, 3), 'In use · 3');
      expect(
        _en.caption(HubSectionKind.repositories, 12),
        'More repositories · 12',
      );
      expect(
        _en.caption(HubSectionKind.repositories, 12, isAll: true),
        'Repositories · 12',
      );
      // A collection is no repository, whatever else is there.
      for (final isAll in [false, true]) {
        expect(
          _en.caption(HubSectionKind.collections, 2, isAll: isAll),
          'Followed lists · 2',
        );
      }
      expect(_en.caption(HubSectionKind.inUse, 0), 'In use');
    });

    test('says of all that is installed how much it is, and what waits', () {
      final en = lookupAppLocalizations(const Locale('en'));
      String line(HubSystem hub, HubRows rows) =>
          HubTexts.of(en, hub).installedLine(rows);
      const some = HubRows(installed: 9, waiting: 1);
      expect(
        line(HubSystem.skystream, some),
        '9 providers · 1 needs attention',
      );
      expect(
        line(HubSystem.cloudstream, some),
        '9 extensions · 1 needs attention',
      );
      expect(line(HubSystem.nuvio, const HubRows(installed: 1)), '1 scraper');
      expect(
        line(HubSystem.cloudstream, const HubRows(installed: 9, updates: 1)),
        '9 extensions · 1 update available',
      );
      expect(
        line(
          HubSystem.cloudstream,
          const HubRows(installed: 9, waiting: 1, updates: 2),
        ),
        '9 extensions · 1 needs attention',
        reason: 'updates come by themselves, a person has to be asked for',
      );
      expect(
        [
          for (final hub in [HubSystem.skystream, HubSystem.nuvio])
            HubTexts.of(en, hub).installedTitle,
        ],
        ['All installed', 'Enabled'],
      );
    });
  });

  group('a chip', () {
    test('says what it narrows to, and how many that are', () {
      expect(_en.filter('All', 42), 'All 42');
      expect(_en.filter('Movies'), 'Movies');
      expect(_en.filterThere(5), 'Installed 5');
      final nuvio = HubTexts.of(_en.l10n, HubSystem.nuvio);
      expect(nuvio.filterThere(5), 'On 5');
    });

    test('names a kind as the rows do, and a language with its region', () {
      expect(_en.kind('tv'), 'Series');
      expect(_en.kind('AsianDrama'), 'Asian Drama');
      expect(_en.kind(' '), isNull);
      String? nameOf(String code) =>
          const {'pt': 'Portuguese', 'en': 'English'}[code];
      expect(_en.language('en', nameOf), 'English');
      expect(_en.language('pt-br', nameOf), 'Portuguese (BR)');
      expect(_en.language('xx', nameOf), 'XX');
      expect(_en.language('hindi', nameOf), isNotEmpty);
    });
  });

  group('the status line', () {
    final checkedAt = _ago(const Duration(hours: 2));
    for (final (status, says) in [
      (
        const HubSafeStart(),
        "Extensions are off for this launch, because the app didn't start "
            'properly. They load again next time.',
      ),
      (const HubChecking(), 'Checking…'),
      (const HubChecking(total: 12), 'Checking 1 of 12 repositories…'),
      (
        const HubChecking(checked: 2, total: 12),
        'Checking 3 of 12 repositories…',
      ),
      (
        const HubChecking(checked: 12, total: 12),
        'Checking 12 of 12 repositories…',
      ),
      (const HubChecking(total: 1), 'Checking 1 repository…'),
      (const HubUpdating(1), 'Updating 1 provider…'),
      (const HubUpdating(2), 'Updating 2 providers…'),
      (const HubOffline(), 'Offline · installed providers still work'),
      (
        HubNeedsPerson(1, checkedAt: checkedAt),
        '1 needs attention · checked 2 h ago',
      ),
      (
        HubNeedsPerson(3, checkedAt: checkedAt),
        '3 need attention · checked 2 h ago',
      ),
      (
        HubNotChecked(
          1,
          only: const HubName(name: 'Orbit Anime'),
          checkedAt: checkedAt,
        ),
        "Couldn't check Orbit Anime · checked 2 h ago",
      ),
      (
        HubNotChecked(1, only: const HubName(), checkedAt: checkedAt),
        "Couldn't check 1 repository · checked 2 h ago",
      ),
      (const HubNotChecked(2), "Couldn't check 2 repositories"),
      (HubBrought(updated: 2, fresh: 0, at: _now), '2 updated · just now'),
      (
        HubBrought(updated: 2, fresh: 1, at: _ago(const Duration(minutes: 5))),
        '2 updated · 1 new · 5 min ago',
      ),
      (
        HubBrought(updated: 0, fresh: 0, repositories: 1, at: _now),
        '1 new repository · just now',
      ),
      (
        HubBrought(updated: 1, fresh: 0, repositories: 2, at: _now),
        '1 updated · 2 new repositories · just now',
      ),
      (HubUpToDate(checkedAt: _now), 'Up to date · checked just now'),
      (const HubAtRest(), 'Not checked yet'),
      (
        HubAtRest(checkedAt: checkedAt),
        'Providers update automatically · checked 2 h ago',
      ),
    ]) {
      test('$status says "$says"', () => expect(_status(status), says));
    }
  });

  group("Stremio's status line", () {
    final checkedAt = _ago(const Duration(hours: 2));
    // Each kind of status, in its first form and any other that reads otherwise.
    final all = <(HubStatus, String)>[
      (
        const HubSafeStart(),
        "Extensions are off for this launch, because the app didn't start "
            'properly. They load again next time.',
      ),
      (const HubChecking(), 'Checking…'),
      (const HubChecking(total: 1), 'Checking 1 add-on…'),
      (const HubChecking(checked: 2, total: 12), 'Checking 3 of 12 add-ons…'),
      (const HubUpdating(2), 'Checking…'),
      (const HubOffline(), 'Offline · add-ons need a connection'),
      (
        HubNeedsPerson(1, checkedAt: checkedAt),
        '1 needs attention · checked 2 h ago',
      ),
      (
        HubNotChecked(
          1,
          only: const HubName(name: 'Orbit'),
          checkedAt: _now,
        ),
        "Couldn't check Orbit · checked just now",
      ),
      (const HubNotChecked(1), "Couldn't check 1 add-on"),
      (const HubNotChecked(2), "Couldn't check 2 add-ons"),
      (HubBrought(updated: 2, fresh: 0, at: _now), '2 updated · just now'),
      (HubUpToDate(checkedAt: _now), 'Up to date · checked just now'),
      (const HubAtRest(), 'Not checked yet'),
      (
        HubAtRest(checkedAt: checkedAt),
        'Add-ons update automatically · checked 2 h ago',
      ),
    ];
    HubTexts texts(String language) => HubTexts.of(
      lookupAppLocalizations(Locale(language)),
      HubSystem.stremio,
    );

    for (final (status, says) in all) {
      test('$status says "$says"', () {
        expect(_status(status, texts('en')), says);
      });
    }

    for (final language in ['hi', 'kn']) {
      test('differs from the others wherever they speak of repositories or of '
          'what is installed, in $language', () {
        final theirs = _in(language), own = texts(language);
        for (final status in const <HubStatus>[
          HubChecking(checked: 2, total: 12),
          HubUpdating(2),
          HubOffline(),
          HubNotChecked(2),
        ]) {
          expect(
            _status(status, own),
            isNot(_status(status, theirs)),
            reason: '$status',
          );
        }
      });
    }

    test('and the search speaks of add-ons', () {
      expect(texts('en').searchHint(3), 'Search 3 add-ons');
      expect(texts('en').noMatch('zeta'), 'No add-on matches “zeta”');
    });
  });

  test('a time is said in the largest unit there is, and one to come is just '
      'now', () {
    for (final (past, says) in [
      (const Duration(seconds: -90), 'just now'),
      (const Duration(seconds: 59), 'just now'),
      (const Duration(minutes: 1), '1 min ago'),
      (const Duration(minutes: 59), '59 min ago'),
      (const Duration(minutes: 60), '1 h ago'),
      (const Duration(hours: 23, minutes: 59), '23 h ago'),
      (const Duration(hours: 24), '1 day ago'),
      (const Duration(days: 400), '400 days ago'),
    ]) {
      expect(_en.ago(_ago(past), _now), says, reason: '$past');
    }
  });

  group('a row', () {
    HubExtensionRow row({
      ShelfItem? item,
      HubNote? note,
      HubControl control = const HubNoControl(),
      String? source,
      bool isUnlisted = false,
    }) => HubExtensionRow(
      key: 'k',
      control: control,
      item: item ?? itemOf('ember', name: 'Ember'),
      source: source == null
          ? null
          : HubSource(
              token: 't',
              name: HubName(name: source),
            ),
      isUnlisted: isUnlisted,
      note: note,
    );

    // 6C-13c: a pass changed the source by itself, or found it.
    test("says by name where its updates come from now, never by an address "
        'that can hold a key', () {
      String said(ShelfRepository repository, [String language = 'en']) =>
          _in(language).note(
            HubNewSource(
              HubSource(token: repository.token, name: HubName.of(repository)),
            ),
          );
      final orbit = repositoryOf('orbit', title: 'Orbit');
      expect(said(orbit), 'Updates now come from Orbit');
      for (final language in ['hi', 'kn']) {
        expect(
          said(orbit, language),
          allOf(contains('Orbit'), isNot(contains('Updates'))),
        );
      }
      expect(
        said(repositoryOf('orbit', named: false)),
        'Updates now come from orbit.test',
      );
    });

    test('says where it comes from, and what it is, and no more than fits', () {
      final item = ShelfItem(
        id: idOf('ember'),
        token: 't',
        name: 'Ember',
        version: '3',
        authors: const ['Mira', 'Tove', 'Ash'],
        languages: const ['en', 'pt-br', 'Hindi', 'fr'],
        types: const ['Movies', 'Series', 'Anime', 'Live'],
        bytes: 45210,
        searchText: '',
      );
      expect(
        _en.extensionLine(row(item: item, source: 'Nimbus')),
        'Nimbus · Movies · Series · Anime · EN, PT-BR, Hindi · Mira, Tove · '
        '45 KB',
      );
      expect(
        _in('ja').extensionLine(row(item: item, source: 'Nimbus')),
        allOf(contains('EN、PT-BR、Hindi'), contains('Mira、Tove')),
        reason: 'the comma of the language',
      );
      expect(_en.extensionLine(row(isUnlisted: true)), 'Not in any repository');
      expect(_en.extensionLine(row()), isNull);
    });

    test('names an author once, of whom the repository has its name', () {
      final item = itemOf('ember', authors: ['nimbus', 'Mira'], types: ['ova']);
      final own = row(item: item, source: 'Nimbus');
      expect(_en.extensionLine(own), 'Nimbus · Ova · Mira');
      expect(_en.extensionLine(own, on: 't'), 'Ova · Mira', reason: 'its page');
      expect(
        _en.extensionLine(
          row(item: item, source: 'Harbour'),
          on: 't',
        ),
        'Ova · nimbus, Mira',
      );
      expect(
        _en.extensionLine(row(item: item, source: 'Nimbus', isUnlisted: true)),
        'Not in any repository · Ova · nimbus, Mira',
      );
    });

    test('names a kind of titles in the app\'s words, and once', () {
      expect(_ofScrapers('en').kinds(['movie', 'tv', 'series', 'anime']), [
        'Movies',
        'Series',
        'Anime',
      ]);
      expect(_ofScrapers('hi').kinds(['movie', 'tv']), ['फिल्में', 'सीरीज']);
      expect(_ofScrapers('kn').kinds(['movie', 'tv']), [
        'ಸಿನಿಮಾಗಳು',
        'ಸರಣಿಗಳು',
      ]);
      // One the app has no word for, as its author names it.
      expect(
        _en.kinds(['TvSeries', 'AsianDrama', 'Live', 'ova', 'NSFW', ' ']),
        ['Series', 'Asian Drama', 'Live TV', 'Ova', 'NSFW'],
      );
      // Channels, and no series.
      final addOns = HubTexts.of(
        lookupAppLocalizations(const Locale('en')),
        HubSystem.stremio,
      );
      expect(addOns.kinds(['series', 'tv']), ['Series', 'Live TV']);
    });

    test('says a version with one v', () {
      expect(HubTexts.versionOf('12'), 'v12');
      expect(HubTexts.versionOf('v1.2'), 'v1.2');
      expect(HubTexts.versionOf('beta'), 'beta');
    });

    for (final (note, says) in [
      (const HubWorking(HubAction.install), 'Installing…'),
      (const HubWorking(HubAction.update, version: '12'), 'Updating to v12…'),
      (const HubWorking(HubAction.update), 'Updating…'),
      (const HubWorking(HubAction.remove), 'Removing…'),
      (const HubWorking(HubAction.load), 'Loading…'),
      (
        HubFailed(HubTask.install, fault: faultOf(CatalogFaultCode.noSpace)),
        "Couldn't install",
      ),
      (
        HubFailed(
          HubTask.update,
          fault: faultOf(CatalogFaultCode.badDownload),
          version: '12',
        ),
        'Update to v12 failed',
      ),
      (
        HubFailed(HubTask.update, fault: faultOf(CatalogFaultCode.timeout)),
        'Update failed',
      ),
      (
        HubFailed(HubTask.remove, fault: faultOf(CatalogFaultCode.unexpected)),
        "Couldn't remove",
      ),
      (
        HubFailed(HubTask.files, fault: faultOf(CatalogFaultCode.filesMissing)),
        'Its files are missing',
      ),
      (
        HubNotLoading(fault: faultOf(CatalogFaultCode.hung)),
        'It stopped answering twice',
      ),
      (const HubSaid(HubDone.installed), 'Installed'),
      (const HubSaid(HubDone.updated, version: '12'), 'Updated to v12'),
      (const HubSaid(HubDone.updated), 'Updated'),
      (const HubSaid(HubDone.removed), 'Removed'),
      (const HubSaid(HubDone.saved), 'Settings saved'),
      (const HubOff(), 'Off'),
      (const HubNewer('12'), 'Version 12 is available'),
      (const HubNoLongerListed(), 'Its repository no longer lists it'),
      (
        const HubAtSite(host: 'nimbus.test', state: HostCheckState.needsPerson),
        'nimbus.test needs a quick check',
      ),
    ]) {
      test('$note says "$says"', () => expect(_en.note(note), says));
    }

    test('names its extension on its control, for a screen reader', () {
      String? named(HubControl control, {HubNote? note}) =>
          _en.control(row(control: control, note: note))?.name;
      expect(named(const HubNoControl()), isNull);
      expect(named(const HubInstall(from: 'a')), 'Install Ember');
      expect(
        named(const HubInstall(from: 'a', copy: true)),
        'Install this copy of Ember',
      );
      expect(named(const HubWay(FaultWay.retry)), 'Retry, Ember');
      expect(named(const HubWay(FaultWay.verify)), 'Verify, Ember');
      expect(named(const HubWay(FaultWay.network)), 'Network, Ember');
      expect(
        named(const HubBusy(), note: const HubWorking(HubAction.install)),
        'Installing…, Ember',
      );
    });
  });

  group('a repository', () {
    HubRepositoryRow row({
      HubListState state = HubListState.listed,
      bool isCollection = false,
      String? from,
      int? lists = 12,
      int installed = 0,
      HubControl control = const HubNoControl(),
      HubAtSite? site,
      int left = 0,
    }) => HubRepositoryRow(
      key: 'k',
      control: control,
      name: const HubName(name: 'Nimbus'),
      state: state,
      isCollection: isCollection,
      from: from,
      lists: lists,
      installed: installed,
      checkedAt: _ago(const Duration(hours: 2)),
      site: site,
      left: left,
    );

    test('says how much of what it lists is installed, and on its own page '
        'when it was checked', () {
      String says(HubRepositoryRow row, {bool whole = false}) =>
          _en.repositoryLine(row, _now, whole: whole);
      expect(says(row(installed: 8)), '8 of 12 installed');
      expect(
        says(row(installed: 8), whole: true),
        '8 of 12 installed · checked 2 h ago',
      );
      expect(says(row(lists: 1)), '1 provider');
      expect(says(row(lists: 1), whole: true), '1 provider · checked 2 h ago');
      // It lists fewer than it did.
      expect(says(row(lists: 3, installed: 5)), '5 installed');
      expect(says(row(isCollection: true, lists: 5)), 'Follows 5 repositories');
      expect(says(row(state: HubListState.unread)), 'Not checked yet');
      expect(
        says(row(state: HubListState.empty)),
        'Lists nothing · checked 2 h ago',
      );
      expect(
        says(row(state: HubListState.failed)),
        "Couldn't load · checked 2 h ago",
      );
      expect(says(row(state: HubListState.removed)), 'Removed');
      expect(
        says(row(state: HubListState.removed, left: 3)),
        'Removed · 3 left settings behind',
      );
      expect(says(row(control: const HubBusy())), 'Checking…');
    });

    test('of a site that wants a newer browser, whole, offers the update only '
        'where there is one', () {
      String? fault({required bool canUpdate}) => _en.listFault(
        row(
          site: HubAtSite(
            host: 'nimbus.test',
            state: HostCheckState.outdated,
            canUpdate: canUpdate,
          ),
        ),
        githubProxy: false,
      );
      final with_ = fault(canUpdate: true);
      final without = fault(canUpdate: false);
      expect(with_, isNot(without));
      expect(
        with_,
        siteCheckText(_en.l10n, HostCheckState.outdated, canUpdate: true),
      );
      expect(
        without,
        siteCheckText(_en.l10n, HostCheckState.outdated, canUpdate: false),
      );
    });

    test('says the site it waits for, and not the collection it is from, which '
        'stands on its page', () {
      const site = HubAtSite(
        host: 'nimbus.test',
        state: HostCheckState.needsPerson,
      );
      expect(_en.repositoryNote(row(from: 'Faraway')), isNull);
      expect(
        _en.repositoryNote(row(from: 'Faraway', site: site)),
        'nimbus.test needs a quick check',
      );
      expect(_en.repositoryNote(row()), isNull);
    });
  });

  group('"Install all"', () {
    test('says which one it is at, how it ended, and what it left alone', () {
      for (final (count, says) in [
        (const InstallAllCount(total: 12), 'Installing 1 of 12…'),
        (
          const InstallAllCount(total: 12, installed: 5, failed: 1),
          'Installing 7 of 12…',
        ),
        (
          const InstallAllCount(
            total: 60,
            installed: 58,
            failed: 2,
            isOver: true,
          ),
          '58 installed, 2 failed',
        ),
        (
          const InstallAllCount(
            total: 65,
            installed: 18,
            isStopped: true,
            isOver: true,
          ),
          'Stopped, 18 installed',
        ),
        (
          const InstallAllCount(
            total: 1,
            installed: 1,
            elsewhere: 3,
            isOver: true,
          ),
          '1 installed · 3 come from another repository',
        ),
      ]) {
        expect(_en.installAll(count), says);
      }
      expect(
        _in('zh').installAll(
          const InstallAllCount(
            total: 60,
            installed: 58,
            failed: 2,
            isOver: true,
          ),
        ),
        allOf(contains('58'), contains('，'), isNot(contains(', '))),
        reason: 'the comma of the language',
      );
    });

    test('shows each number in every language it is written in', () {
      const count = InstallAllCount(
        total: 9,
        installed: 1,
        failed: 1,
        elsewhere: 1,
        isOver: true,
      );
      for (final language in ['en', 'hi', 'kn']) {
        final texts = _in(language);
        expect('1'.allMatches(texts.installAll(count)), hasLength(3));
        expect(texts.l10n.extInstallAll(400), contains('400'));
      }
    });
  });

  test('a row on its repository\'s page leaves out the name over it, and names '
      'where another copy is from', () {
    HubSource source(String name) => HubSource(
      token: tokenOf(name),
      name: HubName(name: name, host: '$name.test'),
    );
    final item = itemOf('ash', authors: ['Mira']);
    final row = HubExtensionRow(
      key: 'x',
      control: HubInstall(from: tokenOf('Nimbus')),
      item: item,
      source: source('Nimbus'),
    );
    expect(_en.extensionLine(row), 'Nimbus · Mira');
    expect(_en.extensionLine(row, on: tokenOf('Nimbus')), 'Mira');
    expect(
      _en.extensionLine(
        HubExtensionRow(
          key: 'x',
          control: HubInstall(from: tokenOf('Nimbus'), copy: true),
          item: item,
          source: source('Nimbus'),
          elsewhere: source('Harbour'),
        ),
        on: tokenOf('Nimbus'),
      ),
      'Installed from Harbour · Mira',
    );
  });

  test('a repository to trust is named by where it is too, whatever it calls '
      'itself', () {
    final texts = _in('en');
    expect(
      texts.trusted(const HubName(name: 'Nimbus', host: 'nimbus.test')),
      'Nimbus (nimbus.test)',
    );
    expect(
      texts.trusted(
        const HubName(
          name: 'Nimbus',
          onGithub: 'someone/films',
          host: 'raw.githubusercontent.com',
        ),
      ),
      'Nimbus (someone/films)',
    );
    expect(texts.trusted(const HubName(host: 'a.test')), 'a.test');
    expect(texts.trusted(null), 'Repository');
    // One whose address reads no host, wherever it is named.
    const row = HubRepositoryRow(
      key: 'k',
      control: HubNoControl(),
      name: HubName(),
      state: HubListState.listed,
    );
    expect(texts.nameOf(row), 'Repository');
  });

  test('the first sentence of a reason stands alone, in either direction', () {
    expect(HubTexts.firstSentence('One. Two.'), 'One');
    expect(HubTexts.firstSentence('One of v1.2'), 'One of v1.2');
    expect(HubTexts.firstSentence('एक। दो।'), 'एक');
    expect(HubTexts.firstSentence('ایک۔ دو۔'), 'ایک');
    expect(HubTexts.firstSentence('一。二。'), '一');
    expect(HubTexts.firstSentence('v1.2 一。二。'), 'v1.2 一');
    expect(HubTexts.firstSentence('\u2068One. Two.\u2069'), '\u2068One\u2069');
  });

  group('of scrapers', () {
    final texts = _ofScrapers('en');

    test('the status line says scrapers, never providers or an install', () {
      final checkedAt = _ago(const Duration(hours: 2));
      for (final (status, says) in [
        (const HubUpdating(1), 'Updating 1 scraper…'),
        (const HubUpdating(2), 'Updating 2 scrapers…'),
        (const HubOffline(), 'Offline · your scrapers stay as they are'),
        (
          HubAtRest(checkedAt: checkedAt),
          'Scrapers update automatically · checked 2 h ago',
        ),
      ]) {
        expect(_status(status, texts), says);
      }
    });

    test('what each test gave', () {
      CatalogFault fault(CatalogFaultCode code) =>
          CatalogFault(kind: CatalogErrorKind.unexpected, code: code);
      for (final (note, says) in [
        (const HubTesting(), 'Testing…'),
        (const HubTested(1), '1 source'),
        (const HubTested(8, height: 1080), '8 sources · up to 1080p'),
        (const HubTested(0), 'No sources for the test title'),
        (
          HubTestFault(
            fault: fault(CatalogFaultCode.loadFailed),
            words: 'x is not defined',
          ),
          'The test failed: x is not defined',
        ),
        (
          HubTestFault(fault: fault(CatalogFaultCode.loadFailed)),
          'The test failed',
        ),
        (const HubPasswordMissing(), 'Its password is missing'),
        (
          const HubPasswordMissing(isLost: false),
          "A password is saved, but it can't be read right now",
        ),
        (const HubLeftOut('Orbit Films'), "Can't run beside Orbit Films"),
      ]) {
        expect(_plain(texts.note(note)), says);
      }
      // What is wrong with a site is said as a run's failure says it.
      const code = CatalogFaultCode.timeout;
      expect(
        texts.note(HubTestFault(fault: fault(code))),
        texts.note(HubNotLoading(fault: fault(code))),
      );
    });

    test('a repository says how many it lists, are on, and what a check '
        'changed', () {
      HubRepositoryRow row({HubChange? changed, int fresh = 0}) =>
          HubRepositoryRow(
            key: 'orbit',
            control: const HubNoControl(),
            name: const HubName(name: 'Orbit'),
            state: HubListState.listed,
            lists: 14,
            installed: 3,
            fresh: fresh,
            checkedAt: _now,
            changed: changed,
          );
      expect(texts.repositoryLine(row(), _now), '3 of 14 on');
      expect(
        texts.repositoryLine(row(), _now, whole: true),
        '3 of 14 on · checked just now',
      );
      expect(texts.repositoryNote(row()), isNull);
      expect(texts.freshCount(row(fresh: 2)), '2 new');
      final changed = row(
        fresh: 2,
        changed: HubChange(
          updated: {idOf('a'): '2', idOf('b'): '3'},
          fresh: 2,
          gone: 1,
        ),
      );
      expect(texts.repositoryNote(changed), '2 updated · 2 new · 1 removed');
      // Its third line has the number already.
      expect(texts.freshCount(changed), isNull);
    });

    test('each mark has a badge, and a sentence for whoever asks what it '
        'means', () {
      final item = scraperOf('a', marks: ShelfMark.values.toSet());
      for (final language in ['en', 'hi', 'kn']) {
        final marks = _ofScrapers(language).marks(item);
        expect(marks, hasLength(ShelfMark.values.length));
        expect(HubTexts.badgesOf(item), marks.length);
        expect({for (final one in marks) one.badge}, hasLength(marks.length));
        for (final (:badge, :means) in marks) {
          expect(badge.characters.length, lessThan(22), reason: badge);
          expect(means.characters.length, greaterThan(20), reason: means);
        }
      }
    });

    test('a removal says what goes, and what stays where another repository '
        'has the same scraper', () {
      expect(texts.removalAtOnce, contains('with their settings'));
      expect(texts.removalAtOnce, contains('another repository'));
    });
  });

  group('fits two lines of a phone 360 dp wide', () {
    late final NfTokens tokens = NfTheme.build(device: DeviceClass.phone)
        .extension<NfTokens>()!;

    /// What a row's text has beside its tile, in a page with its gutters: the
    /// button stands under a third line of two lines.
    const whole = 360.0 - 2 * 20 - 2 * 1 - 2 * 10 - 44 - 14;

    /// Beside a switch, which stays at the end of the row.
    const besideSwitch = whole - 52 - 12;

    setUpAll(() async {
      // The tests' own font has no letter of these two: each would be a square
      // as wide as it is high. A real one tells how long the words are.
      for (final (family, file) in [
        ('hi', '/System/Library/Fonts/Kohinoor.ttc'),
        ('kn', '/System/Library/Fonts/NotoSansKannada.ttc'),
        ('hi', '/usr/share/fonts/truetype/noto/NotoSansDevanagari-Regular.ttf'),
        ('kn', '/usr/share/fonts/truetype/noto/NotoSansKannada-Regular.ttf'),
      ]) {
        final font = File(file);
        if (!font.existsSync()) continue;
        final bytes = font.readAsBytesSync().buffer.asByteData();
        await (FontLoader('hub-$family')..addFont(Future.value(bytes))).load();
        _found.add(family);
      }
    });

    int linesOf(String text, String language, {double room = whole}) {
      final caption = tokens.typography.caption.copyWith(
        fontWeight: FontWeight.w600,
        fontFamilyFallback: ['hub-$language'],
      );
      final painter = TextPainter(
        text: TextSpan(text: text, style: caption),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: room);
      final lines = painter.computeLineMetrics().length;
      painter.dispose();
      return lines;
    }

    for (final language in ['en', 'hi', 'kn']) {
      test("each state of a site's check, in $language", () {
        final texts = _in(language);
        if (language != 'en' && !_found.contains(language)) {
          markTestSkipped('no font for $language on this machine');
          return;
        }
        for (final state in HostCheckState.values) {
          final text = texts.site(
            HubAtSite(
              host: _longHost,
              state: state,
              elsewhere: 'another.example.test',
            ),
          );
          expect(linesOf(text, language), lessThanOrEqualTo(2), reason: text);
        }
      });

      test('where the updates come from now, in $language', () {
        if (language != 'en' && !_found.contains(language)) {
          markTestSkipped('no font for $language on this machine');
          return;
        }
        final text = _in(language).note(
          const HubNewSource(
            HubSource(
              token: 't',
              name: HubName(host: _longHost),
            ),
          ),
        );
        expect(linesOf(text, language), lessThanOrEqualTo(2), reason: text);
      });

      test('what a removed repository left behind, on one, in $language', () {
        if (language != 'en' && !_found.contains(language)) {
          markTestSkipped('no font for $language on this machine');
          return;
        }
        final text = _in(language).repositoryLine(
          const HubRepositoryRow(
            key: 't',
            control: HubNoControl(),
            name: HubName(host: _longHost),
            state: HubListState.removed,
            left: 120,
          ),
          DateTime(2026),
        );
        expect(linesOf(text, language), 1, reason: text);
      });

      test("each state of an extension's own window, and a version that waits "
          'for its system, in $language', () {
        if (language != 'en' && !_found.contains(language)) {
          markTestSkipped('no font for $language on this machine');
          return;
        }
        final texts = HubTexts.of(
          lookupAppLocalizations(Locale(language)),
          HubSystem.cloudstream,
        );
        for (final note in [
          const HubNewer('2026.12.1', isPaused: true),
          for (final window in [
            for (final kind in ExtensionWindowKind.values)
              ExtensionWindowOpening(kind),
            const ExtensionWindowApplying(ExtensionWindowEnd.closed),
            const ExtensionWindowApplied(ExtensionWindowEnd.closed),
            for (final problem in ExtensionWindowProblem.values)
              ExtensionWindowFailed(problem),
          ])
            HubAtWindow(window),
        ]) {
          final text = texts.note(note);
          expect(linesOf(text, language), lessThanOrEqualTo(2), reason: text);
        }
      });

      test('the first sentence of every reason, in $language', () {
        final texts = _in(language);
        if (language != 'en' && !_found.contains(language)) {
          markTestSkipped('no font for $language on this machine');
          return;
        }
        final long = <String>[];
        for (final code in CatalogFaultCode.values) {
          final text = HubTexts.firstSentence(
            texts.reason(
              CatalogFault(
                kind: CatalogErrorKind.unexpected,
                code: code,
                host: _longHost,
                number: 503,
              ),
            ),
          );
          if (linesOf(text, language) > 2) long.add('${code.name}: $text');
        }
        expect(long, isEmpty);
      });

      test('what a test gave and what a run failed of, in $language', () {
        final texts = _ofScrapers(language);
        if (language != 'en' && !_found.contains(language)) {
          markTestSkipped('no font for $language on this machine');
          return;
        }
        final long = <String>[];
        void fits(HubNote note, {int lines = 2}) {
          final text = texts.note(note);
          final takes = linesOf(text, language, room: besideSwitch);
          if (takes > lines) long.add('$takes: $text');
        }

        fits(const HubTesting(), lines: 1);
        fits(const HubTested(1234, height: 2160), lines: 1);
        fits(const HubLeftOut('Nimbus Films International'));
        // What `hubTestOf` and a run of a scraper give.
        for (final code in const [
          CatalogFaultCode.timeout,
          CatalogFaultCode.refused,
          CatalogFaultCode.noConnection,
          CatalogFaultCode.needsPerson,
          CatalogFaultCode.memory,
          CatalogFaultCode.unexpected,
          CatalogFaultCode.loadFailed,
          CatalogFaultCode.hung,
        ]) {
          final fault = CatalogFault(
            kind: CatalogErrorKind.unexpected,
            code: code,
            host: 'films.example.test',
            number: 503,
          );
          fits(HubTestFault(fault: fault));
          fits(HubNotLoading(fault: fault));
        }
        expect(long, isEmpty);
      });
    }

    test('no text of a row is longer than a sentence, in any language', () {
      for (final language in ['en', 'hi', 'kn']) {
        for (final state in HostCheckState.values) {
          final text = _in(language)
              .site(HubAtSite(host: _longHost, state: state));
          expect(text.characters.length, lessThan(76), reason: text);
        }
      }
    });
  });
}

final Set<String> _found = {};
