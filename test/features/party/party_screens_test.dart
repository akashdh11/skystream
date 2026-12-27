// The party's screens before its film (batch 1, part 5; drawing w1): the sheet with
// the code and the people, the way in by a code, and what a TV's remote does there.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusGroup, FocusGroupKind, NfButton, NfCodeBox, NfIcons, NfQrCode;
import 'package:sky_data/sky_data.dart' show PrefKeys, Profile;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/browse/shared_title.dart' show SharedTitle;
import 'package:skystream/common/browse/title_seeds.dart'
    show titleSeedsProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/party/application/party_course.dart'
    show OwnFilm;
import 'package:skystream/features/party/application/party_session.dart';
import 'package:skystream/features/party/party.dart';
import 'package:skystream/features/party/presentation/party_sheet.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/settings_frame.dart';
import 'support/party_stage.dart';

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    'who begins one sees its code, who comes, and starts it for all',
    (tester) async {
      final stage = await _open(tester, film: const OwnFilm(film));
      expect(find.text('Watch party'), findsOneWidget);
      expect(find.text('Glass Harbor'), findsOneWidget);
      final going = _going(tester)!;
      expect(find.text(going.shownCode), findsOneWidget);
      expect(find.text('Mira (you)'), findsOneWidget);
      expect(find.text('Looking for a source'), findsOneWidget);
      stage.finder.finds();
      await settle(tester);
      expect(find.text('Host'), findsOneWidget);

      final ravi = stage.friend('Ravi');
      await settle(tester);
      expect(find.text('Ravi'), findsOneWidget);
      expect(find.text('Looking for a source'), findsOneWidget);
      ravi.line.found();
      await settle(tester);
      expect(find.text('Ready'), findsOneWidget);

      await _tap(tester, 'party-start');
      expect(stage.launches, hasLength(1));
      expect(ravi.now.room!.plays, isTrue);
      // The film closed: the way back stands where the party began.
      stage.closesPlayer();
      await settle(tester);
      expect(find.text('Start together'), findsNothing);
      await _tap(tester, 'party-back');
      expect(stage.launches, hasLength(2));
      await _end(tester, stage);
    },
  );

  testWidgets('an invitation has the title and the code in it', (tester) async {
    final stage = await _open(tester, film: const OwnFilm(film));
    await _tap(tester, 'party-share');
    expect(stage.shared, [
      'Watch Glass Harbor with me in SkyStream. Open Settings, choose Join with a '
          'code, and type ${_going(tester)!.shownCode}.',
    ]);
    await _end(tester, stage);
  });

  testWidgets('the code shows once the room is there', (tester) async {
    final stage = PartyStage()..holdsDoor = Completer<void>();
    await _open(tester, stage: stage, film: const OwnFilm(film));
    expect(find.byType(NfCodeBox), findsOneWidget);
    expect(find.text(_going(tester)!.shownCode), findsNothing);
    expect(findStop('party-share'), findsNothing);
    stage.holdsDoor!.complete();
    await settle(tester);
    expect(find.text(_going(tester)!.shownCode), findsOneWidget);
    expect(findStop('party-share'), findsOneWidget);
    await _end(tester, stage);
  });

  testWidgets('the first time it asks for a name, with the keyboard up', (
    tester,
  ) async {
    final stage = PartyStage(name: null);
    await _open(tester, stage: stage, film: const OwnFilm(film), begins: false);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(findStop('party-name'), 'Noor');
    await _tap(tester, 'party-start');
    expect(find.text('Noor (you)'), findsOneWidget);
    expect(stage.preferences.peek(PrefKeys.partyName), 'Noor');
    await _end(tester, stage);
  });

  testWidgets(
    "a profile's name goes out to nobody before the viewer has seen it, "
    'and another can be typed for parties',
    (tester) async {
      final stage = PartyStage(
        name: null,
        profile: const Profile(id: Profile.firstId, position: 0, name: 'Mum'),
      );
      await _open(
        tester,
        stage: stage,
        film: const OwnFilm(film),
        begins: false,
      );
      expect(_nameIn(tester), 'Mum');
      expect(tester.testTextInput.isVisible, isFalse);
      expect(stage.codes, isEmpty, reason: 'no room is made for a look');
      expect(_going(tester), isNull);
      await tester.enterText(findStop('party-name'), 'Noor');
      await _tap(tester, 'party-start');
      expect(find.text('Noor (you)'), findsOneWidget);
      expect(stage.preferences.peek(PrefKeys.partyName), 'Noor');
      expect((await stage.profiles.list()).single.name, 'Mum');
      await _end(tester, stage);
    },
  );

  testWidgets('left as it is, it stays the name of the profile', (
    tester,
  ) async {
    final stage = PartyStage(
      name: null,
      profile: const Profile(id: Profile.firstId, position: 0, name: 'Mum'),
    );
    await _open(tester, stage: stage, film: const OwnFilm(film));
    expect(find.text('Mum (you)'), findsOneWidget);
    expect(
      stage.preferences.peek(PrefKeys.partyName),
      isEmpty,
      reason: 'it goes along when the profile gets another',
    );
    await _end(tester, stage);
  });

  testWidgets('a profile that gets another name has it in the field, now and '
      'the next time', (tester) async {
    final stage = PartyStage(
      name: null,
      profile: const Profile(id: Profile.firstId, position: 0, name: 'Mum'),
    );
    await _open(tester, stage: stage);
    expect(_nameIn(tester), 'Mum');
    await stage.profiles.rename(Profile.firstId, 'Ida');
    await settle(tester);
    expect(_nameIn(tester), 'Ida');
    await tester.enterText(findStop('party-name'), 'Noor');
    await stage.profiles.rename(Profile.firstId, 'Ada');
    await settle(tester);
    expect(_nameIn(tester), 'Noor', reason: 'typed is typed');
    Navigator.of(tester.element(find.byType(PartySheet))).pop();
    await settle(tester);
    await stage.profiles.rename(Profile.firstId, 'Ona');
    await settle(tester);
    await _tap(tester, 'page.open');
    await settle(tester);
    expect(_nameIn(tester), 'Ona');
    await _end(tester, stage);
  });

  testWidgets('who comes by the code sees it too', (tester) async {
    final stage = PartyStage(
      name: null,
      profile: const Profile(id: Profile.firstId, position: 0, name: 'Mum'),
    );
    await _open(tester, stage: stage);
    expect(_nameIn(tester), 'Mum');
    await _end(tester, stage);
  });

  testWidgets('somebody comes in by the code', (tester) async {
    final stage = PartyStage();
    await _open(tester, stage: stage);
    expect(findStop('party-code'), findsOneWidget);
    // Not a code at all.
    await tester.enterText(findStop('party-code'), 'M4K');
    await _tapText(tester, 'Join');
    expect(find.text('A code has eight letters and numbers.'), findsOneWidget);
    expect(stage.codes, isEmpty);
    // Nobody has it.
    await tester.enterText(findStop('party-code'), 'm4k7-px2q');
    await tester.pump();
    expect(find.text('A code has eight letters and numbers.'), findsNothing);
    await _tapText(tester, 'Join');
    expect(stage.codes, ['M4K7PX2Q']);
    expect(
      find.text('No party has this code. It may be over.'),
      findsOneWidget,
    );
    // What the viewer types next takes the word away.
    await tester.enterText(findStop('party-code'), 'm4k7px2');
    await tester.pump();
    expect(find.text('No party has this code. It may be over.'), findsNothing);

    final ravi = stage.friend('Ravi', isHost: true);
    await settle(tester);
    ravi.line.pick(pier, at: Duration.zero, plays: false);
    await tester.enterText(findStop('party-code'), 'm4k7px2q');
    await _tapText(tester, 'Join');
    // The slow key of a code is made once.
    expect(stage.codes, ['M4K7PX2Q']);
    expect(find.text('Ravi'), findsOneWidget);
    expect(find.text('Mira (you)'), findsOneWidget);
    expect(find.text('Pier Nine · S2 E3'), findsOneWidget);
    expect(find.text('The host starts the film.'), findsOneWidget);
    expect(findStop('party-start'), findsNothing);
    expect(findStop('party-everyone'), findsNothing);
    await _end(tester, stage);
  });

  group("on somebody's own server", () {
    final invitation = PartyInvitation('M4K7PX2Q', own);

    testWidgets('a pasted invitation leaves its code there and names the '
        'server, and only a yes goes to it', (tester) async {
      final stage = PartyStage()..friend('Ravi', isHost: true);
      await _open(tester, stage: stage);
      await tester.enterText(
        findStop('party-code'),
        'Watch Glass Harbor with me: ${invitation.link}',
      );
      await settle(tester);
      expect(_codeIn(tester), 'M4K7 PX2Q');
      expect(
        find.text('This watch party is on the server own.example.'),
        findsOneWidget,
      );
      await _tapText(tester, 'Join');
      expect(find.text('Connect to own.example?'), findsOneWidget);
      expect(focusedStopId(), 'confirm.cancel');
      await _tap(tester, 'confirm.cancel');
      expect(stage.codes, isEmpty);
      expect(_going(tester), isNull);

      await _tapText(tester, 'Join');
      await _tapText(tester, 'Connect');
      expect(stage.codes, ['M4K7PX2Q']);
      expect(stage.servers, [own]);
      expect(find.text('Ravi'), findsOneWidget);
      await _end(tester, stage);
    });

    testWidgets('one that was opened stands in the form, and goes nowhere by '
        'itself', (tester) async {
      final stage = await _open(tester, invitation: invitation);
      expect(_codeIn(tester), 'M4K7 PX2Q');
      expect(find.text('Connect to own.example?'), findsNothing);
      await _tapText(tester, 'Join');
      expect(find.text('Connect to own.example?'), findsOneWidget);
      expect(stage.codes, isEmpty);
      await _tapText(tester, 'Connect');
      expect(stage.servers, [own]);
      expect(
        find.text('No party has this code. It may be over.'),
        findsOneWidget,
      );
      // The yes was for this server, and stands as long as the form does.
      await _tapText(tester, 'Join');
      expect(find.text('Connect to own.example?'), findsNothing);
      // Another code is no invitation: it is asked for where this device is.
      await tester.enterText(findStop('party-code'), 'AAAA3333');
      await settle(tester);
      expect(
        find.text('This watch party is on the server own.example.'),
        findsNothing,
      );
      await _tapText(tester, 'Join');
      expect(stage.servers.last, ours);
      await _end(tester, stage);
    });

    testWidgets('who uses that server anyway is not asked', (tester) async {
      final stage = PartyStage()..uses(own);
      await _open(tester, stage: stage, invitation: invitation);
      await _tapText(tester, 'Join');
      expect(stage.servers, [own]);
      await _end(tester, stage);
    });

    testWidgets('a code that isn’t there can be looked for on SkyStream’s', (
      tester,
    ) async {
      final stage = PartyStage()
        ..uses(own)
        ..empty.add(own)
        ..friend('Ravi', isHost: true);
      await _open(tester, stage: stage);
      await tester.enterText(findStop('party-code'), 'M4K7PX2Q');
      await _tapText(tester, 'Join');
      expect(stage.servers, [own]);
      expect(find.text('Ravi'), findsNothing);
      await _tap(tester, 'party-ours');
      expect(stage.servers, [own, ours]);
      expect(find.text('Ravi'), findsOneWidget);
      await _end(tester, stage);
    });

    testWidgets('who doesn’t know of such servers learns where the whole '
        'invitation goes', (tester) async {
      final stage = await _open(tester);
      await tester.enterText(findStop('party-code'), 'M4K7PX2Q');
      await _tapText(tester, 'Join');
      expect(
        find.text(
          'If it is on a server of its own, paste the whole invitation here.',
        ),
        findsOneWidget,
      );
      expect(findStop('party-ours'), findsNothing);
      await _end(tester, stage);
    });

    testWidgets('a party there is handed on as an invitation, with its '
        'picture', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final stage = PartyStage()..uses(own);
      await _open(tester, stage: stage, film: const OwnFilm(film));
      final going = _going(tester)!;
      final link = PartyInvitation(going.code, own).link;
      expect(tester.widget<NfQrCode>(find.byType(NfQrCode)).data, link);
      expect(find.text(going.shownCode), findsOneWidget);
      await _tap(tester, 'party-code');
      expect(copied, link);
      await _tap(tester, 'party-share');
      expect(stage.shared, [
        'Watch Glass Harbor with me in SkyStream. Open this link, or open '
            'Settings in SkyStream, choose Join with a code, and paste it there: '
            '$link',
      ]);
      await _end(tester, stage);
    });

    testWidgets('on SkyStream’s server nothing of it shows', (tester) async {
      final stage = await _open(tester, film: const OwnFilm(film));
      expect(find.byType(NfQrCode), findsNothing);
      expect(find.textContaining('server'), findsNothing);
      await _end(tester, stage);
    });

    testWidgets('a running party stays, whatever link is opened', (
      tester,
    ) async {
      final stage = await _open(tester, film: const OwnFilm(film));
      final code = _going(tester)!.code;
      Navigator.of(tester.element(find.byType(PartySheet))).pop();
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect(find.text("You're still in the watch party."), findsNothing);
      unawaited(
        showParty(
          tester.element(find.byType(NfButton).first),
          invitation: invitation,
        ),
      );
      await settle(tester);
      expect(_going(tester)!.code, code);
      expect(find.text('Mira (you)'), findsOneWidget);
      expect(find.text("You're still in the watch party."), findsOneWidget);
      expect(stage.codes, [code]);
      await _end(tester, stage);
    });

    for (final (preset, scale, locale) in [
      (FormFactorPreset.phonePortrait, 2.0, null),
      (FormFactorPreset.phoneLandscape, 1.0, null),
      (FormFactorPreset.desktopNarrow, 1.0, const Locale('ar')),
      (FormFactorPreset.tv, 1.4, const Locale('kn')),
    ]) {
      testWidgets('its invitation fits: ${preset.name}, $scale, '
          '${locale ?? 'en'}', (tester) async {
        final stage = PartyStage()
          ..uses(
            ServerAddress.of(
              'https://sync-and-party.a-long-name-of-somebody.workers.dev',
            )!,
          );
        await _open(
          tester,
          stage: stage,
          film: const OwnFilm(film),
          preset: preset,
          textScale: scale,
          locale: locale,
        );
        expect(find.byType(NfQrCode), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _end(tester, stage);
      });
    }
  });

  testWidgets('nobody has it: the page on TMDB finds sources', (tester) async {
    final stage = PartyStage();
    stage.friend('Ravi', isHost: true);
    await _join(tester, stage);
    stage.friend('Zoe');
    await settle(tester);
    // The host's own line picks.
    final ravi = stage.friends.first
      ..line.pick(listed, at: Duration.zero, plays: false);
    await settle(tester);
    stage.finder.findsNothing();
    await settle(tester);
    expect(
      find.text(
        'None of your extensions has it. Pick a source yourself, and it joins the others.',
      ),
      findsOneWidget,
    );
    expect(ravi.now.room!.members.where((it) => it.hasNone), hasLength(1));
    await _tap(tester, 'party-find');
    expect(stage.targets.single, listed.onTmdb);
    expect(find.byType(PartySheet), findsNothing);
    final seed = ProviderScope.containerOf(
      tester.element(find.byType(_Page)),
      listen: false,
    ).read(titleSeedsProvider).take(listed.onTmdb!);
    expect(seed!.isAsked, isTrue);
    expect(find.text("You're still in the watch party."), findsNothing);
    await _end(tester, stage);
  });

  testWidgets("an add-on's title: its sources are the viewer's to pick", (
    tester,
  ) async {
    final stage = PartyStage();
    stage.friend('Ravi', isHost: true);
    await _join(tester, stage);
    stage.friends.first.line.pick(film, at: Duration.zero, plays: false);
    await settle(tester);
    stage.finder.finds(byHand: true);
    await settle(tester);
    expect(
      find.text('Pick a source, and it joins the others.'),
      findsOneWidget,
    );
    await _tap(tester, 'party-find');
    expect(stage.targets, hasLength(1));
    expect(stage.launches, isEmpty);
    await _end(tester, stage);
  });

  testWidgets('who closes the sheet is still in it, and is told', (
    tester,
  ) async {
    final stage = await _open(tester, film: const OwnFilm(film));
    Navigator.of(tester.element(find.byType(PartySheet))).pop();
    await settle(tester);
    expect(find.byType(PartySheet), findsNothing);
    expect(_going(tester), isNotNull);
    expect(find.text("You're still in the watch party."), findsOneWidget);
    await _tapText(tester, 'Open', last: true);
    expect(find.byType(PartySheet), findsOneWidget);
    expect(stage.codes, hasLength(1));
    await _tap(tester, 'party-leave');
    expect(_going(tester), isNull);
    expect(find.byType(PartySheet), findsNothing);
    await _end(tester, stage);
  });

  testWidgets('who closes it before the room is there leaves', (tester) async {
    final stage = PartyStage()..holdsDoor = Completer<void>();
    await _open(tester, stage: stage, film: const OwnFilm(film));
    Navigator.of(tester.element(find.byType(PartySheet))).pop();
    await settle(tester);
    expect(_going(tester), isNull);
    expect(find.text("You're still in the watch party."), findsNothing);
    await _end(tester, stage);
  });

  testWidgets('the host lets the others pause, and shows another film', (
    tester,
  ) async {
    final stage = await _open(tester, film: const OwnFilm(film));
    expect(stage.server.everyone, isTrue);
    await _tap(tester, 'party-everyone');
    expect(stage.server.everyone, isFalse);
    Navigator.of(tester.element(find.byType(PartySheet))).pop();
    await settle(tester);
    // On the page of another title.
    unawaited(
      showParty(
        tester.element(find.byType(NfButton).first),
        film: const OwnFilm(pier),
      ),
    );
    await settle(tester);
    expect(find.text('Glass Harbor'), findsOneWidget);
    expect(find.text('Switch to Pier Nine · S2 E3'), findsOneWidget);
    await _tap(tester, 'party-switch');
    expect(_going(tester)!.now.title, pier);
    expect(findStop('party-switch'), findsNothing);
    await _end(tester, stage);
  });

  testWidgets('what the party has moved on from is not offered again', (
    tester,
  ) async {
    final stage = await _open(tester, film: const OwnFilm(pier));
    final next = SharedTitle(
      name: pier.name,
      isFilm: false,
      season: pier.season,
      episode: pier.episode! + 1,
    );
    ProviderScope.containerOf(tester.element(find.byType(PartySheet)))
        .read(partySessionProvider.notifier)
        .pick(OwnFilm(next));
    await settle(tester);
    expect(_going(tester)!.now.title, next);
    expect(findStop('party-leave'), findsOneWidget);
    expect(findStop('party-switch'), findsNothing);
    await _end(tester, stage);
  });

  testWidgets('the row in Settings asks for the code', (tester) async {
    final stage = PartyStage();
    final tree = SettingsTree([
      [
        SettingsSection(
          id: 'general',
          title: (l10n) => l10n.general,
          line: (l10n, _) => l10n.settingsGeneralLine,
          icon: NfIcons.settings,
          page: SettingsPageSpec(
            id: 'general',
            title: (l10n) => l10n.general,
            groups: [
              SettingsGroup(id: 'party', rows: [partyJoinRow]),
            ],
          ),
        ),
      ],
    ]);
    await pumpParty(tester, stage, settingsPageAt('general', tree: tree));
    await settle(tester);
    await _tapText(tester, 'Join with a code');
    expect(findStop('party-code'), findsOneWidget);
    await _end(tester, stage);
    // Without a server there is nothing to join.
    await pumpParty(
      tester,
      stage,
      settingsPageAt('general', tree: tree),
      hasServer: false,
    );
    await settle(tester);
    expect(find.text('Join with a code'), findsNothing);
    await _end(tester, stage);
  });

  testWidgets('without a net it says so, and the next try is a new one', (
    tester,
  ) async {
    final stage = PartyStage()..server.isReachable = false;
    await _open(tester, stage: stage, film: const OwnFilm(film));
    await settle(tester, 300);
    expect(
      find.text("The party can't be reached. Check your connection."),
      findsOneWidget,
    );
    await _tap(tester, 'party-close');
    expect(_going(tester), isNull);
    stage.server.isReachable = true;
    await _tap(tester, 'page.open');
    await _tap(tester, 'party-start');
    expect(find.text('Mira (you)'), findsOneWidget);
    await _end(tester, stage);
  });

  testWidgets('a TV: the main button first, the people below, Back closes', (
    tester,
  ) async {
    final stage = PartyStage();
    await _open(
      tester,
      stage: stage,
      film: const OwnFilm(film),
      preset: FormFactorPreset.tv,
    );
    stage.finder.finds();
    await settle(tester);
    expectFocus('party-start');
    expect(findStop('party-share'), findsNothing);
    expect(find.text('Copy code'), findsNothing);
    await press(tester, 'D');
    expectFocus('party-everyone');
    await press(tester, 'D');
    expectFocus('party-leave');
    await press(tester, 'UU');
    expectFocus('party-start');
    await press(tester, 'O');
    await settle(tester);
    expect(stage.launches, hasLength(1));
    stage.closesPlayer();
    await settle(tester);
    await press(tester, 'B');
    await settle(tester);
    expect(find.byType(PartySheet), findsNothing);
    expectFocus('page.open');
    await _end(tester, stage);
  });

  testWidgets('a computer copies the code and has nothing to share it with', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    // Left as it is, it would fail the tests after this one too.
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final stage = await _open(
      tester,
      film: const OwnFilm(film),
      preset: FormFactorPreset.desktop,
    );
    expect(findStop('party-share'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('^Copy code: ')), findsOneWidget);
    await _end(tester, stage);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('on an Arabic page an English name keeps its beginning', (
    tester,
  ) async {
    const long = SharedTitle(
      name:
          'The Long Way Down to the Harbour of Glass and Salt, and Back Again',
      isFilm: true,
    );
    final stage = await _open(
      tester,
      film: const OwnFilm(long),
      textScale: 2,
      locale: const Locale('ar'),
    );
    stage.friend('Somebody with a name that goes on for long');
    await settle(tester);
    for (final name in ['The Long Way Down', 'Somebody with a name']) {
      final line = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.textContaining(name),
          matching: find.byType(RichText),
        ),
      );
      expect(line.didExceedMaxLines, isTrue, reason: name);
      // Cut at the paragraph's end, which is the name's own then.
      expect(line.textDirection, TextDirection.ltr, reason: name);
      final page = tester.getRect(find.byType(PartySheet));
      expect(
        tester.getRect(find.textContaining(name)).right,
        greaterThan(page.center.dx),
        reason: 'it stands at the start of the page',
      );
    }
    await _end(tester, stage);
  });

  // Ten people with long names, in the longest and the shortest window.
  for (final (preset, scale, locale) in [
    (FormFactorPreset.phonePortrait, 2.0, null),
    (FormFactorPreset.phoneLandscape, 1.0, null),
    (FormFactorPreset.phonePortrait, 1.0, const Locale('ar')),
    (FormFactorPreset.desktopNarrow, 1.0, const Locale('hi')),
    (FormFactorPreset.tv, 1.4, const Locale('kn')),
  ]) {
    testWidgets('it fits: ${preset.name}, $scale, ${locale ?? 'en'}', (
      tester,
    ) async {
      final stage = await _open(
        tester,
        film: const OwnFilm(pier),
        preset: preset,
        textScale: scale,
        locale: locale,
      );
      for (var i = 0; i < 9; i++) {
        stage.friend('Somebody with a name that goes on for long $i');
      }
      await settle(tester);
      expect(_going(tester)!.room!.members, hasLength(10));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(findStop('party-leave'));
      await settle(tester);
      await _tap(tester, 'party-leave');
      expect(_going(tester), isNull);
      await _end(tester, stage);
    });
  }
}

/// A page with one button, which opens the party.
class _Page extends StatelessWidget {
  const _Page(this.film, this.invitation);

  final OwnFilm? film;
  final PartyInvitation? invitation;

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: 'page',
    kind: FocusGroupKind.list,
    child: Center(
      child: NfButton(
        label: 'To it',
        stopId: 'page.open',
        autofocus: true,
        onPressed: () =>
            unawaited(showParty(context, film: film, invitation: invitation)),
      ),
    ),
  );
}

PartyGoing? _going(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(_Page, skipOffstage: false)),
  listen: false,
).read(partySessionProvider);

/// Opens the page's party. With a [film] it goes on to begin one, unless not to
/// ([begins]).
Future<PartyStage> _open(
  WidgetTester tester, {
  PartyStage? stage,
  OwnFilm? film,
  PartyInvitation? invitation,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  double textScale = 1,
  Locale? locale,
  bool begins = true,
}) async {
  final it = stage ?? PartyStage();
  await pumpParty(
    tester,
    it,
    _Page(film, invitation),
    preset: preset,
    textScale: textScale,
    locale: locale,
  );
  if (preset.isTv) {
    await tester.pump();
    await press(tester, 'O');
    await settle(tester);
  } else {
    await _tap(tester, 'page.open');
  }
  if (film == null || !begins || _going(tester) != null) return it;
  preset.isTv ? await press(tester, 'O') : await _tap(tester, 'party-start');
  await settle(tester);
  return it;
}

/// What stands in the field for the viewer's name, or in the one for the code.
String _nameIn(WidgetTester tester) => _textIn(tester, 'party-name');
String _codeIn(WidgetTester tester) => _textIn(tester, 'party-code');

String _textIn(WidgetTester tester, String stop) => tester
    .widget<EditableText>(
      find.descendant(of: findStop(stop), matching: find.byType(EditableText)),
    )
    .controller
    .text;

/// Into the party that a friend has made.
Future<void> _join(WidgetTester tester, PartyStage stage) async {
  await _open(tester, stage: stage);
  await tester.enterText(findStop('party-code'), 'M4K7PX2Q');
  await _tapText(tester, 'Join');
}

Future<void> _tap(WidgetTester tester, String stop) async {
  await tester.ensureVisible(findStop(stop));
  await tester.pump();
  await tester.tap(findStop(stop));
  await settle(tester);
}

Future<void> _tapText(
  WidgetTester tester,
  String text, {
  bool last = false,
}) async {
  final it = find.text(text);
  await tester.tap(last ? it.last : it);
  await settle(tester);
}

/// Everybody goes, so that no timer is left.
Future<void> _end(WidgetTester tester, PartyStage stage) async {
  await tester.pumpWidget(const SizedBox());
  stage.end();
  await settle(tester, 100);
}
