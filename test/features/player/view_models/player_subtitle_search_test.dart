// What the search for subtitles offers and shows, as values.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/features/player/application/subtitle_search_provider.dart'
    show SubtitleSearchMode;
import 'package:skystream/features/player/domain/entity/subtitle_model.dart';
import 'package:skystream/features/player/domain/subtitle_search_target.dart';
import 'package:skystream/features/player/domain/subtitle_source_fault.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/features/player/presentation/view_models/player_subtitle_search.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

OnlineSubtitle _found(String id, {String source = 'SubDL', bool sdh = false}) =>
    OnlineSubtitle(
      id: id,
      name: 'Film.$id.srt',
      language: 'en',
      source: source,
      downloadUrl: '',
      isHearingImpaired: sdh,
    );

/// A file called [name].
OnlineSubtitle _named(String name, {String source = 'SubDL'}) => OnlineSubtitle(
  id: name,
  name: name,
  language: 'en',
  source: source,
  downloadUrl: '',
);

void main() {
  test('the languages offered are the ones of this person, each once', () {
    for (final (preferred, app, searched, offered) in [
      ('en', 'en', <String>[], ['en']),
      ('en', 'hi', <String>[], ['en', 'hi']),
      ('ta', 'hi', ['vi', 'ta'], ['ta', 'hi', 'en', 'vi']),
      (null, 'kn', ['fr', 'de'], ['kn', 'en', 'fr', 'de']),
      // Nobody has subtitles in what is no language here.
      ('xx', 'gd', ['', 'zz'], ['en']),
    ]) {
      expect(
        searchLanguages(preferred: preferred, app: app, searched: searched),
        offered,
      );
    }
  });

  test('the last two languages are remembered, the last one first', () {
    expect(searchedLanguages([], 'hi'), ['hi']);
    expect(searchedLanguages(['hi'], 'ta'), ['ta', 'hi']);
    expect(searchedLanguages(['ta', 'hi'], 'vi'), ['vi', 'ta']);
    expect(searchedLanguages(['vi', 'ta'], 'ta'), ['ta', 'vi']);
  });

  test('the ids go along with the title as it was, and with nothing else', () {
    const target = SubtitleSearchTarget(title: 'The Show', imdbId: 'tt1');
    expect(searchesById(target, ' The Show '), isTrue);
    expect(searchesById(target, 'The Show 2'), isFalse);
    expect(searchesById(target, ''), isFalse);
    expect(
      searchesById(const SubtitleSearchTarget(title: 'a.mkv'), 'a.mkv'),
      isFalse,
    );
    expect(searchesById(null, 'The Show'), isFalse);
  });

  PanelContent<OnlineSubtitle> content(
    List<OnlineSubtitle>? found, {
    SubtitleSearchMode mode = SubtitleSearchMode.byId,
    FoundByWords? byWords,
    List<SubtitleSourceFault> faults = const [],
    List<SubtitleSourceFault> late = const [],
    String? loading,
    String? failed,
    SubtitleSourceFault? failure,
    Object? unable,
  }) => resultsContent(
    found,
    _l10n,
    mode: mode,
    byWords: byWords,
    faults: faults,
    late: late,
    loading: loading,
    failed: failed,
    failure: failure,
    unable: unable,
  );

  const refused = SubtitleSourceFault(
    'SubDL',
    ServiceRefused(ServiceRefusal.key),
  );
  const paused = SubtitleSourceFault(
    'SubSource',
    ServiceNotChecked(ServiceSilence.tooOften, retryAfter: Duration(hours: 9)),
  );
  // Nobody can do anything about these but search again.
  const others = [
    SubtitleSourceFault('A', ServiceNotChecked(ServiceSilence.noAnswer)),
    SubtitleSourceFault('B', ServiceNotChecked(ServiceSilence.blocked)),
    SubtitleSourceFault('C', ServiceNotChecked(ServiceSilence.unreadable)),
  ];
  const noKey =
      "SubDL doesn't accept your key. Enter it again under Settings, Accounts.";
  const pause = 'SubSource asks for a pause. Try again later.';

  test('a key that is refused and a number that is used up are told in place '
      'of "nothing found", and over what others found', () {
    final faults = [others.first, refused, ...others.skip(1), paused];
    final blank = content([], faults: faults).sections.single.blank!;
    expect((blank.text, blank.failed), ('$noKey\n$pause', true));
    expect(foundNews([], faults, _l10n), '$noKey\n$pause');

    final found = [_found('1')];
    final section = content(
      found,
      faults: faults,
      mode: SubtitleSearchMode.byTitleAfterIdMiss,
    ).sections.single;
    expect(
      [for (final note in section.notes) note.text],
      [_l10n.subtitleSearchTitleFallback, noKey, pause],
    );
    expect(foundNews(found, faults, _l10n), '1 result\n$noKey\n$pause');
  });

  test('one that is told late stands under the results, and moves none', () {
    final late = [others.first, paused];
    final sections = content(
      [_found('1')],
      faults: [refused, ...late],
      late: late,
    ).sections;
    expect([for (final section in sections) section.rows.length], [1, 0]);
    expect(
      [
        for (final section in sections)
          [for (final note in section.notes) note.text],
      ],
      [
        [noKey],
        [pause],
      ],
    );
    // Where nobody can do anything about it nothing is said there either.
    final silent = [others.first];
    expect(
      content([_found('1')], faults: silent, late: silent).sections,
      hasLength(1),
    );
  });

  test('the other reasons stay with "nothing found", which names the '
      'connection', () {
    expect(
      content([], faults: others).sections.single.blank!.text,
      _l10n.noSubtitlesFoundTryAnother,
    );
    expect(foundNews([], others, _l10n), _l10n.noSubtitlesFoundTryAnother);
    expect(
      content([_found('1')], faults: others).sections.single.notes,
      isEmpty,
    );
    expect(foundNews([_found('1')], others, _l10n), '1 result');
  });

  test('a screen reader hears of it once, and not with every source that finds '
      'something later', () {
    final news = SearchNews();
    var now = DateTime(2026);
    String told(
      int found,
      List<SubtitleSourceFault> faults, {
      Duration after = const Duration(seconds: 1),
    }) => withClock(
      Clock.fixed(now = now.add(after)),
      () => news.of(
        [for (var i = 0; i < found; i++) _found('$i')],
        faults,
        _l10n,
      ),
    );
    expect(told(40, [refused]), '40 results\n$noKey');
    // Words that others follow at once are never spoken: it is still with them.
    const soon = Duration(milliseconds: 300);
    expect(told(45, [refused], after: soon), '45 results\n$noKey');
    expect(told(52, [refused]), '52 results');
    // Another one comes, and is all that is new.
    expect(told(52, [refused, paused]), '52 results\n$pause');
    expect(told(60, [refused, paused]), '60 results');

    // As long as nothing changes the words stay, however often they are asked
    // for.
    final list = [_found('1')];
    final faults = [others.first, refused];
    expect(SearchNews().of(list, faults, _l10n), '1 result\n$noKey');
    final again = SearchNews()..of(list, faults, _l10n);
    expect(again.of(list, faults, _l10n), '1 result\n$noKey');
    // Where nothing was found it is all there is.
    expect(told(0, [refused, paused]), '$noKey\n$pause');
  });

  test('a name that is refused is told as one', () {
    const signIn = SubtitleSourceFault(
      'OpenSubtitles',
      ServiceRefused(ServiceRefusal.signIn),
    );
    expect(
      failedLine(signIn, _l10n),
      "OpenSubtitles doesn't accept your name or password. "
      'Enter them again under Settings, Accounts.',
    );
  });

  test('a file that is refused says why on its row, where a person can do '
      'something about it', () {
    String? line(SubtitleSourceFault? failure) => content(
      [_found('1')],
      failed: 'SubDL.1',
      failure: failure,
    ).rows.cast<PanelOption<Object>>().single.line;
    expect(line(paused), pause);
    expect(line(others.first), _l10n.playerPanelSubtitleFailed);
    // A file nobody can read stays so: no word of trying again.
    const unread = ServiceNotChecked(ServiceSilence.unreadable);
    expect(
      line(const SubtitleSourceFault('SubDL', unread)),
      _l10n.playerPanelSubtitleUnread,
    );
    expect(
      line(const SubtitleSourceFault.withoutEpisode('SubDL')),
      "This episode isn't in the file",
    );
    expect(line(null), _l10n.playerPanelSubtitleFailed);
  });

  test('says so before a search, after one that found nothing, and where '
      'nobody could be asked', () {
    PanelBlank said(PanelContent<OnlineSubtitle> content) {
      expect(content.rows, isEmpty);
      return content.sections.single.blank!;
    }

    expect(said(content(null)).text, _l10n.subtitleSearchPrompt);
    expect(said(content([])).text, _l10n.noSubtitlesFoundTryAnother);
    final unable = said(content(null, unable: 'no network'));
    expect(unable.text, 'Search failed: no network');
    expect(unable.failed, isTrue);
  });

  test('a note over what was not asked for, and none over what was', () {
    for (final (mode, note) in [
      (SubtitleSearchMode.byId, null),
      (SubtitleSearchMode.byTitle, null),
      (
        SubtitleSearchMode.byTitleAfterIdMiss,
        _l10n.subtitleSearchTitleFallback,
      ),
      (
        SubtitleSearchMode.bySeasonAfterEpisodeMiss,
        _l10n.subtitleSearchSeasonFallback,
      ),
    ]) {
      expect(content([_found('1')], mode: mode).sections.single.notes, [
        if (note != null) PanelNote(note),
      ], reason: mode.name);
    }
  });

  group('What words found', () {
    const season = SubtitleSearchMode.bySeasonAfterEpisodeMiss;
    final fits = _named('Lantern.Vale.S01E03.720p');
    final fitsToo = _named('Lantern.Vale.S01E04.720p', source: 'SubSource');
    final nameless = _named('No release info');
    final another = _named('Green.Lantern.Emerald.Knights.2011.DVDRip');
    final anotherToo = _named('Green.Lantern.S01E03.720p');

    PanelContent<OnlineSubtitle> listed(
      List<OnlineSubtitle> found,
      SubtitleSearchMode mode,
    ) => content(
      found,
      mode: mode,
      byWords: (FoundNames()..ask('Lantern Vale', isFilm: false)).of(
        found,
        mode,
      ),
    );
    List<OnlineSubtitle?> rowsOf(PanelContent<OnlineSubtitle> content) => [
      for (final row in content.rows) row.does,
    ];
    String? noteOf(PanelContent<OnlineSubtitle> content) =>
        content.sections.single.notes.singleOrNull?.text;

    test('has the files of the title first, and those of other ones last', () {
      final content = listed([
        another,
        nameless,
        fits,
        anotherToo,
        fitsToo,
      ], season);
      expect(rowsOf(content), [fits, fitsToo, nameless, another, anotherToo]);
      expect(noteOf(content), _l10n.subtitleSearchSeasonFallback);
      expect(rowsOf(listed([another, fits], SubtitleSearchMode.byTitle)), [
        fits,
        another,
      ]);
    });

    test('says that nothing was found where all of it is of other titles, and '
        'has it to pick', () {
      final found = [nameless, _named('lycan-grlek'), another];
      for (final mode in SubtitleSearchMode.values) {
        if (mode == SubtitleSearchMode.byId) continue;
        final content = listed(found, mode);
        expect(noteOf(content), 'No results for “Lantern Vale”');
        expect(rowsOf(content), found);
      }
    });

    test('is a whole season only where a name has the title', () {
      expect(noteOf(listed([nameless], season)), isNull);
      expect(
        noteOf(listed([nameless], SubtitleSearchMode.byTitleAfterIdMiss)),
        _l10n.subtitleSearchTitleFallback,
      );
    });

    test('is what an id found in any language, in the order it came', () {
      final content = listed([another, fits], SubtitleSearchMode.byId);
      expect(rowsOf(content), [another, fits]);
      expect(noteOf(content), isNull);
    });

    test('keeps the names of its rows, wherever they stand', () {
      final found = [another, fits];
      final ids = resultRows(found);
      expect(
        [for (final row in listed(found, season).rows) row.id],
        [ids[1], ids[0]],
      );
    });

    test('is read once', () {
      final names = FoundNames()..ask('Lantern Vale');
      final found = [another];
      final read = names.of(found, season);
      expect(names.of(found, season), same(read));
      expect(names.of([another], season), isNot(same(read)));
      names.ask('Green Lantern Emerald Knights');
      expect(names.of(found, season)!.hasTheTitle, isTrue);
      names.ask('');
      expect(names.of(found, season), isNull);
      expect(names.of(null, season), isNull);
    });

    test('is told to a screen reader as it is', () {
      final names = FoundNames()..ask('Lantern Vale');
      String told(List<OnlineSubtitle> found) => SearchNews().of(
        found,
        const [],
        _l10n,
        byWords: names.of(found, season),
      );
      expect(told([another]), 'No results for “Lantern Vale”');
      expect(told([another, fits]), '2 results');
    });
  });

  test('a result says its language, its source and whether it says the '
      'sounds too, and how its loading goes', () {
    final found = [_found('1'), _found('2', sdh: true), _found('3')];
    final [plain, sdh, _] = content(found).rows
        .cast<PanelOption<Object>>()
        .toList();
    expect((plain.title, plain.line), ('Film.1.srt', 'EN · SubDL'));
    expect(sdh.line, 'EN · SDH · SubDL');

    final [failed, loading, other] = content(
      found,
      failed: 'SubDL.1',
      loading: 'SubDL.2',
    ).rows.cast<PanelOption<Object>>().toList();
    expect((failed.line, failed.failed), ("Couldn't load · Try again", true));
    expect(failed.does, found.first, reason: 'it can be pressed again');
    expect((loading.busy, other.busy), (true, false));
  });

  test('no two rows are alike, and those there are stay as more come', () {
    final first = [_found('1'), _found('1'), _found('1', source: 'SubSource')];
    final rows = resultRows(first);
    expect(rows.toSet(), hasLength(3));
    expect(resultRows([...first, _found('1')]).take(3), rows);
  });
}
