import 'dart:async' show Completer, unawaited;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfCheck, NfCheckValue, NfTextField, NfToastHost;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/sync.dart' show SyncDevice;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/files/user_files.dart';
import 'package:skystream/common/profiles/last_restore.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/sync/sync.dart' show SyncState;
import 'package:skystream/features/backup/application/backup_contents.dart';
import 'package:skystream/features/backup/backup.dart';
import 'package:skystream/features/settings/settings.dart'
    show SettingsNote, SettingsPlacePage, SettingsScreen;

import '../../support/app_golden.dart';
import '../sync/support/stand_in_sync.dart' show madeUpDevice;
import 'support.dart';

const _name = 'SkyStream backup 2026-12-28.skybackup';

final _tree = SettingsTree([
  [
    SettingsSection(
      id: 'backup',
      title: (_) => 'Backup & sync',
      line: (_, _) => '',
      icon: backupSaveRow.icon,
      page: SettingsPageSpec(
        id: 'backup',
        title: (_) => 'Backup & sync',
        groups: [
          SettingsGroup(
            id: 'backup',
            rows: [backupSaveRow, backupRestoreRow, backupUndoRow],
          ),
        ],
      ),
    ),
  ],
]);

Future<void> _pump(
  WidgetTester tester,
  Household home, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
}) async {
  final at = SettingsPlace.tryParse('backup')!;
  await pumpAppScreen(
    tester,
    preset.isTv
        ? SettingsScreen(
            tree: _tree,
            open: at,
            twoPanes: true,
            onGo: (_) {},
            note: SettingsNote()..leave(at),
          )
        : SettingsPlacePage(tree: _tree, place: at, onGo: (_) {}),
    preset: preset,
    locale: locale,
    container: home.container,
    around: (navigator) => NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: navigator,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Goes down with the remote until [stop] has the focus.
Future<void> _goTo(WidgetTester tester, String stop) async {
  for (var steps = 0; focusedStopId() != stop; steps++) {
    if (steps == 14) fail('no way down to $stop, but to ${focusedStopId()}');
    await press(tester, 'D');
    await tester.pumpAndSettle();
  }
}

/// Whether the row or the line of the form at [stop] is ticked.
bool _isTicked(WidgetTester tester, String stop) =>
    tester
        .widget<NfCheck>(
          find.descendant(of: findStop(stop), matching: find.byType(NfCheck)),
        )
        .value ==
    NfCheckValue.on;

/// What a backup of [home] holds.
Future<Uint8List> _bytesOf(
  Household home, {
  Set<String> profiles = everybody,
  String? password,
}) async => (await home.backups().make(
  profiles: profiles,
  unlocked: const {mayaId},
  password: password,
)).bytes;

void main() {
  useDeviceSettings();
  group('saving', () {
    testWidgets(
      'takes one press more for who is alone, and says where the file '
      'is',
      (tester) async {
        final home = Household()
          ..add(PortableKind.bookmark, 'film', {
            'name': 'A',
          }, profile: Profile.firstId);
        await _pump(tester, home);
        await _tap(tester, find.text('Save a backup'));
        expect(find.textContaining('Anyone who has the file'), findsOneWidget);
        expect(find.text('Profiles'), findsNothing);
        await _tap(tester, findStop('form.save'));
        expect(home.files.written.keys, [_name]);
        expect(find.text('Backup saved'), findsOneWidget);
        expect(findStop('form.save'), findsNothing);
        final contents = BackupContents.open(home.files.written[_name]!);
        expect(contents.isSealed, isFalse);
        expect(contents.about.system, BackupSystem.macos);
      },
    );

    testWidgets('with a password takes it twice', (tester) async {
      final home = Household.full();
      await _pump(tester, home);
      await _tap(tester, find.text('Save a backup'));
      await _tap(tester, findStop('form.sealed'));
      expect(find.textContaining('Without the password nobody'), findsOne);
      final fields = find.byType(NfTextField);
      Future<void> save(String password, String again) async {
        await tester.enterText(fields.first, password);
        await tester.enterText(fields.last, again);
        await tester.pump();
        await _tap(tester, findStop('form.save'));
      }

      await save('सात अक्षर'.substring(0, 5), 'x');
      expect(find.text('At least 8 characters'), findsOneWidget);
      await save(backupPassword, '$backupPassword ');
      expect(find.text('The two passwords are not the same'), findsOneWidget);
      expect(home.files.written, isEmpty);
      await save(backupPassword, backupPassword);
      final bytes = home.files.written[_name]!;
      expect(
        () => BackupContents.open(bytes),
        throwsA(isA<BackupFileException>()),
      );
      expect(
        BackupContents.open(bytes, password: backupPassword).parts,
        BackupPart.values.toSet(),
      );
    });

    testWidgets('leaves out who is locked until their PIN was given', (
      tester,
    ) async {
      final home = Household.full();
      await _pump(tester, home);
      Future<List<String?>> saved() async {
        await _tap(tester, findStop('form.save'));
        final bytes = home.files.written.remove(_name)!;
        return [
          for (final profile in BackupContents.open(bytes).profiles)
            profile.name,
        ];
      }

      await _tap(tester, find.text('Save a backup'));
      expect(_isTicked(tester, 'form.profile-1'), isFalse);
      expect(await saved(), ['Akira', 'Ravi']);

      await _tap(tester, find.text('Save a backup'));
      await _tap(tester, find.text('Maya, asks for a PIN'));
      expect(find.text('PIN for Maya'), findsOneWidget);
      await typePin(tester, '4711');
      expect(_isTicked(tester, 'form.profile-1'), isTrue);
      await _tap(tester, findStop('form.profile-0'));
      expect(await saved(), ['Maya', 'Ravi']);
    });

    testWidgets('of nobody is no backup', (tester) async {
      final home = Household.full();
      await _pump(tester, home);
      await _tap(tester, find.text('Save a backup'));
      await _tap(tester, findStop('form.profile-0'));
      await _tap(tester, findStop('form.profile-2'));
      await _tap(tester, findStop('form.save'));
      expect(find.text('Tick a profile'), findsOneWidget);
      expect(home.files.written, isEmpty);
    });

    testWidgets('keeps the form when the window is left, and when it fails', (
      tester,
    ) async {
      final home = Household()..files.leaves = true;
      await _pump(tester, home);
      await _tap(tester, find.text('Save a backup'));
      await _tap(tester, findStop('form.save'));
      expect(findStop('form.save'), findsOneWidget);
      for (final (failure, says) in [
        (const FilesNotAllowed(), 'may not'),
        (StateError('/a/path'), "The backup couldn't be saved"),
      ]) {
        home.files.failure = failure;
        await _tap(tester, findStop('form.save'));
        expect(find.textContaining(says), findsOneWidget);
        expect(find.textContaining('/a/path'), findsNothing);
      }
    });

    testWidgets('on a computer says under which name', (tester) async {
      final home = Household();
      await _pump(tester, home, preset: FormFactorPreset.desktop);
      await _tap(tester, find.text('Save a backup'));
      await _tap(tester, findStop('form.save'));
      expect(find.text('Saved as $_name'), findsOneWidget);
    });

    testWidgets('on a TV names the sync, where there is one to turn on', (
      tester,
    ) async {
      final hint = find.textContaining('Sync is easier');
      for (final (preset, isOffered, isOn, shows) in [
        (FormFactorPreset.tv, true, false, findsOneWidget),
        (FormFactorPreset.tv, true, true, findsNothing),
        (FormFactorPreset.tv, false, false, findsNothing),
        (FormFactorPreset.phonePortrait, true, false, findsNothing),
      ]) {
        final home = Household(
          isSyncOffered: isOffered,
          sync: SyncState(isOn: isOn),
        );
        await _pump(tester, home, preset: preset);
        await _tap(tester, findStop('settings-backup.save'));
        expect(findStop('form.sealed'), findsOneWidget);
        expect(hint, shows, reason: '$preset $isOffered $isOn');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('on a TV writes into Downloads', (tester) async {
      final home = Household();
      await _pump(tester, home, preset: FormFactorPreset.tv);
      await _goTo(tester, 'settings-backup.save');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('form.sealed');
      await _goTo(tester, 'form.save');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text('Saved as Download/Skystream/$_name'), findsOneWidget);
      expectFocus('settings-backup.save');
    });
  });

  group('restoring', () {
    testWidgets('shows what is in it, adds what is ticked, and can be undone', (
      tester,
    ) async {
      final from = Household.full();
      final home = Household()
        ..add(PortableKind.bookmark, 'own', {
          'name': 'Own',
        }, profile: Profile.firstId)
        ..files.picked = await _bytesOf(from);
      final before = home.all;
      await _pump(tester, home);
      expect(find.text('Undo the last restore'), findsNothing);
      await _tap(tester, find.text('Restore from a file'));
      expect(
        find.textContaining('SkyStream backup from macOS, Dec 28, 2026'),
        findsOneWidget,
      );
      expect(find.text('4 titles · 4 episodes'), findsOneWidget);
      expect(find.text('Only in a backup with a password'), findsOneWidget);
      await _tap(tester, findStop('restore.profile-2'));
      await _tap(tester, findStop('restore.profile-1'));
      expect(find.text('1 title · 1 episode'), findsOneWidget);
      await _tap(tester, findStop('restore.settings'));
      await _tap(tester, findStop('restore.restore'));
      expect(find.text('Backup restored'), findsOneWidget);
      expect(find.textContaining('An add-on'), findsOneWidget);
      await _tap(tester, find.text('OK'));
      expect(findStop('restore.restore'), findsNothing);
      expect(home.keysOf(PortableKind.bookmark, profile: Profile.firstId), {
        'own',
        'film-a',
      });
      expect(home.keysOf(PortableKind.bookmark, profile: raviId), isEmpty);
      expect(home.keysOf(PortableKind.setting), isEmpty);

      await _tap(tester, find.text('Undo the last restore'));
      expect(find.text('Undo the last restore?'), findsOneWidget);
      await _tap(tester, find.text('Undo restore'));
      expect(find.text('Restore undone'), findsOneWidget);
      expect(find.text('Undo the last restore'), findsNothing);
      expect(home.all.difference(before).where(_isNoProfile), isEmpty);
      expect(before.difference(home.all), isEmpty);
    });

    testWidgets('that replaces asks first', (tester) async {
      final from = Household.full();
      final home = Household()
        ..add(PortableKind.bookmark, 'own', {
          'name': 'Own',
        }, profile: Profile.firstId)
        ..files.picked = await _bytesOf(from, profiles: {Profile.firstId});
      await _pump(tester, home);
      await _tap(tester, find.text('Restore from a file'));
      // One profile, which is locked nowhere: there is nothing to choose.
      expect(findStop('restore.profile-0'), findsNothing);
      await _tap(tester, findStop('restore.way.replace'));
      expect(find.textContaining('is deleted here'), findsOneWidget);
      await _tap(tester, findStop('restore.restore'));
      expect(find.text('Replace what is here?'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      expect(home.keysOf(PortableKind.bookmark, profile: Profile.firstId), {
        'own',
      });
      await _tap(tester, findStop('restore.restore'));
      await _tap(tester, find.text('Replace').last);
      expect(find.text('Backup restored'), findsOneWidget);
      expect(home.keysOf(PortableKind.bookmark, profile: Profile.firstId), {
        'film-a',
      });
    });

    testWidgets('names the one person of a file while somebody else is here', (
      tester,
    ) async {
      final from = Household.full();
      final home = Household(
        profiles: const [
          Profile(id: Profile.firstId, position: 0),
          Profile(id: raviId, position: 1, name: 'Ravi'),
        ],
      )..files.picked = await _bytesOf(from, profiles: {raviId});
      await _pump(tester, home);
      await _tap(tester, find.text('Restore from a file'));
      expect(
        find.descendant(
          of: findStop('restore.profile-0'),
          matching: find.text('Ravi'),
        ),
        findsOneWidget,
      );
      expect(_isTicked(tester, 'restore.profile-0'), isTrue);
      await _tap(tester, findStop('restore.restore'));
      expect(find.text('Backup restored'), findsOneWidget);
      expect(home.keysOf(PortableKind.bookmark, profile: raviId), {'film-a'});
      expect(
        home.keysOf(PortableKind.bookmark, profile: Profile.firstId),
        isEmpty,
      );
    });

    testWidgets('says that the other devices change too, before it replaces '
        'and before it is undone', (tester) async {
      final says = find.textContaining('Your other devices that sync');
      for (final (others, shows) in [
        ([madeUpDevice('Made-up TV')], findsOneWidget),
        (<SyncDevice>[], findsNothing),
      ]) {
        final home =
            Household(
                isSyncOffered: true,
                sync: SyncState(isOn: true, others: others),
              )
              ..add(PortableKind.bookmark, 'own', {
                'name': 'Own',
              }, profile: Profile.firstId)
              ..files.picked = await _bytesOf(
                Household.full(),
                profiles: {Profile.firstId},
              );
        await _pump(tester, home);
        await _tap(tester, find.text('Restore from a file'));
        await _tap(tester, findStop('restore.way.replace'));
        await _tap(tester, findStop('restore.restore'));
        expect(find.text('Replace what is here?'), findsOneWidget);
        expect(says, shows);
        await _tap(tester, find.text('Replace').last);
        await _tap(tester, find.text('OK'));
        await _tap(tester, find.text('Undo the last restore'));
        expect(find.text('Undo the last restore?'), findsOneWidget);
        expect(says, shows);
        await tester.pumpWidget(const SizedBox.shrink());
        LastRestore.forget();
      }
    });

    testWidgets('of which a part can not be read only adds, also after one '
        'that was to replace', (tester) async {
      final home = Household();
      final whole = await _bytesOf(
        Household.full(),
        profiles: {Profile.firstId},
      );
      final file = BackupFile.parse(whole);
      home.files.picked = whole;
      await _pump(tester, home);
      await _tap(tester, find.text('Restore from a file'));
      await _tap(tester, findStop('restore.way.replace'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      home.files.picked = writeBackupFile(
        about: file.about,
        body: Uint8List.fromList([
          ...file.open(),
          ...'{"kind":"later"}\n'.codeUnits,
        ]),
      );
      await _tap(tester, find.text('Restore from a file'));
      expect(findStop('restore.way.keep'), findsNothing);
      expect(find.textContaining('it can only be added'), findsOneWidget);
      await _tap(tester, findStop('restore.restore'));
      expect(find.text('Replace what is here?'), findsNothing);
      expect(find.text('Backup restored'), findsOneWidget);
      expect(find.textContaining("1 entry couldn't be read."), findsOneWidget);
    });

    testWidgets('asks for the password until it is right', (tester) async {
      final home = Household()
        ..files.picked = await _bytesOf(
          Household.full(),
          password: backupPassword,
        );
      await _pump(tester, home);
      await _tap(tester, find.text('Restore from a file'));
      expect(find.textContaining('This backup is protected'), findsOneWidget);
      await tester.enterText(find.byType(NfTextField), 'another one');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text("That's not its password"), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(find.byType(NfTextField), backupPassword);
      await tester.pump();
      expect(find.text("That's not its password"), findsNothing);
      await _tap(tester, findStop('restore.open'));
      expect(find.text('Sign-ins, passwords and API keys'), findsOneWidget);
      expect(_isTicked(tester, 'restore.accounts'), isTrue);
    });

    testWidgets(
      'asks for the PIN of who is locked here, whatever stands in the '
      'file',
      (tester) async {
        final from = Household()
          ..add(PortableKind.profile, Profile.firstId, {'name': 'Theirs'})
          ..add(PortableKind.bookmark, 'theirs', {
            'name': 'T',
          }, profile: Profile.firstId);
        final home = Household(
          profiles: const [
            Profile(
              id: Profile.firstId,
              position: 0,
              name: 'Akira',
              hasPin: true,
            ),
          ],
        )..files.picked = await _bytesOf(from, profiles: {Profile.firstId});
        await _pump(tester, home);
        await _tap(tester, find.text('Restore from a file'));
        expect(_isTicked(tester, 'restore.profile-0'), isFalse);
        expect(
          tester.widget<NfButton>(_restoreButton).onPressed,
          isNull,
          reason: 'a bookmark belongs to somebody',
        );
        await _tap(tester, findStop('restore.profile-0'));
        expect(find.text('PIN for Akira'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_isTicked(tester, 'restore.profile-0'), isFalse);
        await _tap(tester, findStop('restore.profile-0'));
        await typePin(tester, '4711');
        expect(_isTicked(tester, 'restore.profile-0'), isTrue);
        await _tap(tester, findStop('restore.restore'));
        expect(find.text('Backup restored'), findsOneWidget);
        await _tap(tester, find.text('OK'));

        // The undo changes the same person, so it asks too.
        await _tap(tester, find.text('Undo the last restore'));
        await _tap(tester, find.text('Undo restore'));
        expect(find.text('PIN for Akira'), findsOneWidget);
        await typePin(tester, '4711');
        expect(find.text('Restore undone'), findsOneWidget);
      },
    );

    testWidgets('says why a file is none, and offers nothing else', (
      tester,
    ) async {
      final home = Household()..files.picked = Uint8List(40);
      await _pump(tester, home);
      await _tap(tester, find.text('Restore from a file'));
      expect(find.text("This file isn't a SkyStream backup."), findsOneWidget);
      expect(findStop('restore.restore'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      home.files.pickFailure = const FileTooLarge();
      await _tap(tester, find.text('Restore from a file'));
      expect(find.text('This is too large for a backup.'), findsOneWidget);
      expect(find.text('Restore'), findsNothing);
    });

    testWidgets('can not be left half way', (tester) async {
      final home = Household()..files.picked = await _bytesOf(Household.full());
      await _pump(tester, home);
      await _tap(tester, find.text('Restore from a file'));
      final gate = home.gate = Completer();
      await tester.tap(findStop('restore.restore'));
      await tester.pump();
      unawaited(tester.binding.handlePopRoute());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<NfButton>(_restoreButton).busy, isTrue);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Backup restored'), findsOneWidget);
    });

    testWidgets('on a TV begins with the files in Downloads, and the remote '
        'reaches everything', (tester) async {
      final home = Household()
        ..files.folder = {
          'damaged.skybackup': Uint8List(40),
          _name: await _bytesOf(Household.full()),
        };
      await _pump(tester, home, preset: FormFactorPreset.tv);
      await _goTo(tester, 'settings-backup.restore');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('restore.file-0');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text("This file isn't a SkyStream backup."), findsOneWidget);
      await _goTo(tester, 'restore.file-1');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('restore.profile-0');
      // Back is one step back: to the file, and not out of the page.
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expectFocus('restore.file-1');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('restore.profile-0');
      await _goTo(tester, 'restore.extensions');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_isTicked(tester, 'restore.extensions'), isFalse);
      expectFocus('restore.extensions');
      await _goTo(tester, 'restore.restore');
      expect(
        tester.getRect(findStop('restore.restore')).bottom,
        lessThanOrEqualTo(FormFactorPreset.tv.logicalSize.height - 24),
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text('Backup restored'), findsOneWidget);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('settings-backup.restore');
      expect(home.keysOf(PortableKind.repository), isEmpty);
      expect(home.keysOf(PortableKind.bookmark, profile: raviId), {'film-a'});
    });

    testWidgets('on a TV without a file window asks to see every file', (
      tester,
    ) async {
      final home = Household()..files.pickFailure = const NoFileWindow();
      await _pump(tester, home, preset: FormFactorPreset.tv);
      await _goTo(tester, 'settings-backup.restore');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No backup in Download/Skystream'),
        findsOneWidget,
      );
      expectFocus('restore.other');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.textContaining('has no window'), findsOneWidget);
      expectFocus('restore.other');
      home.files.all = {_name: await _bytesOf(Household.full())};
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(home.files.asked, 2);
      expect(findStop('restore.file-0'), findsOneWidget);
    });
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets('both fit in large text, from right to left too: '
        '${preset.name}', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final locale in const [Locale('en'), Locale('ar')]) {
        final bytes = await _bytesOf(Household.full());
        final home = Household.full()
          ..files.picked = bytes
          ..files.folder = {_name: bytes};
        await _pump(tester, home, preset: preset, locale: locale);
        await _tap(tester, findStop('settings-backup.save'));
        await _tap(tester, findStop('form.sealed'));
        await _tap(tester, findStop('form.save'));
        expect(home.files.written, isEmpty);
        await _tap(tester, findStop('form.cancel'));
        await _tap(tester, findStop('settings-backup.restore'));
        if (preset.isTv) await _tap(tester, findStop('restore.file-0'));
        await _tap(tester, findStop('restore.way.replace'));
        await _tap(tester, findStop('restore.restore'));
        expect(find.byType(NfCheck), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
        LastRestore.forget();
      }
    });
  }
}

/// A profile that the undo leaves in the stand-in, which takes no `isUndo`.
bool _isNoProfile(String record) => !record.contains('profile');

final Finder _restoreButton = find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == 'restore.restore',
);
