import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        InputModality,
        NfAlertAction,
        NfAlertRole,
        NfButton,
        NfButtonStyle,
        NfChip,
        NfContext,
        NfForm,
        NfIcons,
        NfInfoNote,
        NfTextField,
        NfToast,
        NfToastKind,
        NfToasts,
        RevealPolicy,
        ScrollReveal,
        afterFrameFocus,
        confirmNf,
        showNfForm;
import 'package:sky_data/sky_data.dart' show SecureStorePress;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider;
import 'package:skystream/common/extensions/debrid_answer.dart'
    show DebridProvider;
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show AsksForSignIn, openWifiSignIn;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Asks which debrid service the person has, and for their code there (plan 6G,
/// R14 to R17).
///
/// **Save asks the service first,** for 8 seconds at most. If it takes the code,
/// the form closes and a toast says so. If it calls the code wrong, that stands
/// under the field, and nothing is kept. Anything else is said over the buttons,
/// and "Save anyway" keeps what was just tried.
///
/// **A code that is kept is never shown again:** "A code is saved" stands in the
/// field's place, with a button to replace it. Save asks the service about that
/// one then. Disconnect, and Save with None, delete it, after a question.
///
/// Only a press on a button sends anything, and to the service that is picked
/// then: what stands in the field, if it is there. Another service, another text
/// and leaving the form end a check, and take back what the last one came to. A
/// setup that is being written can't be stopped: leaving waits for it, a second
/// at most, and what comes of it is said, but for a save that fails then and for
/// anything slower.
///
/// It is the form that asks the store what there is, as it opens, unless that is
/// known.
Future<void> showDebridForm(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final toasts = NfToasts.of(context);
  final taken = await showNfForm<DebridProvider>(
    context,
    title: l10n.debrid,
    builder: (_) => const _DebridForm(),
  );
  if (taken == null) return;
  toasts.show(
    NfToast(l10n.accountSetUp(taken.label), kind: NfToastKind.success),
  );
}

/// The text of a code's field. A [TextEditingController] says its text in a dump
/// of the widgets; this one doesn't.
class _CodeText extends TextEditingController {
  @override
  String toString() => describeIdentity(this);
}

/// What the form says, in the language it is drawn in.
typedef _Said = String Function(AppLocalizations l10n);

/// It closes with the service that took the code, or with null.
class _DebridForm extends ConsumerStatefulWidget {
  const _DebridForm();

  @override
  ConsumerState<_DebridForm> createState() => _DebridFormState();
}

class _DebridFormState extends ConsumerState<_DebridForm> with AsksForSignIn {
  static const String _signInStop = 'form.sign-in';

  /// How long leaving waits for a change that is being written. One that takes
  /// longer goes on by itself.
  static const Duration _patience = Duration(seconds: 1);

  /// What was typed. It stays when the service is changed: a code is often
  /// pasted first. Only a press on Save sends it, to the one that is picked then.
  final _CodeText _code = _CodeText();

  final FocusNode _codeNode = FocusNode(debugLabel: 'DebridForm code');

  /// Where the code's field and the sentence over the buttons are.
  final GlobalKey _codePlace = GlobalKey();
  final GlobalKey _notePlace = GlobalKey();

  /// Whether the store is being asked what there is.
  bool _reading = false;

  /// The service that was picked here, or null for the one that is set up.
  DebridProvider? _picked;

  /// Whether a code is asked for although one is kept, or may be. The field never
  /// goes away by itself once something was typed in it: Save would mean the kept
  /// one then.
  bool _typing = false;

  /// The service that was picked when the field was last typed in.
  DebridProvider? _typedFor;

  /// Whether the field was there when the form was last drawn.
  bool _hasField = false;

  /// The check or the change that is on its way, until it has ended: also after
  /// its scope was cancelled, which stops a check and no change.
  ({CallScope scope, Future<DebridSaved> ended, bool deletes})? _saving;

  /// Whether Disconnect waits for that, to ask its question. The form stays.
  bool _disconnecting = false;

  /// What is wrong with the code.
  _Said? _fault;

  /// What else came of a press.
  _Said? _note;

  /// Whether [_note] is why nobody knows whether the code is good.
  bool _tried = false;

  /// Whether [_note] is that the service didn't answer, or not as itself: a Wi-Fi
  /// that wants a sign-in may lie behind that.
  bool _isUnreached = false;

  /// Whether the code that was typed can be kept all the same.
  bool _untold = false;

  @override
  void initState() {
    super.initState();
    switch (ref.read(debridStandingProvider)) {
      case DebridOff() || DebridConnected():
        break;
      case DebridRefused(:final service):
        _askFor((l10n) => l10n.debridCodeWrong(service.label));
      case DebridOn() || DebridNotKnown() || DebridUnreadable():
        _reading = true;
        unawaited(_read());
    }
  }

  @override
  void dispose() {
    _saving?.scope.cancel();
    _code.dispose();
    _codeNode.dispose();
    super.dispose();
  }

  /// Asks the store what there is, also when it wouldn't say before.
  /// [debridStandingProvider] has the answer: the setup itself holds the code,
  /// and isn't looked at here.
  Future<void> _read() async {
    ref.read(secureStoreProvider).askAgain();
    ref.invalidate(debridSettingsProvider);
    try {
      await ref.read(debridSettingsProvider.future);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _readAgain() async {
    if (_reading) return;
    final asker = FocusManager.instance.primaryFocus;
    setState(() {
      _clear();
      _reading = true;
    });
    await _read();
    if (!mounted || ref.read(debridStandingProvider) is DebridUnreadable) {
      return;
    }
    // The button goes. What it had goes to the first field, not to the next
    // button, which may be Disconnect.
    if (_isStillWith(asker)) {
      _afterFrame(() => FocusEngine.of(context).requestEntry(_Services.group));
    }
  }

  /// The service whose code is kept, as far as [standing] tells.
  static DebridProvider _keptIn(DebridStanding standing) => switch (standing) {
    DebridConnected(:final service) || DebridRefused(:final service) => service,
    _ => DebridProvider.none,
  };

  /// Whether there is something to disconnect.
  static bool _isSetUp(DebridStanding standing) => switch (standing) {
    DebridUnreadable(:final wasSetUp) => wasSetUp,
    _ => _keptIn(standing) != DebridProvider.none,
  };

  /// The service the form is about, or null while nobody knows.
  DebridProvider? _serviceIn(DebridStanding standing) =>
      _picked ??
      (_reading || standing is DebridUnreadable ? null : _keptIn(standing));

  /// Whether the code of [service] is asked for, and not only said to be kept.
  bool _isTyped(DebridProvider service, DebridStanding standing) =>
      _typing || service != _keptIn(standing);

  /// Takes back what the last press came to, and ends a check that is on its
  /// way. [_change] says what becomes of a change that is being written.
  void _clear() {
    _saving?.scope.cancel();
    _fault = null;
    _note = null;
    _tried = false;
    _isUnreached = false;
    _untold = false;
  }

  void _edited(String _) {
    _typedFor = _serviceIn(ref.read(debridStandingProvider));
    if (_typing && _saving == null && _fault == null && _note == null) return;
    setState(() {
      _clear();
      _typing = true;
    });
  }

  void _pick(DebridProvider service) {
    final standing = ref.read(debridStandingProvider);
    if (service == _serviceIn(standing)) return;
    final isKnown =
        !_reading &&
        standing is! DebridUnreadable &&
        standing is! DebridNotKnown;
    setState(() {
      _clear();
      _picked = service;
      // Back at the service whose code is kept, a new one that was typed for it
      // is still meant. One that was typed for the other isn't.
      _typing =
          debridCodeOf(_code.text).isNotEmpty &&
          (!isKnown || _typedFor == service);
    });
  }

  void _replace() {
    setState(() {
      _clear();
      // What was typed for the other service isn't meant here.
      _code.clear();
      _typing = true;
    });
    _afterFrame(_codeNode.requestFocus);
  }

  /// Asks for a code in the field, and says [why] under it.
  void _askFor(_Said why) {
    _typing = true;
    _fault = why;
  }

  Future<void> _save(DebridProvider service, {bool unchecked = false}) async {
    if (_saving != null) return;
    final standing = ref.read(debridStandingProvider);
    if (service == DebridProvider.none) {
      return standing is DebridOff ? NfForm.close(context) : _disconnect();
    }
    final asker = FocusManager.instance.primaryFocus;
    final typed = _isTyped(service, standing) ? debridCodeOf(_code.text) : '';
    // Without a code the kept one is meant, but not where a new one is asked for.
    if (typed.isEmpty && _typing) {
      setState(() {
        _clear();
        _fault = (l10n) => l10n.debridCodeNeeded(service.label);
      });
      return _showSaid(asker);
    }
    // It stays the one that is shown, whatever becomes of the setup.
    _picked = service;
    final scope = CallScope();
    final why = await _change(
      scope,
      ref
          .read(debridSettingsProvider.notifier)
          .save(service, typed, unchecked: unchecked, scope: scope),
      closeWith: unchecked ? null : service,
    );
    if (why == null) return;
    setState(() {
      final said = _reason(service.label, why);
      switch (why.fault) {
        case DebridFault.refused:
          if (typed.isEmpty) _code.clear();
          _askFor(said);
        case DebridFault.noCode || DebridFault.keptUnread:
          _fault = said;
        case DebridFault.unwritable:
          _note = said;
          // Not when there is another code or service in the form by now.
          _tried = !scope.isCancelled;
        // Nobody has said that the code is wrong.
        case DebridFault.locked ||
            DebridFault.blocked ||
            DebridFault.tooMany ||
            DebridFault.service ||
            DebridFault.noAnswer ||
            DebridFault.offline ||
            DebridFault.unreadable ||
            DebridFault.said:
          _note = said;
          _tried = true;
          _isUnreached = switch (why.fault) {
            DebridFault.noAnswer ||
            DebridFault.offline ||
            DebridFault.unreadable => true,
            _ => false,
          };
          _untold = typed.isNotEmpty;
      }
    });
    _showSaid(asker);
  }

  /// Saves once more, after the Wi-Fi's sign-in. Its button goes with that, and the
  /// focus from there to the one that saves: Cancel would be the next.
  void _saveAgain(DebridProvider? service) {
    if (service == null) return;
    if (stopIdOf(FocusManager.instance.primaryFocus) == _signInStop) {
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), 'form.save');
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    unawaited(_save(service));
  }

  /// Switches debrid off and deletes the code, if that is really wanted: nobody
  /// can bring it back.
  Future<void> _disconnect() async {
    if (_disconnecting) return;
    final l10n = AppLocalizations.of(context)!;
    final asker = FocusManager.instance.primaryFocus;
    setState(_clear);
    // It would close the form under the question.
    if (_saving case final saving?) {
      _disconnecting = true;
      await saving.ended;
      // The form may have been left meanwhile.
      if (!mounted || !_disconnecting) return;
      _disconnecting = false;
      // It was a Disconnect already.
      if (ref.read(debridStandingProvider) is DebridOff) {
        return NfForm.close(context);
      }
    }
    final kept = _keptIn(ref.read(debridStandingProvider));
    final sure = await confirmNf(
      context,
      title: l10n.accountDisconnectAsk(
        kept == DebridProvider.none ? l10n.debrid : kept.label,
      ),
      body: l10n.debridDisconnectBody,
      confirmLabel: l10n.accountDisconnect,
      danger: true,
    );
    if (!sure || !mounted) return;
    final why = await _change(
      CallScope(),
      ref.read(debridSettingsProvider.notifier).clear(),
      deletes: true,
    );
    if (why == null) return;
    setState(() => _note = (l10n) => l10n.debridNotDeleted);
    _showSaid(asker);
  }

  /// Waits until a change of the setup under [scope] has [ended], and closes the
  /// form with [closeWith] if it is done. It gives the reason why it isn't, or
  /// null when there is nothing to say: it is done, or its check was ended.
  Future<DebridRefusal?> _change(
    CallScope scope,
    Future<DebridSaved> ended, {
    DebridProvider? closeWith,
    bool deletes = false,
  }) async {
    setState(() {
      _clear();
      _saving = (scope: scope, ended: ended, deletes: deletes);
    });
    final saved = await ended;
    if (!mounted) return null;
    setState(() => _saving = null);
    switch (saved) {
      // Whatever was typed or picked while it was being written: it is kept.
      case DebridKept() when !_disconnecting:
        NfForm.close(context, closeWith);
        return null;
      case DebridKept():
        setState(() {
          _code.clear();
          _typing = false;
        });
        return null;
      case DebridSaveStopped():
        return null;
      case DebridNotKept(:final why):
        return scope.isCancelled && why.fault != DebridFault.unwritable
            ? null
            : why;
    }
  }

  static _Said _reason(String service, DebridRefusal why) =>
      (l10n) => switch (why.fault) {
        DebridFault.refused => l10n.debridCodeWrong(service),
        DebridFault.locked => l10n.debridLocked(service),
        DebridFault.blocked => l10n.debridBlocked(service),
        DebridFault.tooMany => l10n.debridTooMany(service),
        DebridFault.service => l10n.debridTrouble(service),
        DebridFault.noAnswer => l10n.debridNoAnswer(service),
        DebridFault.offline => l10n.debridOffline,
        DebridFault.unreadable => l10n.debridAnswerUnread(service),
        DebridFault.said => l10n.debridSays(
          service,
          '\u2068${why.message}\u2069',
        ),
        DebridFault.unwritable => l10n.debridNotSaved,
        DebridFault.noCode => l10n.debridCodeNeeded(service),
        DebridFault.keptUnread => l10n.debridCodeNeededUnread(service),
      };

  /// Leaves the form: a check ends at once, and a change that is being written
  /// is waited for (R15), since it can't be stopped half way. The form stays
  /// where a code that was to go is still there, and says so.
  Future<void> _leave() async {
    if (_saving case final saving?) {
      _disconnecting = false;
      saving.scope.cancel();
      final came = await saving.ended.timeout(
        _patience,
        onTimeout: () => const DebridSaveStopped(),
      );
      if (saving.deletes && came is DebridNotKept) return;
    }
    if (mounted) NfForm.close(context);
  }

  /// Does [then] once the frame is done, and with it what the kit does for the
  /// focus of a control that went away.
  void _afterFrame(VoidCallback then) => afterFrameFocus(() {
    if (mounted) then();
  });

  /// Whether the focus shows, and [asker] still has it: whoever has moved on
  /// since stays there.
  bool _isStillWith(FocusNode? asker) =>
      InputModality.of(context).focusVisible &&
      FocusManager.instance.primaryFocus == asker;

  /// Brings what was just said into sight, as the other forms for an account do:
  /// the form can be longer than its window.
  ///
  /// The field gets the focus only from [asker], which had it when Save was
  /// pressed.
  void _showSaid(FocusNode? asker) => _afterFrame(() {
    if (_fault != null) {
      if (_isStillWith(asker)) _codeNode.requestFocus();
      if (_codePlace.currentContext case final place?) {
        ScrollReveal.reveal(
          place,
          const RevealPolicy.centreIfClipped(),
          animate: false,
        );
      }
    } else if (_notePlace.currentContext case final place?) {
      // The buttons are the form's end. They come into sight with the sentence,
      // whose beginning goes first where there is no room for all.
      final position = Scrollable.maybeOf(place)?.position;
      final box = place.findRenderObject();
      final view = RenderAbstractViewport.maybeOf(box);
      if (position == null || box == null || view == null) return;
      final start =
          view.getOffsetToReveal(box, 0).offset - context.nf.spacing.s16;
      position.jumpTo(
        math.max(
          position.minScrollExtent,
          math.min(position.maxScrollExtent, start),
        ),
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final standing = ref.watch(debridStandingProvider);
    final service = _serviceIn(standing);
    final hasService = service != null && service != DebridProvider.none;
    // While a TV's entry lies over the form, a code is being typed for the field
    // under it: that stays too.
    _hasField =
        hasService &&
        (_isTyped(service, standing) ||
            _hasField && !(ModalRoute.isCurrentOf(context) ?? true));
    final wantsSignIn = isSignInWanted(
      hasFailed: _isUnreached,
      onSignedIn: () => _saveAgain(service),
    );
    // Whether there is anything to switch off is to be known first.
    final waits =
        _reading && (service == null || service == DebridProvider.none);
    return PopScope(
      canPop: _saving == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: NfForm(
        help: l10n.debridAbout,
        fields: [
          if (standing case DebridUnreadable(:final wasSetUp))
            _Unread(
              key: const ValueKey('unread'),
              wasSetUp ? l10n.debridCodeUnreadNote : l10n.debridStoreUnreadNote,
              retry: l10n.retry,
              busy: _reading,
              onRetry: () => unawaited(_readAgain()),
            ),
          _Labelled(
            key: const ValueKey('service'),
            l10n.debridService,
            child: _Services(none: l10n.none, picked: service, onPicked: _pick),
          ),
          if (hasService)
            if (_hasField)
              KeyedSubtree(
                key: _codePlace,
                child: NfTextField(
                  controller: _code,
                  focusNode: _codeNode,
                  label: l10n.debridCode,
                  helper: l10n.debridCodeFrom(
                    '\u2068${_pageOf(service)}\u2069',
                  ),
                  error: _fault?.call(l10n),
                  obscure: true,
                  revealLabel: l10n.debridShowCode,
                  // Not after a pick: whoever goes from one service to the other
                  // stays there.
                  autofocus: _typing && _picked == null,
                  // Taken as typed, and written from left to right.
                  keyboardType: TextInputType.visiblePassword,
                  textInputAction: TextInputAction.done,
                  onChanged: _edited,
                  onSubmitted: (_) => unawaited(_save(service)),
                  stopId: 'form.code',
                ),
              )
            else
              _Labelled(
                key: const ValueKey('kept'),
                l10n.debridCode,
                child: _Kept(
                  l10n.debridCodeSaved,
                  replace: l10n.debridReplace,
                  onReplace: _replace,
                ),
              ),
          if (_note case final note?)
            wantsSignIn
                ? Column(
                    key: _notePlace,
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: context.nf.spacing.s12,
                    children: [
                      _Alert(l10n.wifiSignInTitle),
                      NfButton(
                        label: l10n.wifiSignInOpen,
                        style: NfButtonStyle.tonal,
                        onPressed: () =>
                            unawaited(openWifiSignIn(context, ref)),
                        stopId: _signInStop,
                      ),
                    ],
                  )
                : _Alert(key: _notePlace, note(l10n)),
        ],
        actions: [
          NfAlertAction(
            id: 'cancel',
            label: l10n.cancel,
            onPressed: () => unawaited(_leave()),
          ),
          if (_isSetUp(standing))
            NfAlertAction(
              id: 'disconnect',
              label: l10n.accountDisconnect,
              role: NfAlertRole.danger,
              onPressed: () => unawaited(_disconnect()),
            ),
          if (_untold && service != null)
            NfAlertAction(
              id: 'anyway',
              label: l10n.settingsSaveAnyway,
              onPressed: () => unawaited(_save(service, unchecked: true)),
            ),
          NfAlertAction(
            id: 'save',
            label: _tried ? l10n.retry : l10n.save,
            role: NfAlertRole.main,
            busy: _saving != null || waits,
            onPressed: waits
                ? () {}
                : service == null
                ? null
                : () => unawaited(_save(service)),
          ),
        ],
      ),
    );
  }

  /// Where [service] shows a person their code.
  static String _pageOf(DebridProvider service) => switch (service) {
    DebridProvider.realDebrid => 'real-debrid.com/apitoken',
    DebridProvider.allDebrid => 'alldebrid.com/apikeys',
    DebridProvider.torBox => 'torbox.app/settings',
    DebridProvider.none => '',
  };
}

/// Something of the form under its [label], as a text field has its own.
class _Labelled extends StatelessWidget {
  const _Labelled(this.label, {super.key, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: tokens.typography.label.copyWith(color: tokens.colors.text2),
        ),
        SizedBox(height: tokens.spacing.s4),
        child,
      ],
    );
  }
}

/// The choice between no service, Real-Debrid, AllDebrid and TorBox.
class _Services extends StatelessWidget {
  const _Services({
    required this.none,
    required this.picked,
    required this.onPicked,
  });

  /// The id of its focus group.
  static const String group = 'debrid-services';

  final String none;
  final DebridProvider? picked;
  final ValueChanged<DebridProvider> onPicked;

  static String _stopOf(DebridProvider service) =>
      'form.service.${service.name}';

  @override
  Widget build(BuildContext context) {
    final picked = this.picked;
    final spacing = context.nf.spacing;
    final isTv = FormFactor.of(context).isTv;
    final gap = isTv ? spacing.tvControlGap : spacing.s8;
    return FocusGroup(
      id: group,
      kind: FocusGroupKind.row,
      // On the one that holds, wherever the focus comes from.
      entry: FocusEntry.first,
      entryStopId: picked == null ? null : _stopOf(picked),
      child: Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (index, service) in DebridProvider.values.indexed)
            NfChip(
              label: service == DebridProvider.none ? none : service.label,
              selected: service == picked,
              // The panel at the side of a TV has no lines.
              filled: isTv,
              onSelected: (_) => onPicked(service),
              stopId: _stopOf(service),
              order: index,
            ),
        ],
      ),
    );
  }
}

/// Says that a code is kept, and offers to replace it.
class _Kept extends StatelessWidget {
  const _Kept(this.text, {required this.replace, required this.onReplace});

  final String text;
  final String replace;
  final VoidCallback onReplace;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Wrap(
      spacing: tokens.spacing.s12,
      runSpacing: tokens.spacing.s4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          text,
          style: tokens.typography.body.copyWith(color: tokens.colors.text1),
        ),
        NfButton(label: replace, onPressed: onReplace, stopId: 'form.replace'),
      ],
    );
  }
}

/// A sentence that a screen reader says as it comes: nothing else tells that the
/// asking is over.
class _Alert extends StatelessWidget {
  const _Alert(this.text, {super.key});

  final String text;

  // Merged: a note is a node of its own, and what is read out as it comes is the
  // label of the very node that is the live region.
  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      liveRegion: true,
      child: NfInfoNote(text, icon: NfIcons.alert),
    ),
  );
}

/// Says that the store didn't hand out what it has, and asks it again.
class _Unread extends StatelessWidget {
  const _Unread(
    this.text, {
    super.key,
    required this.retry,
    required this.busy,
    required this.onRetry,
  });

  final String text;
  final String retry;
  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: context.nf.spacing.s8,
    children: [
      _Alert(text),
      NfButton(
        label: retry,
        icon: NfIcons.refresh,
        busy: busy,
        onPressed: onRetry,
        stopId: 'form.again',
      ),
    ],
  );
}
