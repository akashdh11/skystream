import 'dart:async' show unawaited;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusMemory,
        InitialFocus,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfIcons,
        NfInfoNote,
        NfRow,
        NfRowEnd,
        NfRowPlace,
        NfSpinner,
        NfTab,
        NfTabs,
        NfTabsStyle,
        NfTextField,
        NfToast,
        NfToastKind,
        NfToasts,
        afterFrameFocus,
        confirmNf,
        showNfFullScreen;
import 'package:sky_data/sky_data.dart'
    show BackupFault, BackupFileException, Profile, kBackupMostBytes;
import 'package:skystream/common/files/user_files.dart'
    show FileTooLarge, KeptFile, NoFileWindow, userFilesProvider;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/profiles/profiles.dart'
    show ProfileOpened, profilesProvider;
import 'package:skystream/common/sync/sync.dart' show syncProvider;
import 'package:skystream/common/widgets/window_page.dart' show WindowPage;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/backup/application/backup_contents.dart';
import 'package:skystream/features/backup/application/backups.dart';
import 'package:skystream/features/backup/presentation/restore_outcome.dart';
import 'package:skystream/features/profiles/profiles.dart'
    show mayChange, profileNameOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Lets somebody choose a backup, and then what comes back from it (drawing s3).
///
/// A TV shows the backups that lie in the app's folder in Downloads: many have no
/// window to choose a file in.
Future<void> restoreBackup(BuildContext context, WidgetRef ref) async {
  Uint8List? bytes;
  if (context.nf.device != DeviceClass.tv) {
    final toasts = NfToasts.of(context);
    final l10n = AppLocalizations.of(context)!;
    try {
      bytes = await ref
          .read(userFilesProvider)
          .pick(title: l10n.backupRestoreFrom, most: kBackupMostBytes);
    } on Object catch (error) {
      return toasts.show(
        NfToast(_whyNot(error)(l10n), kind: NfToastKind.error),
      );
    }
    if (bytes == null || !context.mounted) return;
  }
  await showNfFullScreen<void>(
    context,
    builder: (_) => _RestorePage(bytes: bytes),
  );
}

/// What to say of a file that couldn't be read.
String Function(AppLocalizations l10n) _whyNot(Object error) {
  switch (error) {
    case BackupFileException(:final fault):
      return (l10n) => switch (fault) {
        BackupFault.notABackup => l10n.backupNotOne,
        BackupFault.newer => l10n.backupNewer,
        BackupFault.damaged => l10n.backupDamaged,
        BackupFault.tooLarge => l10n.backupTooLarge,
        BackupFault.needsPassword => l10n.backupOpenHelp,
        BackupFault.wrongPassword => l10n.backupWrongPassword,
      };
    case FileTooLarge():
      return (l10n) => l10n.backupTooLarge;
    case NoFileWindow():
      return (l10n) => l10n.backupNoWindow;
    default:
      // Its text could show a path.
      talker.warning('A backup was not read (${error.runtimeType})');
      return (l10n) => l10n.generalError;
  }
}

/// How far somebody has come.
enum _Step {
  /// The files are looked for, or one is read.
  busy,

  /// One of the files is to be chosen, on a TV.
  choosing,

  /// It takes a password.
  locked,

  /// It can't be read.
  failed,

  /// What comes back is to be ticked.
  open,
}

class _RestorePage extends ConsumerStatefulWidget {
  const _RestorePage({required this.bytes});

  /// The file, or null when it is to be chosen here.
  final Uint8List? bytes;

  @override
  ConsumerState<_RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends ConsumerState<_RestorePage> {
  final TextEditingController _password = TextEditingController();

  _Step _step = _Step.busy;
  List<KeptFile> _files = const [];
  Uint8List? _bytes;
  BackupContents? _contents;
  String Function(AppLocalizations l10n)? _fault;

  /// Where the file that was chosen last stands in the list, on a TV, or after
  /// all of them for "Another file".
  int _place = 0;

  /// Whether the password is tried just now.
  bool _isTrying = false;

  final Set<BackupPart> _parts = {};
  final Set<String> _profiles = {};

  /// The profiles here whose PIN was given on this page.
  final Set<String> _unlocked = {};
  bool _replaces = false;
  bool _isRestoring = false;

  /// Whether it is restored, and the page only waits to be closed: under what
  /// tells of it nothing turns.
  bool _isDone = false;

  static const String _group = 'restore';

  @override
  void initState() {
    super.initState();
    final bytes = widget.bytes;
    unawaited(bytes == null ? _look() : _open(bytes));
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final files = await ref.read(userFilesProvider).kept(Backups.ending);
    if (!mounted) return;
    setState(() {
      _step = _Step.choosing;
      _files = files;
    });
  }

  Future<void> _choose(int place) {
    _place = place;
    return _openThat(
      () => ref
          .read(userFilesProvider)
          .read(_files[place], most: kBackupMostBytes),
    );
  }

  /// Whether somebody has come here from the list of files, and goes back there.
  bool get _isFromList => widget.bytes == null && _bytes != null;

  /// Has the remote go on at [stop] once it is there. What was pressed has gone
  /// with all that stood around it, and the focus would go to whatever has its
  /// place now.
  void _goOnAt(String stop) {
    if (context.nf.device == DeviceClass.tv) _focus(stop);
  }

  void _focus(String stop) {
    final engine = FocusEngine.of(context);
    final route = FocusMemory.routeKeyOf(context);
    afterFrameFocus(() {
      if (mounted) engine.focusStop(route, stop);
    });
  }

  String get _placeStop =>
      _place < _files.length ? '$_group.file-$_place' : '$_group.other';

  /// Back to the list, as if the file had never been chosen.
  void _toList() {
    _goOnAt(_placeStop);
    _password.clear();
    _parts.clear();
    _profiles.clear();
    setState(() {
      _step = _Step.choosing;
      _bytes = null;
      _contents = null;
      _fault = null;
      _isTrying = false;
      _replaces = false;
    });
  }

  Future<void> _chooseOther() {
    _place = _files.length;
    return _openThat(() async {
      final files = ref.read(userFilesProvider);
      final title = AppLocalizations.of(context)!.backupRestoreFrom;
      try {
        return await files.pick(title: title, most: kBackupMostBytes);
      } on NoFileWindow {
        // Then every file in the folder is what can be offered.
        if (!await files.askToSeeAll()) rethrow;
        await _look();
        return null;
      }
    });
  }

  Future<void> _openThat(Future<Uint8List?> Function() ask) async {
    setState(() => _fault = null);
    try {
      final bytes = await ask();
      if (bytes == null || !mounted) return;
      setState(() => _step = _Step.busy);
      await _open(bytes);
    } on Object catch (error) {
      if (!mounted) return;
      final fault = _whyNot(error);
      setState(() {
        _step = _Step.choosing;
        _fault = fault;
      });
    }
  }

  Future<void> _open(Uint8List bytes, {String? password}) async {
    _bytes = bytes;
    try {
      final contents = await ref
          .read(backupsProvider)
          .open(bytes, password: password);
      // Who is locked here has to be known before anybody is ticked.
      await ref.read(profilesProvider.future);
      if (!mounted || !identical(bytes, _bytes)) return;
      _goOnAt(_firstStop(contents));
      setState(() {
        _step = _Step.open;
        _contents = contents;
        _parts.addAll(contents.parts);
        // What is behind a PIN here isn't changed without it.
        _profiles.addAll({
          for (final profile in contents.profiles)
            if (_lockedHere(profile.id) == null) profile.id,
        });
      });
    } on Object catch (error) {
      if (!mounted || !identical(bytes, _bytes)) return;
      final fault = switch (error) {
        BackupFileException(:final fault) => fault,
        _ => null,
      };
      final why = _whyNot(error);
      if (fault == BackupFault.needsPassword) _goOnAt('$_group.password');
      // Its key has closed the keyboard, and it is typed once more.
      if (fault == BackupFault.wrongPassword) _focus('$_group.password');
      setState(() {
        _isTrying = false;
        _step = switch (fault) {
          BackupFault.needsPassword ||
          BackupFault.wrongPassword => _Step.locked,
          // Another one can be chosen where this one was.
          _ when widget.bytes == null => _Step.choosing,
          _ => _Step.failed,
        };
        if (_step == _Step.choosing) _bytes = null;
        _fault = fault == BackupFault.needsPassword ? null : why;
      });
    }
  }

  /// The profile here with the [id] when it has a PIN that wasn't given yet.
  Profile? _lockedHere(String id) {
    final here = ref.read(profilesProvider).value?.profiles ?? const [];
    for (final profile in here) {
      if (profile.id == id && profile.hasPin && !_unlocked.contains(id)) {
        return profile;
      }
    }
    return null;
  }

  /// Whether the profiles in [contents] can be chosen. Who is alone in it, uses
  /// the app now and isn't behind a PIN here has nothing to choose. Anybody else
  /// is named: the one who uses the app would look for it all in vain.
  bool _canChooseProfiles(BackupContents contents) =>
      contents.profiles.length > 1 ||
      _unlocked.isNotEmpty ||
      contents.profiles.any(
        (profile) => _lockedHere(profile.id) != null || !_isHere(profile.id),
      );

  /// Whether the profile with the [id] is the one that uses the app now.
  bool _isHere(String id) => switch (ref.read(profilesProvider).value) {
    ProfileOpened(:final profile) => profile.id == id,
    _ => false,
  };

  /// The first that can be pressed once [contents] is there to choose from.
  String _firstStop(BackupContents contents) {
    if (_canChooseProfiles(contents)) return '$_group.profile-0';
    for (final part in BackupPart.values) {
      if (contents.parts.contains(part)) return '$_group.${part.name}';
    }
    return '$_group.way.keep';
  }

  Future<void> _tick(String id, bool isTicked) async {
    if (isTicked) {
      if (_lockedHere(id) case final locked?) {
        if (!await mayChange(context, ref, locked)) return;
        _unlocked.add(id);
      }
    }
    if (!mounted) return;
    setState(() => isTicked ? _profiles.add(id) : _profiles.remove(id));
  }

  Future<void> _unlock() async {
    if (_isTrying || _password.text.isEmpty) return;
    setState(() {
      _isTrying = true;
      _fault = null;
    });
    await _open(_bytes!, password: _password.text);
  }

  /// Whether what is ticked is anything.
  bool get _hasChosen =>
      _parts.any((part) => !_isPersonal(part)) ||
      _parts.isNotEmpty && _profiles.isNotEmpty;

  /// Whether all of [part] belongs to one profile or another.
  static bool _isPersonal(BackupPart part) =>
      part == BackupPart.history || part == BackupPart.bookmarks;

  Future<void> _restore(BackupContents contents) async {
    if (_isRestoring) return;
    final l10n = AppLocalizations.of(context)!;
    if (_replaces && contents.isWhole) {
      final isSure = await confirmNf(
        context,
        title: l10n.backupReplaceTitle,
        body: [
          l10n.backupReplaceNote,
          if (ref.read(syncProvider).others.isNotEmpty) l10n.backupOthersToo,
          l10n.backupCanUndo,
        ].join('\n\n'),
        confirmLabel: l10n.backupReplace,
        danger: true,
      );
      if (!isSure || !mounted) return;
    }
    setState(() {
      _isRestoring = true;
      _fault = null;
    });
    try {
      final outcome = await ref
          .read(backupsProvider)
          .restore(
            contents,
            RestoreChoice(
              parts: {..._parts},
              profiles: {..._profiles},
              replaces: _replaces,
            ),
            unlocked: {..._unlocked},
          );
      if (!mounted) return;
      setState(() => _isDone = true);
      await tellRestored(context, outcome);
      if (!mounted) return;
      await goOnAfterRestore(context, ref, outcome);
      if (mounted) WindowPage.close(context);
    } on Object catch (error) {
      // Its text could show what somebody watches.
      talker.warning('A backup was not restored (${error.runtimeType})');
      if (!mounted) return;
      setState(() {
        _isRestoring = _isDone = false;
        _fault = (l10n) => l10n.backupRestoreFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Its list only comes while somebody listens, and [_open] waits for it.
    ref.watch(profilesProvider);
    final l10n = AppLocalizations.of(context)!;
    final contents = _contents;
    final isTv = context.nf.device == DeviceClass.tv;
    final button = contents == null ? null : _restoreButton(l10n, contents);
    // What is being put back can't be left half way.
    return PopScope(
      canPop: !_isRestoring && !_isFromList,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isRestoring) _toList();
      },
      child: WindowPage(
        group: _group,
        title: l10n.backupRestore,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _inColumn(
                context,
                contents == null
                    ? _before(context, l10n)
                    : [
                        ..._choices(context, l10n, contents),
                        if (isTv) ...[
                          SizedBox(height: context.nf.spacing.s24),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: button,
                          ),
                        ],
                      ],
              ),
            ),
            if (button != null && !isTv) _bar(context, button),
          ],
        ),
      ),
    );
  }

  static const double _columnWidth = 560;

  Widget _inColumn(BuildContext context, List<Widget> children) =>
      SingleChildScrollView(
        padding: WindowPage.insetsOf(context),
        child: Align(
          alignment: context.nf.device == DeviceClass.tv
              ? AlignmentDirectional.topStart
              : Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _columnWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      );

  /// The button at the bottom, which stays in sight.
  Widget _bar(BuildContext context, Widget button) {
    final insets = WindowPage.insetsOf(context);
    return Padding(
      padding: insets.copyWith(top: context.nf.spacing.s8),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _columnWidth),
          child: SizedBox(width: double.infinity, child: button),
        ),
      ),
    );
  }

  Widget _restoreButton(AppLocalizations l10n, BackupContents contents) =>
      NfButton(
        label: l10n.backupRestore,
        style: NfButtonStyle.filled,
        busy: _isRestoring && !_isDone,
        stopId: '$_group.restore',
        onPressed: _hasChosen ? () => unawaited(_restore(contents)) : null,
      );

  /// What stands there until the backup is open.
  List<Widget> _before(BuildContext context, AppLocalizations l10n) {
    final spacing = context.nf.spacing;
    final fault = _fault?.call(l10n);
    return switch (_step) {
      _Step.busy || _Step.open => [
        SizedBox(height: spacing.s48),
        const Center(child: NfSpinner()),
      ],
      _Step.choosing => [
        // Whoever comes back is on the file that they left.
        InitialFocus(
          stopId: _placeStop,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_files.isEmpty)
                _text(context, l10n.backupNoneFound('Download/Skystream')),
              for (final (index, file) in _files.indexed)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    bottom: context.nf.sizes.rowsApart,
                  ),
                  child: NfRow(
                    title: inOwnDirection(context, file.name),
                    line: _timeOf(l10n, file.changedAt),
                    icon: NfIcons.download,
                    stopId: '$_group.file-$index',
                    onTap: () => unawaited(_choose(index)),
                  ),
                ),
              SizedBox(height: spacing.s8),
              NfRow(
                title: l10n.backupOtherFile,
                icon: NfIcons.search,
                end: NfRowEnd.external,
                stopId: '$_group.other',
                onTap: () => unawaited(_chooseOther()),
              ),
              if (fault != null) ..._said(context, fault),
            ],
          ),
        ),
      ],
      _Step.failed => [
        SizedBox(height: spacing.s16),
        if (fault != null) ..._said(context, fault),
      ],
      _Step.locked => [
        _text(context, l10n.backupOpenHelp),
        SizedBox(height: spacing.s16),
        NfTextField(
          controller: _password,
          label: l10n.password,
          error: fault,
          obscure: true,
          revealLabel: l10n.accountShowPassword,
          autofocus: true,
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.done,
          stopId: '$_group.password',
          onChanged: (_) {
            if (_fault != null) setState(() => _fault = null);
          },
          onSubmitted: (_) => unawaited(_unlock()),
        ),
        SizedBox(height: spacing.s16),
        Align(
          alignment: context.nf.device == DeviceClass.tv
              ? AlignmentDirectional.centerStart
              : AlignmentDirectional.centerEnd,
          child: NfButton(
            label: l10n.backupOpen,
            style: NfButtonStyle.filled,
            busy: _isTrying,
            stopId: '$_group.open',
            onPressed: () => unawaited(_unlock()),
          ),
        ),
      ],
    };
  }

  Widget _text(BuildContext context, String text) => Text(
    text,
    style: context.nf.typography.body.copyWith(color: context.nf.colors.text2),
  );

  /// Something that a screen reader says as it comes.
  List<Widget> _said(BuildContext context, String text) => [
    SizedBox(height: context.nf.spacing.s16),
    MergeSemantics(
      child: Semantics(
        liveRegion: true,
        child: NfInfoNote(text, icon: NfIcons.alert),
      ),
    ),
  ];

  static String _timeOf(AppLocalizations l10n, DateTime at) =>
      DateFormat.yMMMd(l10n.localeName).add_jm().format(at);

  List<Widget> _choices(
    BuildContext context,
    AppLocalizations l10n,
    BackupContents contents,
  ) {
    final spacing = context.nf.spacing;
    final BackupAbout(:madeAt, :system) = contents.about;
    final date = madeAt == null ? '?' : _timeOf(l10n, madeAt);
    final profiles = contents.profiles;
    return [
      _text(
        context,
        system == null
            ? l10n.backupFromDate(date)
            : l10n.backupFrom(system.label, date),
      ),
      SizedBox(height: spacing.s4),
      _text(context, l10n.backupTrust),
      if (contents.isShort) ..._said(context, l10n.backupSaveShort),
      SizedBox(height: spacing.s24),
      if (_canChooseProfiles(contents)) ...[
        _heading(context, l10n.profiles),
        ..._rows(context, [
          for (final (index, profile) in profiles.indexed)
            (place) => _profileRow(l10n, profile, index, place),
        ]),
        SizedBox(height: spacing.s24),
      ],
      ..._rows(context, [
        for (final part in BackupPart.values)
          (place) => _partRow(l10n, contents, part, place),
      ]),
      SizedBox(height: spacing.s24),
      _heading(context, l10n.backupHere),
      if (contents.isWhole) ...[
        // It is as wide as its two words, also where the page is wide.
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: NfTabs(
            id: '$_group.way',
            style: NfTabsStyle.segmented,
            tabs: [
              NfTab(id: 'keep', label: l10n.backupKeep),
              NfTab(id: 'replace', label: l10n.backupReplace),
            ],
            selected: _replaces ? 'replace' : 'keep',
            onSelected: (id) => setState(() => _replaces = id == 'replace'),
          ),
        ),
        SizedBox(height: spacing.s8),
        _text(
          context,
          _replaces ? l10n.backupReplaceNote : l10n.backupKeepNote,
        ),
      ] else
        _text(context, '${l10n.backupKeepNote}\n\n${l10n.backupNotWhole}'),
      if (_fault case final fault?) ..._said(context, fault(l10n)),
    ];
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: EdgeInsetsDirectional.only(bottom: context.nf.spacing.s8),
    child: Semantics(
      container: true,
      header: true,
      headingLevel: 2,
      child: Text(
        text,
        style: context.nf.typography.titleM.copyWith(
          color: context.nf.colors.text1,
        ),
      ),
    ),
  );

  /// The [rows] as one card, or on a TV as one each.
  List<Widget> _rows(
    BuildContext context,
    List<Widget Function(NfRowPlace place)> rows,
  ) {
    final apart = context.nf.device == DeviceClass.tv
        ? context.nf.sizes.rowsApart
        : 0.0;
    return [
      for (final (index, row) in rows.indexed)
        Padding(
          padding: EdgeInsetsDirectional.only(top: index == 0 ? 0 : apart),
          child: row(switch (index) {
            _ when rows.length == 1 => NfRowPlace.only,
            0 => NfRowPlace.first,
            _ when index == rows.length - 1 => NfRowPlace.last,
            _ => NfRowPlace.middle,
          }),
        ),
    ];
  }

  Widget _profileRow(
    AppLocalizations l10n,
    Profile profile,
    int index,
    NfRowPlace place,
  ) {
    final name = inOwnDirection(context, profileNameOf(l10n, profile));
    return NfRow.check(
      title: _lockedHere(profile.id) == null ? name : l10n.profileLocked(name),
      value: _profiles.contains(profile.id),
      place: place,
      stopId: '$_group.profile-$index',
      onChanged: (isTicked) => unawaited(_tick(profile.id, isTicked)),
    );
  }

  Widget _partRow(
    AppLocalizations l10n,
    BackupContents contents,
    BackupPart part,
    NfRowPlace place,
  ) {
    final isThere = contents.parts.contains(part);
    return NfRow.check(
      title: switch (part) {
        BackupPart.history => l10n.backupHistory,
        BackupPart.bookmarks => l10n.bookmarks,
        BackupPart.extensions => l10n.extensions,
        BackupPart.settings => l10n.settings,
        BackupPart.accounts => l10n.accounts,
      },
      line: isThere
          ? _lineOf(l10n, contents.countsWith(_profiles), part)
          : part == BackupPart.accounts && !contents.isSealed
          ? l10n.backupAccountsNone
          : l10n.backupNone,
      value: isThere && _parts.contains(part),
      enabled: isThere,
      place: place,
      stopId: '$_group.${part.name}',
      onChanged: (isTicked) => setState(() {
        isTicked ? _parts.add(part) : _parts.remove(part);
      }),
    );
  }

  static String _lineOf(
    AppLocalizations l10n,
    BackupCounts counts,
    BackupPart part,
  ) => switch (part) {
    BackupPart.history => [
      l10n.backupTitles(counts.titles),
      if (counts.episodes > 0) l10n.backupEpisodes(counts.episodes),
    ].join(' · '),
    BackupPart.bookmarks => l10n.backupTitles(counts.bookmarks),
    BackupPart.extensions => [
      if (counts.repositories > 0) l10n.backupRepositories(counts.repositories),
      l10n.extCountExtensions(counts.extensions),
    ].join(' · '),
    BackupPart.settings => l10n.backupSettingsHold,
    BackupPart.accounts => l10n.backupAccountsHold,
  };
}
