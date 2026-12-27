import 'dart:async' show StreamSubscription, unawaited;
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart'
    show
        Clipboard,
        KeyUpEvent,
        LogicalKeyboardKey,
        TextInputAction,
        TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SettingsPage;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, CatalogFault, CatalogFaultCode, mayWantSignIn;
import 'package:skystream/common/extensions/extension_waits.dart'
    show HubCheck, HubSites, hubChecksOf;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider, updateBrowser;
import 'package:skystream/common/l10n/site_check_text.dart' show siteCheckText;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsBodyPlace;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShows, stopIdOf;
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show AsksForSignIn, openWifiSignIn;
import 'package:skystream/features/extensions/application/address_in_hand.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart'
    show HubNoun;
import 'package:skystream/features/extensions/presentation/fault_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How a page adds what is typed. It never throws, and answers [AddDropped] for
/// one that [scope] ended. One that was being written by then is there all the
/// same, and [AddDone]: the form has closed, so that is the page's to say.
/// [onRead] is told how many of a collection's repositories have been read.
typedef AddsRepository = Future<AddOutcome> Function(
  String address, {
  required CallScope scope,
  void Function(int read, int of)? onRead,
});

/// What a system calls the form, its help, its field and its button (6C-R18).
typedef AddFormWords = ({String title, String help, String field});

/// The words of a system that takes a repository's address or its code.
AddFormWords addsByAddressOrCode(AppLocalizations l10n) => (
  title: l10n.extAddRepository,
  help: l10n.extAddHelp,
  field: l10n.extAddField,
);

/// Those of a system whose repositories are given out as links of its own too.
AddFormWords addsByAddressLinkOrCode(AppLocalizations l10n) => (
  title: l10n.extAddRepository,
  help: l10n.extAddHelpLink,
  field: l10n.extAddField,
);

/// The words of a system that takes the address of a repository's manifest and
/// nothing else.
AddFormWords addsByAddress(AppLocalizations l10n) => (
  title: l10n.extAddRepository,
  help: l10n.extAddHelpAddress,
  field: l10n.extAddFieldAddress,
);

/// Those of an add-on, which is its own repository and is added by its link.
AddFormWords addsByLink(AppLocalizations l10n) =>
    (title: l10n.addAddon, help: l10n.extAddonHelp, field: l10n.extAddonLink);

/// The words of a system whose extensions are a [noun].
AddFormWords Function(AppLocalizations l10n) addFormWordsOf(HubNoun noun) =>
    switch (noun) {
      HubNoun.provider => addsByAddressOrCode,
      HubNoun.extension => addsByAddressLinkOrCode,
      HubNoun.scraper => addsByAddress,
      HubNoun.addOn => addsByLink,
    };

/// Asks for the address or the code of a repository of [system], and has [add]
/// add it (plan 6C, §4; 6C-10). It completes with an [AddDone] or an
/// [AddAlready], or with null when the person left it. It says nothing of
/// either: the page does.
///
/// It is a sheet over the keyboard on a phone, a dialog on a tablet and a
/// desktop, and a panel on a TV, and starts with [address] in its field.
///
/// ## Leaving
///
/// Cancel, Back, Esc and a tap outside close it at once, whatever it is doing,
/// and stop that. What comes of it afterwards changes nothing here and says
/// nothing: a repository that was being written already is told of by [add]'s
/// page ([AddsRepository]).
///
/// ## What goes wrong
///
/// The reason stands under the field in a place of its own, whole at every text
/// size: a field cuts it after four lines, and the way on is said last. The
/// text stays. The button under the reason goes that way: the site's check,
/// after which it adds again by itself; Settings' network page; the page of the
/// system the file belongs to. Where the same again may help, the main button
/// says Retry.
///
/// The two pages lie under the form, so it closes for them, and the text waits
/// in [AddressInHand]: the page that takes it opens its form with it
/// ([TakesAddressInHand]).
///
/// ## The address
///
/// It can hold a key. It stands in the field and nowhere else: a reason names
/// the host alone. The clipboard is read when Paste is pressed, and at no other
/// time.
///
/// Its stops are `form.address`, `form.paste`, `form.way`, `form.cancel` and
/// `form.add`.
Future<AddOutcome?> showAddRepositoryForm(
  BuildContext context, {
  required ExtensionSystem system,
  required AddFormWords Function(AppLocalizations l10n) words,
  required AddsRepository add,
  String address = '',
}) async {
  final scope = CallScope();
  try {
    return await showNfForm<AddOutcome>(
      context,
      title: words(AppLocalizations.of(context)!).title,
      builder: (_) => _AddRepositoryForm(
        system: system,
        words: words,
        add: add,
        address: address,
        scope: scope,
      ),
    );
  } finally {
    // However it closed, and before it is out of sight.
    scope.cancel();
  }
}

class _AddRepositoryForm extends ConsumerStatefulWidget {
  const _AddRepositoryForm({
    required this.system,
    required this.words,
    required this.add,
    required this.address,
    required this.scope,
  });

  final ExtensionSystem system;
  final AddFormWords Function(AppLocalizations l10n) words;
  final AddsRepository add;

  /// What stands in the field at first.
  final String address;

  /// The form's, which its close cancels.
  final CallScope scope;

  @override
  ConsumerState<_AddRepositoryForm> createState() => _AddRepositoryFormState();
}

/// What the form is doing.
enum _Work { none, adding, atSite }

class _AddRepositoryFormState extends ConsumerState<_AddRepositoryForm>
    with AsksForSignIn {
  static const String _wayStop = 'form.way', _addStop = 'form.add';

  late final TextEditingController _text = TextEditingController(
    text: widget.address,
  );
  final FocusNode _field = FocusNode(debugLabel: 'AddRepositoryForm address');

  /// Where the reason stands, with its button.
  final GlobalKey _saidPlace = GlobalKey();

  _Work _work = _Work.none;

  /// How far a collection is read, while one is.
  ({int read, int of})? _reading;

  /// Why the last try failed, until the text changes.
  CatalogFault? _fault;

  /// Whether the Wi-Fi wants a sign-in, which may be why.
  bool _wantsSignIn = false;

  /// [_fault] as it is said now.
  CatalogFault? get _said => switch (_fault) {
    final fault? => faultNow(fault, wantsSignIn: _wantsSignIn),
    null => null,
  };

  /// Whether Paste found nothing.
  bool _foundNothing = false;

  /// The sites' checks: one that the reason names may be passed meanwhile, in the
  /// store with a newer browser say.
  late final StreamSubscription<void> _checks;

  @override
  void initState() {
    super.initState();
    _checks = ref.read(hostChecksProvider).changes.listen((_) {
      if (_fault != null && _work == _Work.none && mounted) _siteMoved();
    });
  }

  @override
  void dispose() {
    unawaited(_checks.cancel());
    _text.dispose();
    _field.dispose();
    super.dispose();
  }

  /// Whether the person has left the form: an answer is nobody's then.
  bool get _isLeft => !mounted || widget.scope.isCancelled;

  FaultWay get _way => switch (_said) {
    null => FaultWay.none,
    final fault => switch (faultWayOf(
      fault,
      system: widget.system,
      offerGithubProxy: !ref.read(githubProxyOn),
    )) {
      // As on a hub's row: only what a person can pass has Verify.
      FaultWay.verify when _work == _Work.atSite => FaultWay.verify,
      FaultWay.verify => switch (_site) {
        HubCheck(canUpdate: true) => FaultWay.browser,
        HubCheck(wantsPerson: true) ||
        HubCheck(pending: true) => FaultWay.verify,
        _ => FaultWay.retry,
      },
      final way => way,
    },
  };

  /// The check that the last try failed for; null when it was something else, and
  /// once it is passed.
  HubCheck? get _site => HubSites(
    hubChecksOf(
      ref.read(hostChecksProvider).since(_appStart),
      registered: () => const [],
    ),
  ).ofFault(_fault);

  static final DateTime _appStart = DateTime.fromMillisecondsSinceEpoch(0);

  void _edited(String _) {
    if (_fault == null && !_foundNothing) return;
    setState(() {
      _fault = null;
      _foundNothing = false;
    });
  }

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    } on Object {
      // A clipboard that can't be read holds nothing for us.
    }
    if (_isLeft || _work != _Work.none) return;
    if (text == null || text.isEmpty) {
      setState(() {
        _fault = null;
        _foundNothing = true;
      });
      return _showSaid();
    }
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _edited(text);
    _field.requestFocus();
  }

  /// Adds what the field holds.
  Future<void> _add() async {
    if (_work != _Work.none) return;
    final held = _hold();
    setState(() {
      _work = _Work.adding;
      _reading = null;
      _fault = null;
      _foundNothing = false;
    });
    final outcome = await widget.add(
      _text.text,
      scope: widget.scope,
      onRead: (read, of) {
        if (!_isLeft) setState(() => _reading = (read: read, of: of));
      },
    );
    if (!mounted || _isLeft) return;
    switch (outcome) {
      case AddDone() || AddAlready():
        NfForm.close(context, outcome);
      case AddDropped():
        _rest(null, held);
      case AddRefused(:final fault):
        _rest(fault, held);
    }
  }

  /// Shows the person the check of the site at [host], and once it is passed
  /// adds again.
  Future<void> _verify(String host) async {
    if (_work != _Work.none) return;
    setState(() => _work = _Work.atSite);
    var isPassed = false;
    try {
      isPassed = await ref
          .read(hostChecksProvider)
          .verify(host, stillWanted: () => !_isLeft);
    } on Object {
      // As one that wasn't passed: the reason stands, and so does its button.
    }
    if (_isLeft) return;
    _work = _Work.none;
    if (isPassed) return _add();
    _siteMoved();
  }

  /// The site's check may stand elsewhere now, and its button may go with that:
  /// the focus goes on to the one that tries again. Cancel would be the next.
  void _siteMoved() {
    if (!_hasWay && stopIdOf(FocusManager.instance.primaryFocus) == _wayStop) {
      _focus(_addStop);
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    setState(() {});
  }

  /// Goes to [page], and leaves the text for [taker]'s page.
  void _goTo(SettingsPage page, {required ExtensionSystem taker}) {
    final navigator = ref.read(appNavigatorProvider);
    ref.read(addressInHandProvider).leave(taker, _text.text.trim());
    NfForm.close(context);
    navigator.openSettings(page);
  }

  // The focus.

  bool _focus(String stop) =>
      FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop);

  /// Takes the focus from the field, which is about to lock, or from the
  /// reason's button, which is about to go, to the button that says what goes
  /// on: the next OK there does nothing. It gives where the focus is then.
  FocusNode? _hold() {
    if (_field.hasFocus ||
        stopIdOf(FocusManager.instance.primaryFocus) == _wayStop) {
      _focus(_addStop);
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    return FocusManager.instance.primaryFocus;
  }

  /// ↓ from [child], the last thing over the buttons on a TV while [isLast],
  /// goes to the one that adds, as long as that can be pressed. They start on the
  /// left there, so Cancel is the nearer one, and the kit's form names no button
  /// to come to.
  Widget _overButtons({required bool isLast, required Widget child}) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (_, event) {
      if (!isLast ||
          event is KeyUpEvent ||
          event.logicalKey != LogicalKeyboardKey.arrowDown) {
        return KeyEventResult.ignored;
      }
      _focus(_addStop);
      return KeyEventResult.handled;
    },
    child: child,
  );

  /// The try is over, for [fault] when there is one.
  void _rest(CatalogFault? fault, FocusNode? held) {
    setState(() {
      _work = _Work.none;
      _reading = null;
      _fault = fault;
    });
    _showSaid(held: held);
  }

  /// Brings what was just said into sight, once it is laid out, and the focus,
  /// where it shows, to the button that helps, else to the field. Whoever has
  /// moved on from [held], to Cancel say, stays there.
  void _showSaid({FocusNode? held}) => afterFrameFocus(() {
    if (!mounted) return;
    if (held != null &&
        focusShows &&
        FocusManager.instance.primaryFocus == held) {
      if (_hasWay) {
        _focus(_wayStop);
      } else if (_way == FaultWay.none) {
        _field.requestFocus();
      }
    }
    final place = _saidPlace.currentContext;
    if (place == null) return;
    final position = Scrollable.maybeOf(place)?.position;
    final box = place.findRenderObject();
    final view = RenderAbstractViewport.maybeOf(box);
    if (position == null || box == null || view == null) return;
    // The whole reason with its button when there is room, else its beginning.
    final margin = context.nf.spacing.s16;
    final start = view.getOffsetToReveal(box, 0).offset - margin;
    final end = view.getOffsetToReveal(box, 1).offset + margin;
    final to = position.pixels > start
        ? start
        : math.min(start, math.max(position.pixels, end));
    position.jumpTo(
      to.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  });

  /// Whether the reason has a button of its own.
  bool get _hasWay =>
      _otherSystem != null ||
      switch (_way) {
        FaultWay.verify ||
        FaultWay.browser ||
        FaultWay.network ||
        FaultWay.signIn => true,
        FaultWay.none || FaultWay.retry => false,
      };

  /// The system the file belongs to, where that is why.
  ExtensionSystem? get _otherSystem => switch (_fault) {
    CatalogFault(code: CatalogFaultCode.otherSystem, :final otherSystem) =>
      otherSystem,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (title: _, :help, :field) = widget.words(l10n);
    final isTv = context.nf.device == DeviceClass.tv;
    final isAtRest = _work == _Work.none;
    // Off, the reason names it.
    ref.watch(githubProxyOn);
    _wantsSignIn = isSignInWanted(
      hasFailed: switch (_fault) {
        final fault? => mayWantSignIn(fault),
        null => false,
      },
      onSignedIn: () => unawaited(_add()),
    );
    final way = _way;
    return NfForm(
      // It tells of Paste, which a TV hasn't; the field's label says the rest.
      help: isTv ? null : help,
      fields: [
        _overButtons(
          isLast: isTv && isAtRest && !_hasWay,
          child: NfTextField(
            controller: _text,
            focusNode: _field,
            label: field,
            autofocus: true,
            enabled: isAtRest,
            // An address is taken as typed: no corrections, no suggestions.
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onChanged: _edited,
            onSubmitted: (_) => unawaited(_add()),
            stopId: 'form.address',
            trailing: isTv
                ? null
                : NfButton(
                    label: l10n.extAddPaste,
                    style: NfButtonStyle.text,
                    size: NfButtonSize.s,
                    onPressed: isAtRest ? () => unawaited(_paste()) : null,
                    stopId: 'form.paste',
                  ),
          ),
        ),
        if (_wordsOf(l10n) case final said?)
          Column(
            key: _saidPlace,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.nf.spacing.s12,
            children: [
              // Said once, as it comes: the live region is the note itself, which
              // is a node of its own.
              MergeSemantics(
                child: Semantics(
                  liveRegion: true,
                  child: NfInfoNote(said, icon: NfIcons.alert),
                ),
              ),
              if (_wayButton(l10n, way) case final button?)
                _overButtons(isLast: isTv && isAtRest, child: button),
            ],
          ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        NfAlertAction(
          id: 'add',
          label: switch ((_work, _reading)) {
            (_Work.adding, final reading?) => l10n.extAddReading(
              reading.read,
              reading.of,
            ),
            (_Work.adding, null) => l10n.extAddAdding,
            _ => way == FaultWay.none ? l10n.extAddAdd : l10n.retry,
          },
          // With a glyph the busy button keeps its words beside the spinner.
          icon: _work != _Work.adding && way != FaultWay.none
              ? NfIcons.refresh
              : NfIcons.add,
          role: NfAlertRole.main,
          busy: _work == _Work.adding,
          onPressed: () => unawaited(_add()),
        ),
      ],
    );
  }

  /// What stands under the field.
  String? _wordsOf(AppLocalizations l10n) => switch ((_said, _site)) {
    (null, _) => _foundNothing ? l10n.extAddNothingToPaste : null,
    // A check that nobody can pass now says why.
    (_, final site?) when !site.wantsPerson && !site.pending => siteCheckText(
      l10n,
      site.state,
      elsewhere: site.elsewhere,
      canUpdate: site.canUpdate,
    ),
    (final fault?, _) => faultTextOf(
      l10n,
      fault,
      system: widget.system,
      offerGithubProxy: !ref.read(githubProxyOn),
    ),
  };

  /// The button under the reason.
  Widget? _wayButton(AppLocalizations l10n, FaultWay way) {
    final (String label, VoidCallback onPressed)? goes = switch (_otherSystem) {
      final other? => (
        l10n.extAddOpenPage(systemPageNameOf(l10n, other)),
        () => _goTo(SettingsPage.of(other), taker: other),
      ),
      null => switch (way) {
        FaultWay.verify => (
          l10n.clearanceVerify,
          () => unawaited(_verify(_fault!.host!)),
        ),
        FaultWay.network => (
          l10n.network,
          () => _goTo(SettingsPage.network, taker: widget.system),
        ),
        FaultWay.browser => (
          l10n.extUpdateWebView,
          () => unawaited(updateBrowser()),
        ),
        FaultWay.signIn => (
          l10n.wifiSignInOpen,
          () => unawaited(openWifiSignIn(context, ref)),
        ),
        FaultWay.none || FaultWay.retry => null,
      },
    };
    if (goes == null) return null;
    return NfButton(
      label: goes.$1,
      style: NfButtonStyle.tonal,
      busy: _work == _Work.atSite,
      onPressed: goes.$2,
      stopId: _wayStop,
    );
  }
}

/// Has a page of [system] take the address that waits for it ([AddressInHand])
/// as soon as it is the place, and not only shown beside Settings' list, and as
/// it comes back on the screen from under another page.
class TakesAddressInHand extends ConsumerStatefulWidget {
  const TakesAddressInHand({
    super.key,
    required this.system,
    required this.onAddress,
    required this.child,
  });

  final ExtensionSystem system;

  /// Opens the page's form with it.
  final void Function(BuildContext context, String address) onAddress;

  final Widget child;

  @override
  ConsumerState<TakesAddressInHand> createState() => _TakesAddressInHandState();
}

class _TakesAddressInHandState extends ConsumerState<TakesAddressInHand> {
  /// Whether the page is the place and on the screen, and whether it has yet to
  /// look for the text since.
  bool _isThere = false;
  bool _isDue = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasThere = _isThere;
    _isThere =
        SettingsBodyPlace.of(context).chosen &&
        TickerMode.valuesOf(context).enabled;
    // Only as it comes: a page that the person is leaving for Settings' network
    // page must not take the text at once.
    _isDue = _isThere && (_isDue || !wasThere);
    // A gesture for Back shows the page before the one over it has gone.
    if (!_isDue || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    _isDue = false;
    // A route can't be opened while the page is built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final address = ref.read(addressInHandProvider).take(widget.system);
      if (address != null) widget.onAddress(context, address);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
