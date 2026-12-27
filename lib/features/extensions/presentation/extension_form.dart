import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/services.dart' show KeyDownEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show isDataStoreFull;
import 'package:sky_extensions/sky_extensions.dart'
    show
        SkyStreamField,
        SkyStreamForm,
        SkyStreamRegistered,
        SkyStreamSettingType;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/extension_form.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show extensionProblemOf;
import 'package:skystream/common/extensions/form_more.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/extensions/application/extension_settings.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart'
    show hubWorksProvider;
import 'package:skystream/features/extensions/domain/extension_form_layout.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/extension_form_fields.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Opens the form with the own settings of the extension [id], which is called
/// [name] and is installed in [version], and is over when it has closed (plan
/// 6D, §4): a sheet on a phone, a dialog on a tablet and a desktop, a panel on
/// a TV. **Whatever opens the form calls this:** the gear, a menu, the detail.
///
/// Once something was saved, the extension's row says so.
///
/// The focus goes back to what had it as the form opened. A menu that opened it
/// has gone by then, so it gives [backTo]: what had the focus before the menu
/// did.
Future<void> openExtensionForm(
  BuildContext context, {
  required HubSystem hub,
  required ExtensionId id,
  required String name,
  String? version,
  FocusNode? backTo,
}) async {
  // What opens it may have gone when it closes.
  final app = ProviderScope.containerOf(context, listen: false);
  final l10n = AppLocalizations.of(context)!;
  final isSaved = await showNfAdaptive<bool>(
    context,
    intent: OverlayIntent.form,
    title: inOwnDirection(context, name),
    subtitle: version == null
        ? l10n.settings
        : l10n.extFormSubtitle(inOwnDirection(context, version)),
    scrollable: false,
    builder: (_) => ExtensionFormView(hub: hub, id: id),
  );
  // Its script may have said just now whether there is anything to set.
  app.read(extensionSettingsProvider.notifier).look();
  if (isSaved ?? false) {
    app.read(hubWorksProvider(hub.system).notifier).saved(id);
  }
  if (backTo == null) return;
  afterFrameFocus(() {
    final place = backTo.context;
    if (place != null &&
        place.mounted &&
        backTo.canRequestFocus &&
        (ModalRoute.isCurrentOf(place) ?? true)) {
      backTo.requestFocus();
    }
  });
}

/// How many of the providers inside the extension [id] are switched off, and
/// how many it has: "2 of 5 providers are off". Null for nothing to say: all of
/// them are on, or it doesn't run.
///
/// [view] is what can be searched (`searchableProvidersProvider`), and
/// [registered] what the runtime has.
({int off, int all})? providersOffOf(
  ExtensionId id, {
  required SearchableProviders? view,
  required List<SkyStreamRegistered> registered,
}) {
  final switchedOff = view?.switchedOff[id];
  if (switchedOff == null) return null;
  final ids = {
    for (final one in registered)
      if (one.plugin == id)
        for (final served in one.providers ?? const []) ?served.subId,
  };
  // A switch may be left of a provider that the extension has no more.
  final off = ids.where(switchedOff.contains).length;
  return off == 0 ? null : (off: off, all: ids.length);
}

/// "2 of 5 providers are off", as it is now, for the extension [id]; null for
/// nothing to say ([providersOffOf]). A menu says it under its title and a
/// detail in a line of its own.
String? providersOffText(WidgetRef ref, AppLocalizations l10n, ExtensionId id) {
  if (ref.read(safeStartDecisionProvider).skipExtensions) return null;
  final view = ref.read(searchableProvidersProvider).value;
  // Nearly always none is off, and then nobody has to ask the runtime.
  if (view?.switchedOff[id] == null) return null;
  final count = providersOffOf(
    id,
    view: view,
    registered: ref.read(skyStreamRuntimeProvider).registered,
  );
  return count == null ? null : l10n.extFormProvidersOff(count.off, count.all);
}

/// As [providersOffText], and again whenever a switch changes: for a build.
String? watchProvidersOffText(
  WidgetRef ref,
  AppLocalizations l10n,
  ExtensionId id,
) {
  ref.watch(
    searchableProvidersProvider.select((view) => view.value?.switchedOff[id]),
  );
  return providersOffText(ref, l10n, id);
}

/// What the form of an extension's own settings holds (plan 6D, R2 to R6 and
/// §4): the switches of its providers, its settings, its website address, and
/// Close and Save under them. It closes with whether anything was saved.
///
/// ## It opens at once, and nothing moves
///
/// What the manifest says stands there before anybody has asked the script, and
/// also when the script hangs, throws, or doesn't run. A still row stands under
/// it for as long as the script is asked, and what that says comes there
/// ([FormLayout]). So does the reason when it says nothing, with "Try again",
/// which asks for the missing part alone. A field somebody is in, or has
/// changed, stays as it is.
///
/// A form that waits for the script's part takes all the height it can have from
/// the start: a sheet or a dialog that grew with that part would push away what
/// stands in it.
///
/// ## Save
///
/// Nothing applies before Save, which writes what was changed and nothing else,
/// all or nothing. What can't be saved is said under its field, and Save goes to
/// the first of them. When the save fails, the form stays as it is with the
/// reason over its buttons.
///
/// A form that has more than SkyStream's ([ExtensionForm.more]) is written whole,
/// also where nothing was changed: its script expects each of its values once
/// somebody has saved (6G-R6). "Use the defaults" only fills its fields.
///
/// ## Leaving
///
/// With something changed every way out asks first, Back and a drag among them:
/// they all are a pop, which the form's [PopScope] refuses. Without changes
/// nothing asks.
///
/// ## What it says of the values
///
/// Nothing: they can be passwords. A field is named by its place, and a failure
/// in the log by its type.
class ExtensionFormView extends ConsumerStatefulWidget {
  const ExtensionFormView({super.key, required this.hub, required this.id});

  final HubSystem hub;
  final ExtensionId id;

  @override
  ConsumerState<ExtensionFormView> createState() => _ExtensionFormViewState();
}

/// Where the asking for the script's part stands.
enum _Asking { runs, again, failed, over }

class _ExtensionFormViewState extends ConsumerState<ExtensionFormView>
    with WidgetsBindingObserver {
  /// How high the form gets in a dialog, at the most.
  static const double _dialogHeight = 560;

  /// How far past its ends the list builds while [_isWhole]: all of it.
  static const double _whole = 1e5;

  final ScrollController _scroll = ScrollController();
  final FocusNode _again = FocusNode(debugLabel: 'extension form, again');
  final GlobalKey _actions = GlobalKey(debugLabel: 'extension form, actions');

  /// Who tells what is known of the extension's settings, and the last that was
  /// said.
  late final ProviderSubscription<AsyncValue<ExtensionForm>> _heard;
  ExtensionForm? _said;
  FormDraft? _draft;
  FormLayout _layout = FormLayout.nothing;
  _Asking _asking = _Asking.runs;

  /// Why the script's part is missing. While it is asked again it stands.
  String Function(AppLocalizations l10n)? _missing;

  /// What is typed in, by its row's place, for as long as the form is open: a
  /// row that is scrolled away is built anew when it comes back.
  final Map<int, TextEditingController> _texts = {};
  final Map<int, FocusNode> _nodes = {};

  /// The rows a person has been at.
  final Set<int> _touched = {};

  /// The rows Save has refused.
  final Set<int> _bad = {};

  /// The rows whose password is kept and gets another one: their field is there.
  final Set<int> _replaced = {};

  /// Whether the website address is typed in, and not one of the list's.
  bool _isAddressTyped = false;

  bool _isSaving = false;
  bool _isAsked = false;
  bool _isClosing = false;

  /// Why the last save failed.
  String Function(AppLocalizations l10n)? _notSaved;

  /// Saves all the same, at the price that [_notSaved] says; null where that
  /// can't help.
  SaveExtensionForm? _anyway;

  /// Whether the whole list is built: for the moment in which Save looks for a
  /// field that may be far away.
  bool _isWhole = false;

  /// Whether a person has pressed a key or touched the form since it opened.
  bool _hasActed = false;

  /// Whether the script's part was still to come as the form opened.
  bool _takesAll = false;

  String get _group => 'settings-${widget.hub.system.name}.form';

  String _stopOf(FormRow row) => '$_group.field-${row.place}';

  SkyStreamForm get _form => _layout.drawn(_said!.form);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _heard = ref.listenManual(
      extensionFormProvider(widget.id),
      (_, next) => _hears(next),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _again.dispose();
    for (final text in _texts.values) {
      text.dispose();
    }
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  // What is known.

  void _hears(AsyncValue<ExtensionForm> next) {
    // While it is asked again the last answer is still there.
    if (_isClosing || next.isLoading) return;
    switch (next) {
      case AsyncData(:final value):
        _says(value);
      case AsyncError():
        final said = _said;
        setState(() {
          _asking = _Asking.failed;
          _missing = (l10n) => said == null
              ? l10n.catalogErrorUnexpected
              : _missingFrom(said, l10n, l10n.catalogErrorUnexpected);
        });
        _toRetry();
      case _:
        return;
    }
  }

  void _says(ExtensionForm said) {
    final isFirst = _said == null;
    final SkyStreamForm(:fault, :complete) = said.form;
    final isOver = !said.asksScript || complete || fault != null;
    final missing = _missingIn(said);
    final before = _layout;
    final hadAgain = _again.hasFocus;
    setState(() {
      _said = said;
      // What was stored as it opened, for as long as it is open.
      // Where nothing stood yet, nobody has changed anything either.
      if (_draft == null || before.rows.isEmpty) {
        _draft = FormDraft(said.values);
      }
      if (isFirst) _takesAll = !isOver;
      _layout = before.grownBy(
        said.form,
        offersAddress: isOver,
        isTouched: _isTouched,
        more: said.more?.fields ?? const {},
      );
      _keepTexts();
      if (!isOver) {
        // What the manifest says once more, on the way to the answer.
        if (_asking != _Asking.again) _asking = _Asking.runs;
      } else {
        _asking = missing == null ? _Asking.over : _Asking.failed;
        _missing = missing;
      }
    });
    final had = {for (final row in before.rows) row.place};
    final come = _layout.rows.where((row) => !had.contains(row.place));
    if (hadAgain && _asking == _Asking.over) {
      // The button goes, and what it brought takes the focus.
      _focusAfterFrame(
        (come.firstOrNull ?? _layout.rows.lastOrNull),
        when: () => true,
      );
    } else if (had.isEmpty && come.isNotEmpty) {
      // The form opened with nothing but its buttons, a moment ago.
      _focusAfterFrame(come.first, when: _isUntouched);
    } else if (_asking == _Asking.failed) {
      _toRetry();
    }
  }

  /// Why the script's part isn't in [said] and won't come, or null where nothing
  /// went wrong: one that is off, and all in a safe start, have a note for it.
  String Function(AppLocalizations l10n)? _missingIn(ExtensionForm said) {
    if (said.more?.isUnread ?? false) return (l10n) => l10n.extFormUnread;
    if (said.form.fault case final fault?) {
      final problem = extensionProblemOf(fault);
      return (l10n) =>
          _missingFrom(said, l10n, extensionProblemText(l10n, problem));
    }
    return said.asksScript || said.isOff || _isSafeStart
        ? null
        : (l10n) => _missingFrom(said, l10n, l10n.extFormNotRunning);
  }

  /// That [said] lacks the script's part, for [reason]: a part of its settings,
  /// or where only the script knows them, all of them.
  static String _missingFrom(
    ExtensionForm said,
    AppLocalizations l10n,
    String reason,
  ) => said.more == null
      ? l10n.extFormMissing(reason)
      : l10n.extFormNoFields(reason);

  bool get _isSafeStart => ref.read(safeStartDecisionProvider).skipExtensions;

  bool _isTouched(FormRow row) =>
      _touched.contains(row.place) ||
      (_nodes[row.place]?.hasFocus ?? false) ||
      (row is FormAddressRow && _draft!.address != _draft!.values.address);

  /// Gives the fields nobody has touched what they hold now, and lets go of
  /// what is typed in no more.
  void _keepTexts() {
    final fields = {
      for (final row in _layout.rows)
        if (row is FormAddressRow || row is FormFieldRow && _isTyped(row.field))
          row.place: row,
    };
    for (final place in [..._texts.keys]) {
      final row = fields[place];
      if (row == null) {
        // The frame that draws the form without them comes first.
        final text = _texts.remove(place);
        final node = _nodes.remove(place);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          text?.dispose();
          node?.dispose();
        });
      } else if (row is FormFieldRow && !_isTouched(row)) {
        final text = _draft!.textOf(_form, row.field);
        if (_texts[place]!.text != text) _texts[place]!.text = text;
      }
    }
  }

  static bool _isTyped(SkyStreamField field) =>
      field.type == SkyStreamSettingType.text ||
      field.type == SkyStreamSettingType.url;

  void _askAgain() {
    if (_asking != _Asking.failed) return;
    setState(() => _asking = _Asking.again);
    ref.invalidate(extensionFormProvider(widget.id));
  }

  // What a person does.

  /// Takes down a change at the place [place], which [set] makes.
  void _change(int place, VoidCallback set) {
    final draft = _draft!;
    final wasChanged = draft.isChanged;
    set();
    _touched.add(place);
    final wasBad = _bad.remove(place);
    // A key in a field builds nothing, but for the first.
    if (wasBad || draft.isChanged != wasChanged) setState(() {});
  }

  void _type(FormFieldRow row, String text) =>
      _change(row.place, () => _draft!.setText(_form, row.field, text));

  void _set(FormFieldRow row, String value) {
    _type(row, value);
    setState(() {});
  }

  void _switch(FormProviderRow row, bool on) {
    _change(row.place, () => _draft!.setOn(row.provider.id, on));
    setState(() {});
  }

  void _typeAddress(FormAddressRow row, String text) => _change(
    row.place,
    () => _draft!.setAddress(text.trim().isEmpty ? null : text),
  );

  void _pickAddress(FormAddressRow row, FormAddressChoice picked) {
    switch (picked) {
      case FormAddressStored(:final url):
        _isAddressTyped = false;
        _change(row.place, () => _draft!.setAddress(url));
      case FormAddressTyped():
        if (!_isAddressTyped) {
          _isAddressTyped = true;
          final form = _form;
          final now = _draft!.address;
          final isOwn =
              now == null || form.domains.any((domain) => domain.url == now);
          // Its site alone: what is stored may have a key behind it.
          final text = isOwn ? '' : siteShownOf(now);
          _textOf(row.place, () => text).text = text;
          _typeAddress(row, text);
        }
        _toField(row.place);
    }
    setState(() {});
  }

  TextEditingController _textOf(int place, String Function() text) {
    if (!_texts.containsKey(place)) {
      _texts[place] = _QuietText(text());
    }
    return _texts[place]!;
  }

  FocusNode _nodeOf(int place) =>
      _nodes[place] ??= FocusNode(debugLabel: 'extension form, field $place');

  /// What a person does about the password that is kept for [row].
  void _settlePassword(FormFieldRow row, FormPasswordWay way) {
    final FormFieldRow(:place, :field) = row;
    _change(place, () {
      way == FormPasswordWay.remove
          ? _draft!.removePassword(field)
          : _draft!.keepPassword(field);
    });
    setState(() {});
    if (way != FormPasswordWay.replace) return;
    _replaced.add(place);
    _toField(place);
  }

  /// Whether the password that is kept for [row] stands there in the place of its
  /// field.
  bool _isKept(FormFieldRow row) =>
      row.more?.password != null && !_replaced.contains(row.place);

  /// Fills each field with its default, and has a password that has none go.
  /// Nothing of it is stored before Save.
  void _useDefaults() {
    final form = _form, draft = _draft!;
    setState(() {
      for (final row in _layout.rows) {
        if (row is! FormFieldRow) continue;
        final FormFieldRow(:place, :field, :more) = row;
        if (more == null) continue;
        final FormFieldMore(:password, :standard) = more;
        _touched.add(place);
        _bad.remove(place);
        _texts[place]?.text = standard;
        if (password == null) {
          draft.setText(form, field, standard);
        } else if (standard.isEmpty) {
          _replaced.remove(place);
          draft.removePassword(field);
        } else {
          _replaced.add(place);
          draft.setText(form, field, standard);
        }
      }
    });
  }

  Future<void> _save([SaveExtensionForm? by]) async {
    if (_isSaving || _isClosing) return;
    final said = _said, draft = _draft;
    final isWhole =
        said?.more != null && said!.form.complete && _layout.rows.isNotEmpty;
    if (said == null || draft == null || !draft.isChanged && !isWhole) {
      return _close(false);
    }
    final form = _form;
    final bad = [
      for (final row in _layout.rows)
        if (switch (row) {
          FormFieldRow(:final field, :final more) => draft.isBad(
            form,
            field,
            isNumber: more?.isNumber ?? false,
          ),
          FormAddressRow() => draft.isAddressBad(form),
          FormProviderRow() => false,
        })
          row.place,
    ];
    if (bad.isNotEmpty) {
      setState(() {
        _notSaved = null;
        _anyway = null;
        _bad.addAll(bad);
      });
      return _toField(bad.first);
    }
    setState(() {
      _notSaved = null;
      _anyway = null;
      _isSaving = true;
    });
    // A save has the form read anew. That is for one that stays open, not for
    // this one, whose script would run once more for nobody.
    _heard.pause();
    final log = ref.read(extensionLogProvider);
    final SaveExtensionForm save = by ?? ref.read(saveExtensionFormProvider);
    try {
      final isSaved = await save(
        ExtensionForm(
          id: said.id,
          form: form,
          values: draft.values,
          asksScript: said.asksScript,
          isOff: said.isOff,
          more: said.more,
        ),
        draft.edits,
      );
      if (mounted) _close(isSaved);
    } on Object catch (error) {
      // By its type alone: it is about values nobody may read.
      log(
        '${widget.hub.system.name} settings: a save failed '
        '(${error.runtimeType})',
        warning: true,
      );
      if (!mounted) return;
      _heard.resume();
      final isFull = isDataStoreFull(error);
      setState(() {
        _isSaving = false;
        _anyway = error is FormKeyShut ? error.anyway : null;
        _notSaved = (l10n) => error is FormKeyShut
            ? l10n.extFormKeyShut
            : isFull
            ? l10n.extFormNoRoom
            : l10n.extFormNotSaved;
      });
      _showActions();
    }
  }

  void _close(bool isSaved) {
    _isClosing = true;
    _heard.close();
    NfForm.close(context, isSaved);
  }

  Future<void> _leave() async {
    if (_isSaving || _isClosing) return;
    if (_draft?.isChanged ?? false) return _askToLeave();
    _close(false);
  }

  Future<void> _askToLeave() async {
    if (_isAsked || _isSaving || _isClosing) return;
    _isAsked = true;
    final l10n = AppLocalizations.of(context)!;
    final discards = await confirmNf(
      context,
      title: l10n.extFormDiscardTitle,
      confirmLabel: l10n.extFormDiscard,
      cancelLabel: l10n.extFormKeepEditing,
      danger: true,
    );
    _isAsked = false;
    if (discards && mounted) _close(false);
  }

  // The focus and the scroll.

  /// Whether the focus is where the form put it as it opened, and shows.
  bool _isUntouched() => !_hasActed && InputModality.of(context).focusVisible;

  void _focusAfterFrame(FormRow? row, {required bool Function() when}) =>
      _toStop(switch (row) {
        null => '$_group.close',
        FormFieldRow(:final field)
            when field.type == SkyStreamSettingType.toggleGroup =>
          '${_stopOf(row)}.0',
        _ => _stopOf(row),
      }, when: when);

  /// Where nothing but the buttons came, "Retry" is what to do next.
  void _toRetry() {
    if (_layout.rows.isNotEmpty || (_said?.isLeftAlone ?? false)) return;
    _toStop('$_group.again', when: _isUntouched);
  }

  void _toStop(String stop, {required bool Function() when}) =>
      afterFrameFocus(() {
        if (!mounted || !when()) return;
        FocusEngine.of(context)
            .focusStop(FocusMemory.routeKeyOf(context), stop);
      });

  /// Goes to the field at the place [place], wherever the list stands: it may be
  /// far from what is built.
  void _toField(int place) {
    setState(() {});
    afterFrameFocus(() {
      if (!mounted) return;
      final node = _nodeOf(place);
      if (_buildsAllFor(node.context)) return _toField(place);
      node.requestFocus();
      _reveal(node.context);
      setState(() => _isWhole = false);
    });
  }

  /// Has the whole list built for the next frame where [part], which is looked
  /// for, isn't built, and says whether it does. That is hundreds of rows at
  /// once in a long form, so only for what is out of reach.
  bool _buildsAllFor(BuildContext? part) {
    if (_isWhole || (part?.mounted ?? false)) return false;
    setState(() => _isWhole = true);
    return true;
  }

  /// Brings the whole of what is around [part] into sight: a field with its
  /// name and with what is wrong with it.
  void _reveal(BuildContext? part) {
    if (part == null || !part.mounted) return;
    Element? line;
    part.visitAncestorElements((element) {
      if (element.widget is _LineBox) line = element;
      return line == null && !identical(element, context);
    });
    if (line case final line?) {
      ScrollReveal.reveal(
        line,
        const RevealPolicy.centreIfClipped(),
        animate: false,
      );
    }
  }

  /// Brings the reason over the buttons into sight, where they stand at the end
  /// of the list and not under it.
  void _showActions() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    // With the reason over them they may have gone to the end of the list, and
    // that may be far from what is built.
    if (_buildsAllFor(_actions.currentContext)) return _showActions();
    _reveal(_actions.currentContext);
    setState(() => _isWhole = false);
  });

  @override
  void didChangeMetrics() {
    // A keyboard has come, or a window was turned: the field that is typed in
    // stays in sight, and so does what is said under it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final focused = _nodes.values.where((node) => node.hasFocus).firstOrNull;
      _reveal(focused?.context);
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    _hasActed = _hasActed || event is KeyDownEvent;
    return KeyEventResult.ignored;
  }

  // What stands there.

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !_isSaving && !(_draft?.isChanged ?? false),
    onPopInvokedWithResult: (isPopped, _) {
      if (!isPopped) unawaited(_askToLeave());
    },
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _onKey,
      child: Listener(
        onPointerDown: (_) => _hasActed = true,
        child: LayoutBuilder(builder: _body),
      ),
    ),
  );

  Widget _body(BuildContext context, BoxConstraints room) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final isDialog =
        FormFactor.of(context).overlayFor(OverlayIntent.form) ==
        OverlayKind.dialog560;
    final most = isDialog
        ? math.min(room.maxHeight, _dialogHeight)
        : room.maxHeight;
    final gap = isTv ? tokens.spacing.s16 : tokens.spacing.s24;
    final actions = _FormActions(
      key: _actions,
      group: _group,
      notSaved: _notSaved?.call(l10n),
      isSaving: _isSaving,
      isEmpty: _layout.rows.isEmpty,
      onClose: _leave,
      onSave: _save,
      onAnyway: switch (_anyway) {
        null => null,
        final anyway => () => unawaited(_save(anyway)),
      },
    );
    // The buttons stay in sight, but for where they would leave the fields
    // less room than they take: on a phone that lies on its side, over the
    // keyboard.
    final isPinned =
        2 * (actions.heightIn(context, room.maxWidth) + gap) <= most;
    final lines = [
      ..._lines(context, l10n),
      if (!isPinned)
        _Line('actions', over: SizedBox(height: gap), (_, _) => actions),
    ];
    final takesAll = _takesAll && !isTv;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: most),
      child: SizedBox(
        height: takesAll ? most : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              fit: takesAll ? FlexFit.tight : FlexFit.loose,
              child: FocusGroup(
                id: _group,
                kind: FocusGroupKind.list,
                child: ListView.builder(
                  controller: _scroll,
                  primary: false,
                  // Always: another kind of view would build the fields anew.
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  scrollCacheExtent: _isWhole
                      ? const ScrollCacheExtent.pixels(_whole)
                      : null,
                  itemCount: lines.length,
                  semanticChildCount: kNoListCount,
                  findChildIndexCallback: (key) {
                    final at = lines.indexWhere(
                      (line) => ValueKey<String>(line.id) == key,
                    );
                    return at < 0 ? null : at;
                  },
                  itemBuilder: (context, at) => _LineBox(
                    key: ValueKey<String>(lines[at].id),
                    child: lines[at].drawn(_placeOf(lines, at), at),
                  ),
                ),
              ),
            ),
            if (isPinned) ...[SizedBox(height: gap), actions],
          ],
        ),
      ),
    );
  }

  /// Where the line at [at] lies in its card.
  static NfRowPlace _placeOf(List<_Line> lines, int at) {
    final card = lines[at].card;
    if (card == null) return NfRowPlace.only;
    final opens = at == 0 || lines[at - 1].card != card;
    final closes = at == lines.length - 1 || lines[at + 1].card != card;
    return switch ((opens, closes)) {
      (true, true) => NfRowPlace.only,
      (true, false) => NfRowPlace.first,
      (false, true) => NfRowPlace.last,
      (false, false) => NfRowPlace.middle,
    };
  }

  List<_Line> _lines(BuildContext context, AppLocalizations l10n) {
    final said = _said;
    final NfTokens(:spacing, :sizes) = context.nf;
    final lines = <_Line>[];
    // What stands over a line: the gap to what is above it, and [heads].
    Widget? over(double gap, [List<Widget> heads = const []]) {
      final above = lines.isEmpty ? 0.0 : gap;
      if (above == 0 && heads.isEmpty) return null;
      return Padding(
        padding: EdgeInsets.only(top: above),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: heads,
        ),
      );
    }

    if (said != null && !said.asksScript && (_isSafeStart || said.isOff)) {
      final note = _isSafeStart
          ? l10n.extensionsOffThisLaunch
          : l10n.extFormSwitchOn;
      lines.add(_Line('note', (_, _) => NfInfoNote(note)));
    }
    final more = (said?.form.complete ?? false) ? said!.more : null;
    if (more?.trouble case final trouble?) {
      final note = trouble == FormPassword.shut
          ? l10n.extFormShut
          : l10n.extFormLost;
      lines.add(
        _Line('trouble', (_, _) => NfInfoNote(note, icon: NfIcons.alert)),
      );
    }
    if ((more?.isInTheOpen ?? false) &&
        context.nf.device == DeviceClass.desktop &&
        _layout.rows.any((row) => row is FormFieldRow && row.isSecret)) {
      lines.add(
        _Line(
          'open',
          over: over(spacing.s16),
          (_, _) => NfInfoNote(l10n.accountUnprotected, icon: NfIcons.alert),
        ),
      );
    }
    for (final FormGroup(:kind, :rows) in _layout.groups) {
      var head = <Widget>[
        NfRowCaption(switch (kind) {
          FormGroupKind.providers => l10n.extFormProviders,
          FormGroupKind.settings => l10n.settings,
          FormGroupKind.address => l10n.extFormAddress,
        }),
      ];
      // Rows that follow each other make one card, and a field stands alone.
      var card = 'card-${rows.first.place}';
      var isFirst = true;
      for (final row in rows) {
        final isField = row is FormFieldRow && _isTyped(row.field);
        final isGroup =
            row is FormFieldRow &&
            row.field.type == SkyStreamSettingType.toggleGroup;
        // One that offers nothing has nothing to show.
        if (isGroup && row.field.options.isEmpty) continue;
        final words = row is FormFieldRow
            ? row.more?.over ?? const <FormWords>[]
            : const <FormWords>[];
        if (words.isNotEmpty) {
          // What is said between two rows parts their card, and a caption of the
          // extension's own takes the place of the form's.
          card = 'card-under-words-${row.place}';
          head = [
            if (!words.first.isCaption) ...head,
            for (final one in words) FormWordsText(one),
          ];
        }
        final gap = isFirst || words.isNotEmpty
            ? sizes.groupsApart
            : isField || lines.last.card != card
            ? spacing.s16
            : sizes.rowsApart;
        if (isGroup) {
          final FormFieldRow(:place, :field) = row;
          for (var index = 0; index < field.options.length; index++) {
            lines.add(
              _Line(
                'field-$place.$index',
                card: 'group-$place',
                over: index > 0
                    ? over(sizes.rowsApart)
                    : over(isFirst ? gap : sizes.groupsApart, [
                        ...head,
                        FormSwitchesHead(
                          title: inOwnDirection(context, field.title),
                          description: field.description,
                        ),
                      ]),
                (place, order) => _groupSwitch(row, index, place, order),
              ),
            );
          }
          card = 'card-after-$place';
        } else {
          if (isField) card = 'card-after-${row.place}';
          lines.add(
            _Line(
              'field-${row.place}',
              card: isField ? null : card,
              over: over(gap, head),
              (place, order) => switch (row) {
                FormProviderRow() => _provider(row, place, order),
                FormFieldRow() => _field(context, l10n, row, place, order),
                FormAddressRow() => _address(context, l10n, row, place, order),
              },
            ),
          );
        }
        head = const [];
        isFirst = false;
      }
      if (kind == FormGroupKind.providers && _areAllOff(rows)) {
        lines.add(
          _Line(
            'none-on-${rows.first.place}',
            over: over(spacing.s8),
            // Merged, here and below: the note is a node of its own, and a live
            // one without words says nothing.
            (_, _) => MergeSemantics(
              child: Semantics(
                liveRegion: true,
                child: NfInfoNote(l10n.extFormNoneOn),
              ),
            ),
          ),
        );
      }
    }
    switch (_asking) {
      case _Asking.runs:
        lines.add(
          _Line(
            'still',
            over: over(sizes.groupsApart),
            (_, _) => const FormStillRow(),
          ),
        );
      case _Asking.failed || _Asking.again:
        final isAsking = _asking == _Asking.again;
        final isLeftAlone = !isAsking && (said?.isLeftAlone ?? false);
        final reason = isLeftAlone
            ? l10n.extFormMissing(l10n.extFaultHung)
            : _missing!(l10n);
        lines.add(
          _Line(
            'missing',
            over: over(sizes.groupsApart),
            (_, order) => _Missing(
              text: reason,
              isAsking: isAsking,
              onAgain: isLeftAlone ? null : _askAgain,
              focusNode: _again,
              stopId: '$_group.again',
              order: order,
            ),
          ),
        );
      case _Asking.over:
        final end = [
          for (final one in more?.end ?? const <FormWords>[])
            FormWordsText(one),
        ];
        if (_layout.groups.isNotEmpty) {
          if (more != null) {
            lines.add(
              _Line(
                'defaults',
                over: over(sizes.groupsApart, end),
                (_, order) => _Defaults(
                  onPressed: _useDefaults,
                  stopId: '$_group.defaults',
                  order: order,
                ),
              ),
            );
          }
        } else if (end.isNotEmpty) {
          lines.add(
            _Line(
              'words',
              over: over(spacing.s16, end),
              (_, _) => const SizedBox.shrink(),
            ),
          );
        } else if (said!.asksScript) {
          lines.add(
            _Line('nothing', (_, _) => NfInfoNote(l10n.extFormNothing)),
          );
        }
    }
    return lines;
  }

  bool _areAllOff(List<FormRow> rows) => rows.every(
    (row) => row is FormProviderRow && !_draft!.isOn(row.provider.id),
  );

  Widget _provider(FormProviderRow row, NfRowPlace place, int order) {
    final provider = row.provider;
    return NfRow.toggle(
      title: inOwnDirection(
        context,
        provider.name.trim().isEmpty ? provider.id : provider.name,
      ),
      value: _draft!.isOn(provider.id),
      onChanged: (on) => _switch(row, on),
      place: place,
      stopId: _stopOf(row),
      order: order,
    );
  }

  Widget _groupSwitch(
    FormFieldRow row,
    int index,
    NfRowPlace place,
    int order,
  ) {
    final field = row.field;
    final option = field.options[index];
    final switches = field.switchesOf(_draft!.textOf(_form, field));
    return NfRow.toggle(
      title: inOwnDirection(context, option.label),
      line: authorsWords(context, option.description),
      value: switches[option.value] ?? false,
      onChanged: (on) {
        final now = field.switchesOf(_draft!.textOf(_form, field));
        _set(row, jsonEncode({...now, option.value: on}));
      },
      place: place,
      stopId: '${_stopOf(row)}.$index',
      order: order,
    );
  }

  Widget _field(
    BuildContext context,
    AppLocalizations l10n,
    FormFieldRow row,
    NfRowPlace place,
    int order,
  ) {
    final field = row.field;
    final form = _form;
    final value = _draft!.textOf(form, field);
    final title = inOwnDirection(context, field.title);
    final stop = _stopOf(row);
    switch (field.type) {
      case SkyStreamSettingType.toggle:
        return NfRow.toggle(
          title: title,
          line: authorsWords(context, field.description),
          value: value == 'true',
          onChanged: (on) => _set(row, '$on'),
          place: place,
          stopId: stop,
          order: order,
        );
      case SkyStreamSettingType.select:
        final offered = {for (final option in field.options) option.value};
        // What is stored is on offer for as long as the form is open, whether
        // the extension still lists it or not: a person can go back to it.
        final kept = {_draft!.values.of(form, field), value}
          ..removeAll(offered);
        final options = [
          // First, as the list opens where the choice is: at its end a remote
          // would have all of it to climb.
          if (row.more != null && kept.remove(''))
            FormOption('', l10n.extFormNotChosen),
          for (final option in field.options)
            FormOption(
              option.value,
              inOwnDirection(context, option.label),
              line: option.description,
            ),
          for (final value in kept)
            FormOption(
              value,
              inOwnDirection(
                context,
                field.isAddress ? siteShownOf(value) : value,
              ),
            ),
        ];
        return FormChoice<String>(
          title: title,
          options: options,
          current: options.indexWhere((option) => option.value == value),
          onPicked: (picked) => _set(row, picked),
          onOpen: () => _touched.add(row.place),
          note: field.description,
          place: place,
          stopId: stop,
          order: order,
        );
      case SkyStreamSettingType.text || SkyStreamSettingType.url:
        final more = row.more;
        final password = more?.password;
        if (password != null && _isKept(row)) {
          final goes = _draft!.removesPassword(field);
          return FormChoice<FormPasswordWay>(
            title: title,
            options: formPasswordOptions(l10n, password, goes: goes),
            current:
                (goes ? FormPasswordWay.remove : FormPasswordWay.keep).index,
            onPicked: (way) => _settlePassword(row, way),
            onOpen: () => _touched.add(row.place),
            note: field.description,
            place: place,
            stopId: stop,
            order: order,
          );
        }
        final next = _typedAfter(row);
        return FormText(
          controller: _textOf(row.place, () => value),
          focusNode: _nodeOf(row.place),
          title: title,
          // One that nothing can read is no loss.
          description: password == null || password == FormPassword.lost
              ? field.description
              : [?field.description, l10n.extFormPasswordEmpty].join('\n'),
          hint: field.isAddress && form.ownAddress.isNotEmpty
              ? siteShownOf(form.ownAddress)
              : authorsWords(context, more?.hint),
          isSecret: row.isSecret,
          isAddress: field.isAddress || field.type == SkyStreamSettingType.url,
          isNumber: more?.isNumber ?? false,
          isBad: _bad.contains(row.place),
          onChanged: (text) => _type(row, text),
          onNext: next == null ? null : () => _toField(next.place),
          stopId: password == null ? stop : '$stop.typed',
          order: order,
        );
      case SkyStreamSettingType.toggleGroup:
        // Its switches are lines of their own.
        return const SizedBox.shrink();
    }
  }

  /// The field right under [row], when that is typed in too: the keyboard goes
  /// on to it.
  FormFieldRow? _typedAfter(FormFieldRow row) {
    final rows = _layout.rows.toList();
    final at = rows.indexOf(row) + 1;
    return at > 0 && at < rows.length
        ? switch (rows[at]) {
            final FormFieldRow next
                when _isTyped(next.field) && !_isKept(next) =>
              next,
            _ => null,
          }
        : null;
  }

  Widget _address(
    BuildContext context,
    AppLocalizations l10n,
    FormAddressRow row,
    NfRowPlace place,
    int order,
  ) {
    final form = _form;
    final draft = _draft!;
    final stored = draft.values.address;
    // What was stored stays on offer as long as the form is open.
    final options = formAddressOptions(
      context,
      own: form.ownAddress,
      listed: [
        for (final domain in form.domains) (name: domain.name, url: domain.url),
      ],
      current: stored,
    );
    final chosen = _isAddressTyped
        ? const FormAddressTyped()
        : FormAddressStored(draft.address);
    final stop = _stopOf(row);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormChoice<FormAddressChoice>(
          title: l10n.extFormAddress,
          options: options,
          current: math.max(
            0,
            options.indexWhere((option) => option.value == chosen),
          ),
          onPicked: (picked) => _pickAddress(row, picked),
          onOpen: () => _touched.add(row.place),
          place: place,
          stopId: stop,
          order: order,
        ),
        if (_isAddressTyped)
          Padding(
            padding: EdgeInsets.only(top: context.nf.spacing.s16),
            child: FormText(
              controller: _textOf(row.place, () => draft.address ?? ''),
              focusNode: _nodeOf(row.place),
              title: l10n.extFormAddress,
              hint: form.ownAddress.isEmpty
                  ? null
                  : siteShownOf(form.ownAddress),
              isAddress: true,
              isBad: _bad.contains(row.place),
              onChanged: (text) => _typeAddress(row, text),
              stopId: '$stop.address',
              order: order,
            ),
          ),
      ],
    );
  }
}

/// One line of the form's list, called [id] there, with what stands [over] it.
///
/// What stands over a line is in it, and no line of its own: the focus brings a
/// line into view whole, so on a TV, where a caption is no stop, going up to a
/// group's first row shows its caption again.
final class _Line {
  const _Line(this.id, this._draw, {this.over, this.card});

  final String id;
  final Widget? over;

  /// The card it is a part of, with those before and after it that have the
  /// same; null for one that stands alone.
  final String? card;

  final Widget Function(NfRowPlace place, int order) _draw;

  Widget drawn(NfRowPlace place, int order) {
    final line = KeyedSubtree(
      key: const ValueKey<String>('line'),
      child: _draw(place, order),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [?over, line],
    );
  }
}

/// A [_Line] as it is drawn, by which the form finds it again to bring it into
/// view.
class _LineBox extends StatelessWidget {
  const _LineBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Why the script's part is missing, with "Retry" where that can help.
class _Missing extends StatelessWidget {
  const _Missing({
    required this.text,
    required this.isAsking,
    required this.onAgain,
    required this.focusNode,
    required this.stopId,
    required this.order,
  });

  final String text;

  /// Whether it is being asked again: the button turns, and keeps its focus.
  final bool isAsking;

  final VoidCallback? onAgain;
  final FocusNode focusNode;
  final String stopId;
  final int order;

  @override
  Widget build(BuildContext context) {
    final spacing = context.nf.spacing;
    final again = onAgain;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.s12,
      children: [
        MergeSemantics(
          child: Semantics(
            liveRegion: true,
            child: NfInfoNote(text, icon: NfIcons.alert),
          ),
        ),
        if (again != null)
          Padding(
            // Room for the button's focus, which the list would cut.
            padding: EdgeInsetsDirectional.only(
              start: spacing.s8,
              bottom: spacing.s8,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: NfButton(
                label: AppLocalizations.of(context)!.retry,
                icon: NfIcons.refresh,
                busy: isAsking,
                focusNode: focusNode,
                stopId: stopId,
                order: order,
                onPressed: again,
              ),
            ),
          ),
      ],
    );
  }
}

/// "Use the defaults", under the last field.
class _Defaults extends StatelessWidget {
  const _Defaults({
    required this.onPressed,
    required this.stopId,
    required this.order,
  });

  final VoidCallback onPressed;
  final String stopId;
  final int order;

  @override
  Widget build(BuildContext context) {
    final spacing = context.nf.spacing;
    return Padding(
      // Room for the button's focus, which the list would cut.
      padding: EdgeInsetsDirectional.only(
        start: spacing.s8,
        bottom: spacing.s8,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: NfButton(
          label: AppLocalizations.of(context)!.extFormDefaults,
          stopId: stopId,
          order: order,
          onPressed: onPressed,
        ),
      ),
    );
  }
}

/// What is typed in a field. A [TextEditingController] says its text in a dump of
/// the widgets; this one doesn't, for it may be a password.
class _QuietText extends TextEditingController {
  _QuietText(String text) : super(text: text);

  @override
  String toString() => describeIdentity(this);
}

/// Close and Save, with why the last save failed over them.
class _FormActions extends StatelessWidget {
  const _FormActions({
    super.key,
    required this.group,
    required this.notSaved,
    required this.isSaving,
    required this.isEmpty,
    required this.onClose,
    required this.onSave,
    required this.onAnyway,
  });

  final String group;
  final String? notSaved;
  final bool isSaving;

  /// Whether nothing stands over them that could be saved: the focus begins here
  /// then, at Close.
  final bool isEmpty;
  final VoidCallback onClose;
  final VoidCallback onSave;

  /// Saves at the price that [notSaved] says. Save tries again then.
  final VoidCallback? onAnyway;

  String _saveOf(AppLocalizations l10n) =>
      onAnyway == null ? l10n.save : l10n.retry;

  static double _gapOf(NfTokens tokens) => tokens.device == DeviceClass.tv
      ? tokens.spacing.tvControlGap
      : tokens.spacing.s8;

  /// How high they are laid out, [width] wide.
  double heightIn(BuildContext context, double width) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final gap = _gapOf(tokens);
    final widths = [
      NfButton.widthOf(context, l10n.close, style: _close(tokens)),
      if (onAnyway != null)
        NfButton.widthOf(
          context,
          l10n.settingsSaveAnyway,
          style: _close(tokens),
        ),
      NfButton.widthOf(context, _saveOf(l10n), style: _main(tokens)),
    ];
    final gaps = (widths.length - 1) * gap;
    final line = widths.fold(gaps, (line, width) => line + width);
    final button = math.max(tokens.sizes.buttonM, tokens.sizes.touchTarget);
    return (line <= width ? button : widths.length * button + gaps) +
        switch (notSaved) {
          final reason? =>
            _note(reason).heightIn(context, width) + tokens.spacing.s12,
          null => 0,
        };
  }

  static NfButtonStyle _close(NfTokens tokens) =>
      tokens.device == DeviceClass.tv
      ? NfButtonStyle.tonal
      : NfButtonStyle.text;

  static NfButtonStyle _main(NfTokens tokens) => tokens.device == DeviceClass.tv
      ? NfButtonStyle.tonal
      : NfButtonStyle.filled;

  static NfInfoNote _note(String reason) =>
      NfInfoNote(reason, icon: NfIcons.alert);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final gap = _gapOf(tokens);
    final notSaved = this.notSaved;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notSaved != null)
          Padding(
            padding: EdgeInsets.only(bottom: tokens.spacing.s12),
            child: MergeSemantics(
              child: Semantics(liveRegion: true, child: _note(notSaved)),
            ),
          ),
        // Kept as the reason comes and goes over them, with the focus.
        FocusGroup(
          key: const ValueKey<String>('buttons'),
          id: '$group.actions',
          kind: FocusGroupKind.row,
          // ↓ from the last field is on its way to Save, also where the focus
          // stood at Close before: a form opens there while it has no field yet.
          entry: FocusEntry.first,
          entryStopId: isSaving || isEmpty ? '$group.close' : '$group.save',
          child: OverflowBar(
            alignment: isTv ? MainAxisAlignment.start : MainAxisAlignment.end,
            overflowAlignment: isTv
                ? OverflowBarAlignment.start
                : OverflowBarAlignment.end,
            spacing: gap,
            overflowSpacing: gap,
            // By their keys: one that comes between them must not take the focus
            // of the one that was pressed, or the next press would be its.
            children: [
              NfButton(
                key: const ValueKey<String>('close'),
                label: l10n.close,
                style: _close(tokens),
                stopId: '$group.close',
                order: 0,
                onPressed: onClose,
              ),
              if (onAnyway case final onAnyway?)
                NfButton(
                  key: const ValueKey<String>('anyway'),
                  label: l10n.settingsSaveAnyway,
                  style: _close(tokens),
                  stopId: '$group.anyway',
                  order: 1,
                  onPressed: isSaving ? null : onAnyway,
                ),
              NfButton(
                key: const ValueKey<String>('save'),
                label: _saveOf(l10n),
                style: _main(tokens),
                busy: isSaving,
                stopId: '$group.save',
                order: 2,
                onPressed: onSave,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
