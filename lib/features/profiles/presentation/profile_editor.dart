import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfFaceLook,
        NfIcons,
        NfPageHeaderPart,
        NfRow,
        NfRowEnd,
        NfRowPlace,
        NfTextField,
        confirmNf,
        showNfFullScreen;
import 'package:sky_data/sky_data.dart' show Profile, ProfilesFull;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/tracking/tracker.dart'
    show SignInService, TitleAccount, Tracker;
import 'package:skystream/common/widgets/window_page.dart' show WindowPage;
import 'package:skystream/features/profiles/presentation/face_choice.dart';
import 'package:skystream/features/profiles/presentation/pin_page.dart';
import 'package:skystream/features/profiles/presentation/profile_flows.dart';
import 'package:skystream/features/profiles/presentation/profile_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Lets somebody change [profile] (drawing p4), after its PIN where it has one.
Future<void> editProfile(
  BuildContext context,
  WidgetRef ref,
  Profile profile,
) async {
  if (!await mayChange(context, ref, profile) || !context.mounted) return;
  await showNfFullScreen<void>(
    context,
    builder: (_) => _ProfileEditor(profile: profile, taken: const {}),
  );
}

/// Lets somebody make another profile beside [others].
Future<void> addProfile(BuildContext context, List<Profile> others) =>
    showNfFullScreen<void>(
      context,
      builder: (_) => _ProfileEditor(
        taken: {for (final other in others) NfFaceLook.named(other.picture)},
      ),
    );

class _ProfileEditor extends ConsumerStatefulWidget {
  const _ProfileEditor({this.profile, required this.taken});

  /// The profile that is changed, or null for a new one.
  final Profile? profile;

  /// The pictures of the others: a new one begins with one that is free.
  final Set<NfFaceLook> taken;

  @override
  ConsumerState<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends ConsumerState<_ProfileEditor> {
  late final TextEditingController _name = TextEditingController(
    text: widget.profile?.name,
  );
  late NfFaceLook _look = widget.profile == null
      ? NfFaceLook.values.firstWhere(
          (look) => !widget.taken.contains(look),
          orElse: () => NfFaceLook.values.first,
        )
      : NfFaceLook.named(widget.profile!.picture);

  late bool _hasPin = widget.profile?.hasPin ?? false;

  /// The PIN that was chosen here, or null while the old one stands or there is
  /// none. It is kept once "Save" is pressed.
  String? _newPin;

  /// The profile that was made here, when its PIN then couldn't be kept: "Save"
  /// goes on with that one, and makes no second.
  Profile? _made;

  bool _isSaving = false;
  bool _isRemoving = false;
  String Function(AppLocalizations l10n)? _fault;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _choosePin() async {
    final pin = await chooseNewPin(context, look: _look);
    if (pin == null || !mounted) return;
    setState(() {
      _hasPin = true;
      _newPin = pin;
    });
  }

  void _switchPin(bool isOn) {
    if (isOn) return unawaited(_choosePin());
    setState(() {
      _hasPin = false;
      _newPin = null;
    });
  }

  /// What is wrong with the name as it stands, or null for nothing. The first
  /// profile can go without one as long as it has none.
  String Function(AppLocalizations l10n)? _faultOf(String name) {
    final profile = widget.profile;
    if (name.isEmpty) {
      return profile != null && profile.name == null
          ? null
          : (l10n) => l10n.profileNameNeeded;
    }
    return name.characters.length > Profile.longestName
        ? (l10n) => l10n.profileNameLong(Profile.longestName)
        : null;
  }

  Future<void> _save() async {
    if (_isSaving || _isRemoving) return;
    final name = _name.text.trim();
    final fault = _faultOf(name);
    if (fault != null) return setState(() => _fault = fault);
    setState(() {
      _isSaving = true;
      _fault = null;
    });
    final store = ref.read(profileStoreProvider);
    final before = widget.profile ?? _made;
    final picture = _look.name;
    try {
      final String id;
      if (before == null) {
        id = (_made = await store.make(name: name, picture: picture)).id;
      } else {
        id = before.id;
        if (name.isNotEmpty && name != before.name) {
          await store.rename(id, name);
        }
        if (_look != NfFaceLook.named(before.picture)) {
          await store.setPicture(id, picture);
        }
      }
      if (_newPin case final pin?) {
        await store.setPin(id, pin);
      } else if (!_hasPin && (before?.hasPin ?? false)) {
        await store.setPin(id, null);
      }
      if (mounted) WindowPage.close(context);
    } on Object catch (fault) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _fault = fault is ProfilesFull
            ? (l10n) => l10n.profilesFull(Profile.most)
            : (l10n) => l10n.generalError;
      });
    }
  }

  Future<void> _remove(Profile profile) async {
    final l10n = AppLocalizations.of(context)!;
    final profiles = ref.read(profilesProvider.notifier);
    final isSure = await confirmNf(
      context,
      title: l10n.profileDeleteTitle(
        inOwnDirection(context, profileNameOf(l10n, profile)),
      ),
      body: l10n.profileDeleteBody,
      confirmLabel: l10n.delete,
      danger: true,
    );
    if (!isSure || !mounted) return;
    setState(() {
      _isRemoving = true;
      _fault = null;
    });
    try {
      await profiles.remove(profile.id);
      if (mounted) WindowPage.close(context);
    } on Object {
      if (!mounted) return;
      setState(() {
        _isRemoving = false;
        _fault = (l10n) => l10n.generalError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isTv = context.nf.device == DeviceClass.tv;
    return WindowPage(
      group: 'profile',
      title: widget.profile == null ? l10n.profileAdd : l10n.profileEdit,
      end: [NfPageHeaderPart(_saveButton(l10n))],
      child: isTv ? _onTv(context, l10n) : _inOneColumn(context, l10n),
    );
  }

  Widget _saveButton(AppLocalizations l10n) => NfButton(
    label: l10n.save,
    style: NfButtonStyle.filled,
    busy: _isSaving,
    stopId: 'profile.save',
    onPressed: () => unawaited(_save()),
  );

  static const double _columnWidth = 480;

  Widget _inOneColumn(BuildContext context, AppLocalizations l10n) {
    final spacing = context.nf.spacing;
    return SingleChildScrollView(
      padding: WindowPage.insetsOf(context),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _columnWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._fields(context, l10n),
              SizedBox(height: spacing.s24),
              ..._keptApart(context, l10n),
              if (_removable case final profile?) ...[
                SizedBox(height: spacing.s24),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _removeButton(l10n, profile),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// A TV has what can be changed at one side, with its buttons under it, and
  /// what there is to read at the other.
  Widget _onTv(BuildContext context, AppLocalizations l10n) {
    final spacing = context.nf.spacing;
    return Padding(
      padding: WindowPage.insetsOf(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: spacing.s48,
        children: [
          Expanded(
            child: SingleChildScrollView(
              clipBehavior: Clip.none,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ..._fields(context, l10n),
                  SizedBox(height: spacing.s16),
                  FocusGroup(
                    id: 'profile.buttons',
                    kind: FocusGroupKind.row,
                    child: Wrap(
                      spacing: spacing.s12,
                      runSpacing: spacing.s12,
                      children: [
                        _saveButton(l10n),
                        if (_removable case final profile?)
                          _removeButton(l10n, profile),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // As high as the page in the largest text that a TV offers.
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _keptApart(context, l10n),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The profile, where it can be deleted: neither a new one nor the first.
  Profile? get _removable => switch (widget.profile) {
    final profile? when !profile.isFirst => profile,
    _ => null,
  };

  Widget _removeButton(AppLocalizations l10n, Profile profile) => NfButton(
    label: l10n.profileDelete,
    icon: NfIcons.trash,
    danger: true,
    busy: _isRemoving,
    stopId: 'profile.delete',
    onPressed: _isSaving ? null : () => unawaited(_remove(profile)),
  );

  List<Widget> _fields(BuildContext context, AppLocalizations l10n) {
    final spacing = context.nf.spacing;
    final profile = widget.profile;
    return [
      FaceChoice(
        chosen: _look,
        onChosen: (look) => setState(() => _look = look),
      ),
      SizedBox(height: spacing.s24),
      NfTextField(
        controller: _name,
        label: l10n.profileName,
        hint: profile == null ? null : profileNameOf(l10n, profile),
        error: _fault?.call(l10n),
        keyboardType: TextInputType.name,
        textInputAction: TextInputAction.done,
        stopId: 'profile.name',
        onChanged: (_) {
          if (_fault != null) setState(() => _fault = null);
        },
        // On a computer Enter saves a form. Elsewhere the key only ends the
        // typing: the PIN comes after the name.
        onSubmitted: context.nf.device == DeviceClass.desktop
            ? (_) => unawaited(_save())
            : null,
      ),
      SizedBox(height: spacing.s24),
      NfRow.toggle(
        title: l10n.profilePin,
        line: l10n.profilePinAsked,
        icon: NfIcons.lock,
        value: _hasPin,
        onChanged: _switchPin,
        place: _hasPin ? NfRowPlace.first : NfRowPlace.only,
        stopId: 'profile.pin',
      ),
      if (_hasPin) ...[
        SizedBox(height: context.nf.sizes.rowsApart),
        NfRow(
          title: l10n.profilePinChange,
          icon: NfIcons.edit,
          end: NfRowEnd.chevron,
          place: NfRowPlace.last,
          stopId: 'profile.pin-change',
          onTap: () => unawaited(_choosePin()),
        ),
      ],
    ];
  }

  List<Widget> _keptApart(BuildContext context, AppLocalizations l10n) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final note = tokens.typography.label.copyWith(color: tokens.colors.text2);
    return [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: spacing.s4),
        child: Semantics(
          container: true,
          header: true,
          headingLevel: 2,
          child: Text(
            l10n.profileKeptApart,
            style: tokens.typography.label.copyWith(color: tokens.colors.text1),
          ),
        ),
      ),
      SizedBox(height: spacing.s8),
      NfRow.fact(
        title: l10n.profileOwnHistory,
        value: l10n.profileOwnHistoryNote,
        icon: NfIcons.history,
        place: NfRowPlace.first,
      ),
      SizedBox(height: tokens.sizes.rowsApart),
      NfRow.fact(
        title: l10n.profileOwnTrackers,
        value: [
          for (final service in <SignInService>[
            ...Tracker.values,
            ...TitleAccount.values,
          ])
            service.title,
        ].join(', '),
        icon: NfIcons.refresh,
        place: NfRowPlace.last,
      ),
      SizedBox(height: spacing.s16),
      for (final line in [l10n.profileShared, l10n.profilePinIsALock])
        Padding(
          padding: EdgeInsets.fromLTRB(spacing.s4, 0, spacing.s4, spacing.s8),
          child: Text(line, style: note),
        ),
    ];
  }
}
