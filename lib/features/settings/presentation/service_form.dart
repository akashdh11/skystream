import 'dart:async' show Completer, unawaited;
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        InputModality,
        NfAlertAction,
        NfAlertRole,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfForm,
        NfIcons,
        NfInfoNote,
        NfTextField,
        RevealPolicy,
        ScrollReveal,
        showNfForm;
import 'package:skystream/common/accounts/service_answer_text.dart';
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/common/links/open_link.dart' show openLink;
import 'package:skystream/common/net/net_providers.dart'
    show dohSettingsProvider;
import 'package:skystream/common/settings/settings.dart' show SettingsText;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What was typed into a [ServiceForm]'s fields, by their ids, as
/// [ServiceField] cleans it.
typedef ServiceEntries = Map<String, String>;

/// What became of a form's entries: what a save would keep of them, or null
/// when they give nothing to keep, and what the service said, or null when there
/// was nothing to ask it.
typedef ServiceAnswer<T extends Object> = ({T? keep, ServiceCheck? check});

/// What a form closes with: what to keep, and whether the service takes it.
typedef ServiceFormResult<T extends Object> = ({T value, bool taken});

/// Opens [form] under the [service]'s name. It completes with null when it is
/// left.
Future<ServiceFormResult<T>?> showServiceForm<T extends Object>(
  BuildContext context, {
  required ServiceForm<T> form,
}) => showNfForm<ServiceFormResult<T>>(
  context,
  title: form.service,
  builder: (_) => form,
);

/// What a field of a [ServiceForm] holds: how it is typed and cleaned.
enum ServiceFieldKind {
  /// A key. One that is typed or pasted stands in the open, to be held against the
  /// page it is copied from; one that was saved is hidden when the form opens, with
  /// an eye to show it. Blanks, line breaks and characters without a width that
  /// came along go.
  key,

  /// A name. Blanks round it go.
  name,

  /// An e-mail address. Blanks round it go.
  email,

  /// A password: hidden, with an eye to show it, and left as it was typed.
  password,
}

/// One field of a [ServiceForm].
@immutable
final class ServiceField {
  /// The field [id], called [label], holding [value] at first.
  const ServiceField(
    this.id,
    this.kind, {
    required this.label,
    this.value = '',
    this.refusal,
    this.over,
  });

  /// Its name among the form's fields, and the last part of its focus stop.
  final String id;

  /// What it holds.
  final ServiceFieldKind kind;

  /// What it is called.
  final SettingsText label;

  /// What is in it at first.
  final String value;

  /// The no of the service that is about this field, and stands under it.
  final ServiceRefusal? refusal;

  /// What stands over it and those after it, as "Or sign in", or null.
  final SettingsText? over;

  /// Whether what stands in it is hidden until its eye is pressed.
  bool get _isHidden => switch (kind) {
    ServiceFieldKind.password => true,
    ServiceFieldKind.key => value.isNotEmpty,
    ServiceFieldKind.name || ServiceFieldKind.email => false,
  };

  String _clean(String typed) => switch (kind) {
    ServiceFieldKind.key => typed.replaceAll(_blanks, ''),
    ServiceFieldKind.name || ServiceFieldKind.email => typed.trim(),
    ServiceFieldKind.password => typed,
  };

  /// White space, and the marks without a width that a copied text may bring.
  static final RegExp _blanks = RegExp('[\\s\u200B-\u200F\u2060\uFEFF]');
}

/// A field that holds the wrong thing, and what to do about it.
typedef ServiceFault = ({String field, SettingsText text});

/// A form for a key or a sign-in at a service, which is tried before it is kept
/// (plan 6E, Ruling 6E-R9).
///
/// **Save asks the service once,** for `kServiceCheckLimit` at most. If it takes
/// what was typed, the form closes with it. A clear no stands under the field it
/// is about, and nothing is kept. Anything else, no answer or one that can't be
/// read, is said over the buttons, and "Save anyway" keeps what was just tried.
/// Either is brought into sight, and somebody with keys is taken to the field
/// that has to change.
///
/// Leaving the form, or changing a field, stops the question. What was typed
/// stays, whatever the service says. Enter goes on to the next field, and saves
/// from the last.
///
/// Nothing that is typed is ever said or logged: the sentences name the
/// service.
class ServiceForm<T extends Object> extends ConsumerStatefulWidget {
  /// A form for [service].
  const ServiceForm({
    super.key,
    required this.service,
    required this.help,
    required this.fields,
    required this.link,
    required this.linkLabel,
    this.faultIn,
    required this.ask,
  });

  /// The service's name, which is the same in every language.
  final String service;

  /// What to fill in, and what for.
  final SettingsText help;

  /// Its fields, top to bottom.
  final List<ServiceField> fields;

  /// Where the service hands out a key or an account.
  final Uri link;

  /// What the button that leads there is called.
  final SettingsText linkLabel;

  /// What is wrong with the entries before anybody is asked, or null when
  /// nothing is.
  final ServiceFault? Function(ServiceEntries entries)? faultIn;

  /// Asks the service about the entries, unless they need no asking. It ends
  /// soon after its `stopped` completes, and never fails.
  final Future<ServiceAnswer<T>> Function(
    ServiceEntries entries,
    Future<void> stopped,
  )
  ask;

  @override
  ConsumerState<ServiceForm<T>> createState() => _ServiceFormState<T>();
}

class _ServiceFormState<T extends Object>
    extends ConsumerState<ServiceForm<T>> {
  /// What stands in each field, by its id.
  final Map<String, TextEditingController> _texts = {};

  late final List<FocusNode> _nodes = [
    for (final field in widget.fields)
      FocusNode(debugLabel: 'ServiceForm ${field.id}'),
  ];

  /// Where the fields stand, each with what is said under it, and where the
  /// sentence over the buttons does.
  late final List<GlobalKey> _places = [
    for (final _ in widget.fields) GlobalKey(),
  ];
  final GlobalKey _notePlace = GlobalKey();

  /// Ends the question that is on its way, while one is.
  Completer<void>? _asking;

  /// What is wrong with a field as it stands.
  ServiceFault? _fault;

  /// Why nobody knows whether the service takes it, or a no that is about none
  /// of the fields.
  SettingsText? _note;

  /// What was tried and is not known to be wrong, until a field changes.
  T? _untold;

  @override
  void initState() {
    super.initState();
    for (final field in widget.fields) {
      _texts[field.id] = TextEditingController(text: field.value);
    }
  }

  @override
  void dispose() {
    _stop();
    for (final text in _texts.values) {
      text.dispose();
    }
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _stop() {
    final asking = _asking;
    if (asking != null && !asking.isCompleted) asking.complete();
  }

  void _clear() {
    _asking = null;
    _fault = null;
    _note = null;
    _untold = null;
  }

  void _edited(String _) {
    if (_asking == null && _fault == null && _note == null) return;
    _stop();
    setState(_clear);
  }

  Future<void> _save() async {
    if (_asking != null) return;
    final asker = FocusManager.instance.primaryFocus;
    final entries = {
      for (final field in widget.fields)
        field.id: field._clean(_texts[field.id]!.text),
    };
    final fault = widget.faultIn?.call(entries);
    if (fault != null) {
      setState(() {
        _clear();
        _fault = fault;
      });
      return _showSaid(asker);
    }
    final asking = Completer<void>();
    setState(() {
      _clear();
      _asking = asking;
    });
    final (:keep, :check) = await widget.ask(entries, asking.future);
    if (asking.isCompleted || !mounted) return;
    asking.complete();
    if (keep != null && (check == null || check is ServiceAccepted)) {
      final result = (value: keep, taken: check != null);
      return NfForm.close(context, result);
    }
    setState(() {
      _clear();
      _tell(check, keep);
    });
    _showSaid(asker);
  }

  /// Brings what was just said into sight, once it is laid out.
  ///
  /// The form can be longer than its window. On a phone on its side Save lies
  /// far below the field that a no is about, and on a TV a sentence over the
  /// buttons pushes them, and the focus, over the edge.
  ///
  /// The field gets the focus only from [asker], which had it when Save was
  /// pressed. Whoever has moved on since, to Cancel or to the panel with the
  /// link, stays there.
  void _showSaid(
    FocusNode? asker,
  ) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    if (_fault case final fault?) {
      final index = widget.fields.indexWhere(
        (field) => field.id == fault.field,
      );
      if (InputModality.of(context).focusVisible &&
          FocusManager.instance.primaryFocus == asker) {
        _nodes[index].requestFocus();
      }
      if (_places[index].currentContext case final place?) {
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

  /// Takes down what the service said: under the field it is about, or over the
  /// buttons.
  void _tell(ServiceCheck? check, T? tried) {
    if (check case ServiceRefused(:final why)) {
      final text = _no(why);
      final field = widget.fields
          .where((field) => field.refusal == why)
          .firstOrNull;
      if (field == null) {
        _note = text;
      } else {
        _fault = (field: field.id, text: text);
      }
      return;
    }
    _untold = tried;
    _note = _unknown(
      check is ServiceNotChecked
          ? check
          : const ServiceNotChecked(ServiceSilence.unreadable),
    );
  }

  SettingsText _no(ServiceRefusal why) {
    final service = widget.service;
    return (l10n) => switch (why) {
      ServiceRefusal.key => l10n.accountKeyUnknown(service),
      ServiceRefusal.signIn => l10n.accountSignInRefused(service),
      ServiceRefusal.noKey => l10n.accountWithoutKey(service),
    };
  }

  SettingsText _unknown(ServiceNotChecked check) {
    final service = widget.service;
    // The other way past a network that answers in the service's place, unless
    // it is taken already.
    final dns = !ref.read(dohSettingsProvider).enabled;
    return (l10n) => serviceSilentText(l10n, service, check, dns: dns);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final untold = _untold;
    return NfForm(
      help: widget.help(l10n),
      fields: [
        for (final (index, field) in widget.fields.indexed) ...[
          if (field.over case final over?) _Over(over(l10n)),
          KeyedSubtree(key: _places[index], child: _field(l10n, index, field)),
        ],
        _Link(label: widget.linkLabel(l10n), address: widget.link),
        if (_note case final note?)
          // Said as it comes: nothing else tells that the asking is over.
          // Merged, since what says nothing itself isn't read out.
          MergeSemantics(
            key: _notePlace,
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
        if (untold != null)
          NfAlertAction(
            id: 'anyway',
            label: l10n.settingsSaveAnyway,
            onPressed: () =>
                NfForm.close(context, (value: untold, taken: false)),
          ),
        NfAlertAction(
          id: 'save',
          label: _note == null ? l10n.save : l10n.retry,
          role: NfAlertRole.main,
          busy: _asking != null,
          onPressed: () => unawaited(_save()),
        ),
      ],
    );
  }

  Widget _field(AppLocalizations l10n, int index, ServiceField field) {
    final last = index == widget.fields.length - 1;
    final fault = _fault;
    return NfTextField(
      key: ValueKey(field.id),
      controller: _texts[field.id]!,
      focusNode: _nodes[index],
      label: field.label(l10n),
      error: fault?.field == field.id ? fault?.text(l10n) : null,
      obscure: field._isHidden,
      revealLabel: field.kind == ServiceFieldKind.password
          ? l10n.accountShowPassword
          : l10n.debridShowCode,
      autofocus: index == 0,
      // Each kind is taken as typed: no corrections, no suggestions.
      keyboardType: field.kind == ServiceFieldKind.email
          ? TextInputType.emailAddress
          : TextInputType.visiblePassword,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      onChanged: _edited,
      // Past its eye, which would be next.
      onSubmitted: (_) =>
          last ? unawaited(_save()) : _nodes[index + 1].requestFocus(),
      stopId: 'form.${field.id}',
    );
  }
}

/// What stands over a second way to fill in the form.
class _Over extends StatelessWidget {
  const _Over(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Text(
      text,
      style: tokens.typography.body.copyWith(color: tokens.colors.text2),
    );
  }
}

/// Leads to where the service hands out what the form asks for.
class _Link extends StatelessWidget {
  const _Link({required this.label, required this.address});

  final String label;
  final Uri address;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: NfButton(
      label: label,
      icon: NfIcons.external,
      style: context.nf.device == DeviceClass.tv
          ? NfButtonStyle.tonal
          : NfButtonStyle.text,
      stopId: 'form.link',
      onPressed: () => unawaited(openLink(context, address)),
    ),
  );
}
