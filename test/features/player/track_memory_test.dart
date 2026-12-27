import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/domain/track_memory.dart';

TrackInfo _t(
  int id, {
  String? language,
  String name = '',
  Set<TrackFlag> marks = const {},
}) => TrackInfo(
  ref: TrackRef(TrackType.audio, '$id'),
  label: name,
  language: language,
  flags: marks,
);

/// Carrying an audio or subtitle pick across a reopen.
///
/// The cost of getting this wrong is asymmetric, and the rules follow from
/// that: handing back the wrong track plays a film in a language the viewer
/// did not choose, while handing back nothing leaves the engine's own default,
/// which is exactly where they would have been anyway. So every rule here
/// prefers null to a guess.
void main() {
  /// An engine that finds no language in the file sends none, and a source may
  /// say it in the track's name: these are the names sources give.
  group('the language of each track', () {
    const disable = TrackInfo(
      ref: TrackRef.off(TrackType.audio),
      label: 'Disable',
    );

    test(
      'is read off the names, with the row that turns them off left out',
      () {
        final tracks = withTrackLanguages(<TrackInfo>[
          disable,
          _t(1, name: 'Track 1 - [English]'),
          _t(2, name: 'Track 2 - [Hindi]'),
        ]);

        expect(tracks.map((t) => t.ref.id), <String>['1', '2']);
        expect(tracks.map((t) => t.language), <String>['en', 'hi']);
        expect(tracks.map((t) => t.label), <String>[
          'Track 1 - [English]',
          'Track 2 - [Hindi]',
        ]);
      },
    );

    test('is the track\'s own tag before the words of its name', () {
      final tracks = withTrackLanguages(<TrackInfo>[
        _t(1, language: 'tur', name: 'Track 1 - [Hindi]'),
      ]);

      expect(tracks.single.language, 'tr');
    });

    test('leaves a track that names no language as it was', () {
      final tracks = withTrackLanguages(<TrackInfo>[
        _t(1, language: 'und', name: 'Track 1'),
      ]);

      expect(tracks.single.language, 'und');
    });
  });

  group('the track in the preferred audio language', () {
    List<TrackInfo> named(List<String> names) => withTrackLanguages(<TrackInfo>[
      const TrackInfo(ref: TrackRef.off(TrackType.audio), label: 'Disable'),
      for (final (index, name) in names.indexed) _t(index + 1, name: name),
    ]);

    test('is found by the language its name gives, however it spells it', () {
      final tracks = named(<String>[
        'Track 1 - [English]',
        'Track 2 - [Panjabi]',
        'Track 3 - [Oriya]',
      ]);

      expect(findPreferredAudioTrack(tracks, 'pa')?.ref.id, '2');
      expect(findPreferredAudioTrack(tracks, 'or')?.ref.id, '3');
      expect(findPreferredAudioTrack(tracks, 'eng')?.ref.id, '1');
    });

    test('is found by a release group\'s shorthand', () {
      final tracks = named(<String>['Hin - AAC', 'Tam 5.1']);

      expect(findPreferredAudioTrack(tracks, 'ta')?.ref.id, '2');
      expect(findPreferredAudioTrack(tracks, 'hi')?.ref.id, '1');
    });

    test('is found by a name in the language\'s own script', () {
      final tracks = named(<String>['ಕನ್ನಡ', 'മലയാളം', 'বাংলা']);

      expect(findPreferredAudioTrack(tracks, 'kn')?.ref.id, '1');
      expect(findPreferredAudioTrack(tracks, 'ml')?.ref.id, '2');
      expect(findPreferredAudioTrack(tracks, 'bn')?.ref.id, '3');
    });

    test('is not a track whose description merely mentions the language', () {
      final tracks = named(<String>[
        'Hindi (dub) - [English]',
        'Track 2 - [Hindi]',
      ]);

      expect(findPreferredAudioTrack(tracks, 'hi')?.ref.id, '2');
    });

    test('is the one already playing when it is in that language', () {
      final tracks = named(<String>[
        'Hindi 2.0 - [Hindi]',
        'Hindi DD 5.1 - [Hindi]',
      ]);

      expect(findPreferredAudioTrack(tracks, 'hi', activeId: '2')?.ref.id, '2');
      expect(findPreferredAudioTrack(tracks, 'hi', activeId: '1')?.ref.id, '1');
    });

    test('is the film\'s own track over a commentary in the same language', () {
      final tracks = named(<String>[
        'Track 1 - [Japanese]',
        'English Commentary - [English]',
        'English - [English]',
      ]);

      expect(findPreferredAudioTrack(tracks, 'en', activeId: '1')?.ref.id, '3');
      expect(
        findPreferredAudioTrack(tracks, 'en', activeId: '2')?.ref.id,
        '2',
        reason: 'the one already playing is still left alone',
      );
    });

    test('is nothing when all there is in the language is a commentary', () {
      // The film's own Japanese goes on playing: a commentary is not the
      // film in English.
      final tracks = named(<String>[
        'Track 1 - [Japanese]',
        'English Commentary - [English]',
      ]);

      expect(findPreferredAudioTrack(tracks, 'en', activeId: '1'), isNull);
    });

    test('is that commentary when it is the one already playing', () {
      final tracks = named(<String>[
        'Track 1 - [Japanese]',
        'English Commentary - [English]',
      ]);

      expect(findPreferredAudioTrack(tracks, 'en', activeId: '2')?.ref.id, '2');
    });

    test('knows a commentary or an audio description however a release '
        'labels it', () {
      for (final (label, language, code) in <(String, String, String)>[
        ('English AD', 'English', 'en'),
        ('English (AD)', 'English', 'en'),
        ('Audio Description', 'English', 'en'),
        ('Descriptive Audio', 'English', 'en'),
        ('Kommentar', 'German', 'de'),
        ('Audiodeskription', 'German', 'de'),
        ('Hörfilm', 'German', 'de'),
        ('Comentario', 'Spanish', 'es'),
        ('Audiodescripción', 'Spanish', 'es'),
        ('Audiodescripcion', 'Spanish', 'es'),
        ('Commentaire', 'French', 'fr'),
        ('Audiodescription', 'French', 'fr'),
        ('Commento', 'Italian', 'it'),
        ('Audiodescrição', 'Portuguese', 'pt'),
        ('Audiodescricao', 'Portuguese', 'pt'),
      ]) {
        final tracks = named(<String>[
          'Track 1 - [Japanese]',
          '$label - [$language]',
        ]);

        expect(
          findPreferredAudioTrack(tracks, code, activeId: '1'),
          isNull,
          reason: label,
        );
      }
    });

    test('reads AD only as a word of its own', () {
      final tracks = named(<String>[
        'Track 1 - [Japanese]',
        'Headphone Mix - [English]',
      ]);

      expect(findPreferredAudioTrack(tracks, 'en', activeId: '1')?.ref.id, '2');
    });

    test('is nothing for a language the media lacks, a preference that names '
        'no language, or the row that turns the sound off', () {
      final tracks = withTrackLanguages(<TrackInfo>[
        const TrackInfo(
          ref: TrackRef.off(TrackType.audio),
          label: 'Disable',
          language: 'tur',
        ),
        _t(1, name: 'Track 1 - [English]'),
      ]);

      expect(findPreferredAudioTrack(tracks, 'tr'), isNull);
      expect(findPreferredAudioTrack(tracks, ''), isNull);
      expect(findPreferredAudioTrack(tracks, 'xx'), isNull);
    });
  });

  group('a recovery of the same file', () {
    test('takes the id back when the language agrees', () {
      final tracks = <TrackInfo>[
        _t(1, language: 'eng'),
        _t(3, language: 'fra'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(id: '3', language: 'fra'),
      );

      expect(match?.ref.id, '3');
    });
  });

  group('among the tracks in the language', () {
    test('the one of the same name goes back on, wherever it is listed', () {
      // The viewer was on the film's English; this copy lists its commentary
      // first, under the number the English had.
      final tracks = <TrackInfo>[
        _t(1, language: 'en', name: 'English Commentary - [English]'),
        _t(2, language: 'en', name: 'English - [English]'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(
          id: '1',
          language: 'en',
          name: 'English - [English]',
        ),
      );

      expect(match?.ref.id, '2');
    });

    test('the one of the same id goes back on when no name agrees', () {
      final tracks = <TrackInfo>[
        _t(1, language: 'hi', name: 'Hindi 2.0 - [Hindi]'),
        _t(2, language: 'hi', name: 'Hindi 5.1 - [Hindi]'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(id: '2', language: 'hi', name: 'Hindi DD 5.1'),
      );

      expect(match?.ref.id, '2');
    });

    test('a commentary under the same id is not the film the viewer was '
        'hearing', () {
      final tracks = <TrackInfo>[
        _t(1, language: 'en', name: 'English Commentary - [English]'),
        _t(2, language: 'en', name: 'English 5.1 - [English]'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(
          id: '1',
          language: 'en',
          name: 'English - [English]',
        ),
      );

      expect(match?.ref.id, '2');
    });

    test('a commentary under the same id is the commentary the viewer was '
        'hearing', () {
      final tracks = <TrackInfo>[
        _t(2, language: 'en', name: 'English - [English]'),
        _t(3, language: 'en', name: 'Commentary - [English]'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(
          id: '3',
          language: 'en',
          name: "Director's Commentary - [English]",
        ),
      );

      expect(match?.ref.id, '3');
    });

    test('the first that is not a commentary goes back on when neither name '
        'nor id agrees', () {
      final tracks = <TrackInfo>[
        _t(3, language: 'en', name: 'Commentary - [English]'),
        _t(4, language: 'en', name: 'English 5.1 - [English]'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(
          id: '1',
          language: 'en',
          name: 'English - [English]',
        ),
      );

      expect(match?.ref.id, '4');
    });

    test('a commentary alone is the language gone from this copy', () {
      final tracks = <TrackInfo>[
        _t(1, language: 'ja', name: 'Track 1 - [Japanese]'),
        _t(2, language: 'en', name: 'English Commentary - [English]'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(
          id: '5',
          language: 'en',
          name: 'English - [English]',
        ),
      );

      expect(match, isNull);
    });
  });

  group('a failover to another provider', () {
    test('follows the language when the ids have been renumbered', () {
      // Same film, another release: the French track is id 7 here.
      final tracks = <TrackInfo>[
        _t(5, language: 'eng'),
        _t(7, language: 'fra'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(id: '3', language: 'fra'),
      );

      expect(match?.ref.id, '7');
    });

    test(
      'a track chosen as Turkish survives a 3-letter to 2-letter tag change',
      () {
        final tracks = <TrackInfo>[
          _t(1, language: 'eng'),
          _t(9, language: 'tr'),
        ];
        final match = matchRememberedTrack(
          tracks,
          const RememberedTrack(id: '7', language: 'tur'),
        );
        expect(match?.ref.id, '9');
      },
    );

    test('follows the language a name gives to a copy that numbers and '
        'names its tracks differently', () {
      // Tracks with no tag: the language in the name, and another numbering on
      // the other provider's copy.
      final before = withTrackLanguages(<TrackInfo>[
        _t(1, name: 'Track 1 - [English]'),
        _t(2, name: 'Track 2 - [Hindi]'),
      ]);
      final after = withTrackLanguages(<TrackInfo>[
        _t(1, name: 'Hindi - [Hindi]'),
        _t(2, name: 'English - [English]'),
      ]);

      expect(
        matchRememberedTrack(after, RememberedTrack.of(before[0]))?.ref.id,
        '2',
      );
      expect(
        matchRememberedTrack(after, RememberedTrack.of(before[1]))?.ref.id,
        '1',
      );
    });

    test('refuses an id that survived while the language did not', () {
      // The dangerous case, and the reason the id is not a fallback: id 3
      // exists in the new source and is a completely different language.
      final tracks = <TrackInfo>[
        _t(1, language: 'eng'),
        _t(3, language: 'deu'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(id: '3', language: 'fra'),
      );

      expect(
        match,
        isNull,
        reason: 'German is not French, however familiar the number looks',
      );
    });

    test('regional variants of one language still match', () {
      final tracks = <TrackInfo>[_t(9, language: 'pt-BR')];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(id: '2', language: 'pt'),
      );

      expect(match?.ref.id, '9');
    });
  });

  group('what goes along to another copy', () {
    test('is nothing of a track that names no language', () {
      for (final name in ['Track 2', 'Stereo', '']) {
        expect(RememberedTrack.of(_t(2, name: name))!.elsewhere, isNull);
      }
      expect(
        RememberedTrack.of(_t(2, language: 'und', name: 'Main'))!.elsewhere,
        isNull,
      );
    });

    test('is the language, and never the name', () {
      final along = RememberedTrack.of(
        _t(2, language: 'en', name: 'English 2'),
      )!.elsewhere!;

      expect(along.language, 'en');
      expect(along.id, isNull);
      expect(along.name, isNull);
    });

    /// What is taken of [there] for a sound of [name] and [marks].
    String? taken(
      List<TrackInfo> there, {
      String name = 'English 1',
      Set<TrackFlag> marks = const {},
      String? activeId,
    }) => matchRememberedTrack(
      there,
      RememberedTrack.of(_t(1, language: 'en', name: name, marks: marks))!
          .elsewhere,
      activeId: activeId,
    )?.ref.id;

    test('finds the default of several in the language, else the first that is '
        'for everyone', () {
      final special = [
        for (final (index, mark) in [
          TrackFlag.commentary,
          TrackFlag.forced,
          TrackFlag.hearingImpaired,
        ].indexed)
          _t(index + 1, language: 'en', marks: {mark}),
      ];
      final plain = [_t(7, language: 'en'), _t(8, language: 'en')];
      final byDefault = _t(9, language: 'en', marks: {TrackFlag.isDefault});

      expect(taken([...special, ...plain, byDefault]), '9');
      expect(taken([...special, ...plain]), '7');
      expect(taken([...special, ...plain], activeId: '8'), '8');
      expect(taken([...special, ...plain], activeId: '2'), '7');
      expect(
        taken([
          _t(5, language: 'en', name: 'Stereo'),
          _t(6, language: 'en', name: 'Surround', marks: {TrackFlag.isDefault}),
        ], name: 'Stereo'),
        '6',
      );
    });

    test('finds one marked as the picked one was, by its mark or its name', () {
      final there = [
        _t(5, language: 'en', marks: {TrackFlag.isDefault}),
        _t(6, language: 'en', marks: {TrackFlag.hearingImpaired}),
        _t(7, language: 'en', name: 'English (Forced)'),
      ];

      expect(taken(there, marks: {TrackFlag.hearingImpaired}), '6');
      expect(taken(there, name: 'English SDH'), '6');
      expect(taken(there, marks: {TrackFlag.forced}), '7');
      expect(taken(there), '5');
    });
  });

  group('sources that declare no language', () {
    test('fall back to the label, which is all a scraped release has', () {
      final tracks = <TrackInfo>[
        _t(1, name: 'AAC 2.0 English'),
        _t(2, name: 'AAC 5.1 Hindi'),
      ];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(id: '8', name: 'AAC 5.1 Hindi'),
      );

      expect(match?.ref.id, '2');
    });

    test('fall back to the id only when there is nothing else to go on', () {
      final tracks = <TrackInfo>[_t(1), _t(4)];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(id: '4'),
      );

      expect(match?.ref.id, '4');
    });
  });

  group('nothing to restore', () {
    test('no remembered pick matches nothing', () {
      expect(matchRememberedTrack(<TrackInfo>[_t(1)], null), isNull);
    });

    test('an empty track list matches nothing', () {
      expect(
        matchRememberedTrack(
          const <TrackInfo>[],
          const RememberedTrack(id: '1', language: 'eng'),
        ),
        isNull,
      );
    });

    test('"und" is not a language, so it matches no other unknown', () {
      final tracks = <TrackInfo>[_t(2, language: 'und')];

      final match = matchRememberedTrack(
        tracks,
        const RememberedTrack(id: '9', language: 'und'),
      );

      expect(match, isNull);
    });
  });

  group('snapshotting a pick', () {
    test('keeps every signal the restore will need', () {
      final remembered = RememberedTrack.of(
        _t(3, language: 'fra', name: 'French'),
      );

      expect(remembered?.id, '3');
      expect(remembered?.language, 'fra');
      expect(remembered?.name, 'French');
    });

    test('nothing selected remembers nothing', () {
      expect(RememberedTrack.of(null), isNull);
    });
  });

  group('the region or the script of a language', () {
    /// What plays of [tags], tracks from 1 on, for what was [picked] elsewhere.
    String? found(String picked, List<String> tags, {String? on}) =>
        matchRememberedTrack(
          withTrackLanguages([
            for (final (i, tag) in tags.indexed) _t(i + 1, language: tag),
          ]),
          RememberedTrack.of(withTrackLanguage(_t(9, language: picked)))!
              .elsewhere,
          activeId: on,
        )?.language;

    test('is the one that was picked, where both are there', () {
      for (final (picked, tags, language) in [
        ('pt-BR', ['pt-PT', 'pt-BR'], 'pt-BR'),
        ('pob', ['por', 'pt-PT', 'por-br'], 'pt-BR'),
        ('pt-PT', ['pt-BR', 'pt-PT'], 'pt-PT'),
        ('zh-TW', ['zh-Hans', 'zh-CN', 'zh-HK'], 'zh-Hant'),
        ('zh-Hans', ['zht', 'zh-CN'], 'zh-Hans'),
        ('es-MX', ['es-ES', 'es-419'], 'es-419'),
        ('spn', ['es-419', 'es-ES'], 'es-ES'),
        ('fr-CA', ['fre', 'fr-ca'], 'fr-CA'),
      ]) {
        // Whichever of them the engine began with.
        for (final on in ['1', '2', null]) {
          expect(found(picked, tags, on: on), language, reason: '$picked $on');
        }
      }
    });

    test('is only preferred: the language counts where it isn\'t there', () {
      expect(found('pt-BR', ['en', 'pt-PT']), 'pt-PT');
      expect(found('zh-Hant', ['zh']), 'zh');
      expect(found('pt-BR', ['por', 'pt-PT'], on: '1'), 'pt');
      expect(found('pt-BR', ['es-419']), isNull);
    });

    test('says nothing where the pick had none', () {
      expect(found('por', ['pt-PT', 'pt-BR']), 'pt-PT');
      expect(found('por', ['pt-PT', 'pt-BR'], on: '2'), 'pt-BR');
      final kept = RememberedTrack.ofKept('pt');
      final both = [_t(1, language: 'pt-BR'), _t(2, language: 'pt-PT')];
      expect(matchRememberedTrack(both, kept)?.ref.id, '1');
      expect(matchRememberedTrack(both, kept, activeId: '2')?.ref.id, '2');
    });

    test('comes behind the kind and before the name', () {
      final tracks = [
        _t(1, language: 'pt-BR', marks: const {TrackFlag.forced}),
        _t(2, language: 'pt-PT', name: 'Full'),
        _t(3, language: 'pt-BR', name: 'Dub'),
      ];
      const wanted = RememberedTrack(language: 'pt-BR', name: 'Full');
      expect(matchRememberedTrack(tracks, wanted)?.ref.id, '3');
      expect(
        matchRememberedTrack(tracks.take(2).toList(), wanted)?.ref.id,
        '2',
      );
    });
  });

  group('what is kept with the title', () {
    test('is the language and the kind, whatever the source calls them, and '
        'comes back as they are', () {
      for (final (track, text) in [
        (_t(1, language: 'jpn'), 'ja'),
        (
          _t(1, language: 'es-419', marks: const {TrackFlag.forced}),
          'es-419 forced',
        ),
        (_t(1, language: 'eng', name: 'Commentary'), 'en commentary'),
        (_t(1, name: 'English SDH'), 'en hearing-impaired'),
        (
          _t(
            1,
            language: 'pt-BR',
            marks: const {
              TrackFlag.hearingImpaired,
              TrackFlag.forced,
              TrackFlag.isDefault,
              TrackFlag.external,
            },
          ),
          'pt-BR forced hearing-impaired',
        ),
        (_t(1, language: 'zho-TW'), 'zh-Hant'),
        (_t(1, language: 'por', name: 'Brazilian'), 'pt-BR'),
        (_t(1, name: 'Chinese (Simplified)'), 'zh-Hans'),
        (_t(1, language: 'qya'), 'qya'),
        (_t(1, language: 'qya-Latn'), 'qya-Latn'),
      ]) {
        final kept = RememberedTrack.of(withTrackLanguage(track))!.kept;
        expect(kept, text);
        final back = RememberedTrack.ofKept(kept)!;
        expect(back.kept, text);
        expect((back.id, back.name), (null, null));
        // It finds the like of it in another source.
        final others = [_t(7, language: 'xx'), _t(8, language: track.language)];
        if (track.language != null && !text.contains('commentary')) {
          expect(matchRememberedTrack(others, back)?.ref.id, '8');
        }
      }
    });

    test('is nothing where no language is named', () {
      for (final track in [
        _t(1, name: 'Stereo'),
        _t(1, language: 'und'),
        _t(1, language: '  '),
        _t(1, language: 'some words of a page'),
        _t(1, language: 'x' * 400),
      ]) {
        expect(RememberedTrack.of(track)!.kept, isNull);
      }
    });

    test('is read as far as it is known', () {
      expect(RememberedTrack.ofKept('ja channels:6 forced')?.kept, 'ja forced');
      expect(RememberedTrack.ofKept('pt')?.kept, 'pt');
      expect(RememberedTrack.ofKept('pt-BR-x-later')?.kept, 'pt-BR');
      for (final text in [null, '', ' ', '-off', 'und', '{"language":"ja"}']) {
        expect(RememberedTrack.ofKept(text), isNull, reason: '$text');
      }
    });

    test('of the subtitles can be none at all, and of a sound never', () {
      final text = TrackChoice()..pickNone();
      final again = TrackChoice()..goOnFrom(text.kept, canBeNone: true);
      expect(again.isNone, isTrue);
      expect(again.kept, text.kept);
      final sound = TrackChoice()..goOnFrom(text.kept, canBeNone: false);
      expect(sound.isNone, isFalse);
      expect(sound.kept, isEmpty);
    });
  });
}
