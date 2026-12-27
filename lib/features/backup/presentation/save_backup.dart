import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfAlertAction,
        NfAlertRole,
        NfCheckRow,
        NfContext,
        NfForm,
        NfIcons,
        NfInfoNote,
        NfTextField,
        NfToast,
        NfToastKind,
        NfToasts,
        showNfForm;
import 'package:sky_data/sky_data.dart'
    show BackupFault, BackupFileException, Profile;
import 'package:skystream/common/files/user_files.dart'
    show FilesNotAllowed, userFilesProvider;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/profiles/profiles.dart' show profilesProvider;
import 'package:skystream/common/sync/sync.dart'
    show syncOfferedProvider, syncProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/backup/application/backups.dart';
import 'package:skystream/features/profiles/profiles.dart'
    show mayChange, profileNameOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The shortest password that seals a backup, in characters as a person counts
/// them. The file can be tried anywhere, for as long as somebody likes.
const int kShortestBackupPassword = 8;

/// Opens the form that saves a backup.
Future<void> saveBackup(BuildContext context) => showNfForm<void>(
  context,
  title: AppLocalizations.of(context)!.backupSave,
  builder: (_) => const _SaveBackupForm(),
);

/// Which of the two passwords something is wrong with.
enum _Field { password, again }

class _SaveBackupForm extends ConsumerStatefulWidget {
  const _SaveBackupForm();

  @override
  ConsumerState<_SaveBackupForm> createState() => _SaveBackupFormState();
}

class _SaveBackupFormState extends ConsumerState<_SaveBackupForm> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _again = TextEditingController();
  final FocusNode _againNode = FocusNode(debugLabel: 'SaveBackup again');

  /// The profiles that go into it. One with a PIN isn't among them until that
  /// was given.
  late final Set<String> _chosen = {
    for (final profile in _profiles)
      if (!profile.hasPin) profile.id,
  };

  /// Those whose PIN was given here.
  final Set<String> _unlocked = {};

  bool _isSealed = false;
  bool _isSaving = false;
  (_Field, String Function(AppLocalizations l10n))? _fault;

  /// What is wrong with all of it, over the buttons.
  String Function(AppLocalizations l10n)? _note;

  List<Profile> get _profiles =>
      ref.read(profilesProvider).value?.profiles ?? const [];

  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    _againNode.dispose();
    super.dispose();
  }

  void _edited([String? _]) {
    if (_fault == null && _note == null) return;
    setState(() {
      _fault = null;
      _note = null;
    });
  }

  Future<void> _tick(Profile profile, bool isTicked) async {
    if (isTicked && profile.hasPin) {
      if (!await mayChange(context, ref, profile)) return;
      _unlocked.add(profile.id);
    }
    if (!mounted) return;
    setState(() {
      isTicked ? _chosen.add(profile.id) : _chosen.remove(profile.id);
      _note = null;
    });
  }

  (_Field, String Function(AppLocalizations l10n))? _faultOf(String password) {
    if (password.characters.length < kShortestBackupPassword) {
      return (
        _Field.password,
        (l10n) => l10n.backupPasswordShort(kShortestBackupPassword),
      );
    }
    return password == _again.text
        ? null
        : (_Field.again, (l10n) => l10n.backupPasswordDiffers);
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final password = _isSealed ? _password.text : null;
    final fault = password == null ? null : _faultOf(password);
    // One that was deleted meanwhile, for a forgotten PIN, isn't there any more.
    final chosen = _chosen.intersection({
      for (final profile in _profiles) profile.id,
    });
    if (fault != null || chosen.isEmpty) {
      return setState(() {
        _fault = fault;
        _note = chosen.isEmpty ? (l10n) => l10n.backupNobody : null;
      });
    }
    setState(() {
      _isSaving = true;
      _fault = null;
      _note = null;
    });
    // Taken now: the form may be gone by the time the file is written.
    final toasts = NfToasts.of(context);
    final l10n = AppLocalizations.of(context)!;
    final device = context.nf.device;
    final isTv = device == DeviceClass.tv;
    final hasItsName = isTv || device == DeviceClass.desktop;
    final files = ref.read(userFilesProvider);
    final backups = ref.read(backupsProvider);
    String Function(AppLocalizations l10n)? note;
    try {
      final (:bytes, :isShort) = await backups.make(
        profiles: chosen,
        unlocked: _unlocked,
        password: password,
      );
      // Whoever has left the form meanwhile wants no window any more.
      if (!mounted) return;
      final name = backups.newName();
      const mimeType = Backups.mimeType;
      final saved = isTv
          ? await files.keep(name, bytes, mimeType: mimeType)
          : await files.save(
              name,
              bytes,
              title: l10n.backupSave,
              mimeType: mimeType,
            );
      if (saved != null) {
        // The window of a phone may have given it another name, and doesn't say
        // which.
        final done = hasItsName
            ? l10n.settingsReportSaved(saved)
            : l10n.backupSaved;
        toasts.show(
          isShort
              ? NfToast(
                  l10n.backupSaveShort,
                  title: done,
                  duration: const Duration(seconds: 8),
                )
              : NfToast(done, kind: NfToastKind.success),
        );
        if (mounted) NfForm.close(context);
        return;
      }
    } on BackupFileException catch (fault) {
      note = fault.fault == BackupFault.tooLarge
          ? (l10n) => l10n.backupTooLarge
          : (l10n) => l10n.backupSaveFailed;
    } on FilesNotAllowed {
      note = (l10n) => l10n.settingsReportNotAllowed;
    } on Object catch (error) {
      // Its text could show a path.
      talker.warning('A backup was not saved (${error.runtimeType})');
      note = (l10n) => l10n.backupSaveFailed;
    }
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _note = note;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final profiles = ref.watch(profilesProvider).value?.profiles ?? const [];
    // Who is alone, without a PIN, has nothing to choose.
    final areShown =
        profiles.length > 1 || profiles.any((profile) => profile.hasPin);
    return NfForm(
      fields: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: tokens.spacing.s8,
          children: [
            NfCheckRow(
              label: l10n.backupProtect,
              value: _isSealed,
              autofocus: true,
              stopId: 'form.sealed',
              onChanged: (isSealed) => setState(() {
                _isSealed = isSealed;
                _fault = null;
              }),
            ),
            Text(
              [
                _isSealed ? l10n.backupSealedNote : l10n.backupOpenNote,
                // A file on a TV is hard to get anywhere else.
                if (context.nf.device == DeviceClass.tv &&
                    ref.watch(syncOfferedProvider) &&
                    !ref.watch(syncProvider.select((sync) => sync.isOn)))
                  l10n.backupSyncIsEasier(l10n.sync),
              ].join('\n\n'),
              style: tokens.typography.label.copyWith(
                color: tokens.colors.text2,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        if (_isSealed) ...[
          _field(
            _Field.password,
            _password,
            l10n.password,
            l10n,
            onSubmitted: _againNode.requestFocus,
          ),
          _field(
            _Field.again,
            _again,
            l10n.backupPasswordAgain,
            l10n,
            node: _againNode,
            // Off a computer the key only ends the typing where there is more to
            // choose after it.
            onSubmitted: areShown && context.nf.device != DeviceClass.desktop
                ? null
                : () => unawaited(_save()),
          ),
        ],
        if (areShown)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.profiles,
                style: tokens.typography.label.copyWith(
                  color: tokens.colors.text2,
                ),
              ),
              for (final (index, profile) in profiles.indexed)
                NfCheckRow(
                  key: ValueKey(profile.id),
                  label: _nameOf(l10n, profile),
                  value: _chosen.contains(profile.id),
                  stopId: 'form.profile-$index',
                  onChanged: (isTicked) => unawaited(_tick(profile, isTicked)),
                ),
            ],
          ),
        if (_note case final note?)
          // Said as it comes: nothing else tells that the saving is over.
          MergeSemantics(
            child: Semantics(
              liveRegion: true,
              child: NfInfoNote(note(l10n), icon: NfIcons.alert),
            ),
          ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        NfAlertAction(
          id: 'save',
          label: l10n.save,
          role: NfAlertRole.main,
          busy: _isSaving,
          onPressed: () => unawaited(_save()),
        ),
      ],
    );
  }

  String _nameOf(AppLocalizations l10n, Profile profile) {
    final name = inOwnDirection(context, profileNameOf(l10n, profile));
    return profile.hasPin && !_chosen.contains(profile.id)
        ? l10n.profileLocked(name)
        : name;
  }

  Widget _field(
    _Field field,
    TextEditingController controller,
    String label,
    AppLocalizations l10n, {
    FocusNode? node,
    required VoidCallback? onSubmitted,
  }) => NfTextField(
    key: ValueKey(field),
    controller: controller,
    focusNode: node,
    label: label,
    error: switch (_fault) {
      (final at, final text) when at == field => text(l10n),
      _ => null,
    },
    obscure: true,
    revealLabel: l10n.accountShowPassword,
    keyboardType: TextInputType.visiblePassword,
    textInputAction: field == _Field.again
        ? TextInputAction.done
        : TextInputAction.next,
    stopId: 'form.${field.name}',
    onChanged: _edited,
    onSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
  );
}
