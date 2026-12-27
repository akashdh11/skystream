import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/extensions/form_more.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/extensions/domain/extension_form_layout.dart'
    show siteShownOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// One choice of a [FormChoice]: what it stands for, and what it is called.
@immutable
final class FormOption<T> {
  const FormOption(this.value, this.label, {this.line});

  final T value;
  final String label;

  /// What it does, or null for nothing to say. Shown in the direction it is
  /// read in itself.
  final String? line;

  /// Its value is an extension's, and nobody's to read in a log.
  @override
  String toString() => 'FormOption';
}

/// [text] of an extension's author, each line of it in the direction it is read
/// in: a full stop would stand at the wrong end of it else.
String? authorsWords(BuildContext context, String? text) =>
    text == null ? null : linesInOwnDirection(context, text);

/// A choice of an extension's form: a row that says what holds now, and opens
/// the kit's picker beside itself (plan 6D, §4).
class FormChoice<T> extends StatefulWidget {
  const FormChoice({
    super.key,
    required this.title,
    required this.options,
    required this.current,
    required this.onPicked,
    required this.onOpen,
    this.note,
    this.place = NfRowPlace.only,
    required this.stopId,
    required this.order,
  });

  final String title;

  /// What it offers, the one that holds now among them.
  final List<FormOption<T>> options;

  /// Which of [options] holds now.
  final int current;

  final ValueChanged<T> onPicked;

  /// Called as the picker opens.
  final VoidCallback onOpen;

  /// What the setting does, under the options.
  final String? note;

  final NfRowPlace place;
  final String stopId;
  final int order;

  @override
  State<FormChoice<T>> createState() => _FormChoiceState<T>();
}

class _FormChoiceState<T> extends State<FormChoice<T>> {
  bool _isOpen = false;

  Future<void> _open() async {
    if (_isOpen) return;
    widget.onOpen();
    setState(() => _isOpen = true);
    // A finger that leaves a field for this one has done with its keyboard,
    // which would else come back as the picker goes.
    if (!InputModality.of(context).focusVisible) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    final options = widget.options;
    final picked = await showNfPicker(
      context,
      title: widget.title,
      options: [
        for (final option in options)
          NfPickerOption(
            option.label,
            line: authorsWords(context, option.line),
          ),
      ],
      current: widget.current,
      anchor: _fromTextOf(context),
      note: authorsWords(context, widget.note),
    );
    if (!mounted) return;
    setState(() => _isOpen = false);
    // Of the options that were shown: they may be others by now.
    if (picked != null) widget.onPicked(options[picked].value);
  }

  /// The row's box, from where its text starts: a popover opens there.
  static Rect? _fromTextOf(BuildContext context) {
    final row = context.findRenderObject();
    if (row is! RenderBox || !row.attached || !row.hasSize) return null;
    final box = row.localToGlobal(Offset.zero) & row.size;
    final start = NfRow.textStartOf(context, tiled: false);
    return switch (Directionality.of(context)) {
      TextDirection.ltr => Rect.fromLTRB(
        box.left + start,
        box.top,
        box.right,
        box.bottom,
      ),
      TextDirection.rtl => Rect.fromLTRB(
        box.left,
        box.top,
        box.right - start,
        box.bottom,
      ),
    };
  }

  @override
  Widget build(BuildContext context) => NfRow(
    title: widget.title,
    line: widget.options[widget.current].label,
    onTap: () => unawaited(_open()),
    end: NfRowEnd.chevron,
    open: _isOpen,
    place: widget.place,
    stopId: widget.stopId,
    order: widget.order,
  );
}

/// A field of an extension's form that is typed in: a text, or a website's
/// address. What it holds is taken as it is typed, without corrections or
/// suggestions: a name, a code or an address is no sentence.
///
/// One that [isSecret] is hidden until its eye is pressed, and hidden again
/// once the focus has left it. Its value is never read out while it is hidden.
class FormText extends StatelessWidget {
  const FormText({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.title,
    this.description,
    this.hint,
    this.isSecret = false,
    this.isAddress = false,
    this.isNumber = false,
    this.isBad = false,
    required this.onChanged,
    this.onNext,
    required this.stopId,
    required this.order,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String title;

  /// What the setting does. It stands under the field whole, and stays there
  /// while something is wrong with what was typed.
  final String? description;

  final String? hint;
  final bool isSecret;
  final bool isAddress;
  final bool isNumber;

  /// Whether what it holds is no address, or no number, which it says.
  final bool isBad;

  final ValueChanged<String> onChanged;

  /// Goes on to the field under it, or null where none is.
  final VoidCallback? onNext;

  final String stopId;
  final int order;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final next = onNext;
    final field = NfTextField(
      controller: controller,
      focusNode: focusNode,
      label: title,
      hint: hint,
      error: !isBad
          ? null
          : isNumber
          ? l10n.extFormNoNumber
          : l10n.extFaultNoAddress,
      obscure: isSecret,
      revealLabel: isSecret ? l10n.accountShowPassword : null,
      keyboardType: isAddress
          ? TextInputType.url
          : isNumber
          ? const TextInputType.numberWithOptions(signed: true, decimal: true)
          : TextInputType.visiblePassword,
      textInputAction: next == null
          ? TextInputAction.done
          : TextInputAction.next,
      onChanged: onChanged,
      onSubmitted: next == null ? null : (_) => next(),
      stopId: stopId,
      order: order,
    );
    final description = this.description;
    // The field keeps its place in the tree, whatever comes under it.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        if (description != null)
          Padding(
            padding: EdgeInsets.only(top: tokens.spacing.s8),
            child: Text(
              linesInOwnDirection(context, description),
              style: tokens.typography.label.copyWith(
                fontWeight: FontWeight.w400,
                color: tokens.colors.text2,
              ),
            ),
          ),
      ],
    );
  }
}

/// What stands over the switches of one setting: what it is called and what it
/// does.
class FormSwitchesHead extends StatelessWidget {
  const FormSwitchesHead({super.key, required this.title, this.description});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final description = this.description;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfRowCaption(title),
        if (description != null)
          Padding(
            padding: EdgeInsets.only(bottom: tokens.spacing.s8),
            child: Text(
              linesInOwnDirection(context, description),
              style: tokens.typography.label.copyWith(
                fontWeight: FontWeight.w400,
                color: tokens.colors.text2,
              ),
            ),
          ),
      ],
    );
  }
}

/// The texts of the extension's own that stand over a field, or at the end of the
/// form (6G-R6).
class FormWordsText extends StatelessWidget {
  const FormWordsText(this.words, {super.key});

  final FormWords words;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    if (words.isCaption) {
      return NfRowCaption(linesInOwnDirection(context, words.text));
    }
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spacing.s8),
      child: Text(
        linesInOwnDirection(context, words.text),
        style: tokens.typography.label.copyWith(
          fontWeight: FontWeight.w400,
          color: tokens.colors.text2,
        ),
      ),
    );
  }
}

/// What a person can do about a password that is kept.
enum FormPasswordWay { keep, replace, remove }

/// What is known of a password that is kept, in the place of its field: never
/// what it is (6G-R1). It opens the ways to replace and to remove it.
List<FormOption<FormPasswordWay>> formPasswordOptions(
  AppLocalizations l10n,
  FormPassword password, {
  required bool goes,
}) => [
  FormOption(FormPasswordWay.keep, switch (password) {
    FormPassword.saved => l10n.extFormPassword,
    FormPassword.shut => l10n.extFormPasswordShut,
    FormPassword.lost => l10n.extFormPasswordLost,
  }),
  FormOption(FormPasswordWay.replace, l10n.extFormPasswordReplace),
  FormOption(
    FormPasswordWay.remove,
    goes ? l10n.extFormPasswordGoes : l10n.extFormPasswordRemove,
  ),
];

/// The still row at the end of the form while the extension is asked for the
/// rest of its settings. A screen reader says what is waited for.
class FormStillRow extends StatelessWidget {
  const FormStillRow({super.key});

  @override
  Widget build(BuildContext context) {
    final NfTokens(:colors, :radii, :sizes, :spacing, :device) = context.nf;
    return Semantics(
      container: true,
      liveRegion: true,
      label: AppLocalizations.of(context)!.extFormReading,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface1,
          borderRadius: BorderRadius.all(
            Radius.circular(
              device == DeviceClass.tv ? radii.tvRowTile : radii.group,
            ),
          ),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sizes.row),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.s16,
              vertical: spacing.s12,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: spacing.s12,
              children: const [
                NfSkeleton.text(width: 140),
                NfSkeleton.text(width: 200, caption: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The choices of the website address (6D-R6): the extension's [own], each it
/// [listed], [current] when it is neither, and one to type.
///
/// An address goes from left to right on every page, and says its site alone
/// ([siteShownOf]).
List<FormOption<FormAddressChoice>> formAddressOptions(
  BuildContext context, {
  required String own,
  required List<({String name, String url})> listed,
  required String? current,
}) {
  final l10n = AppLocalizations.of(context)!;
  String shown(String url) => inOwnDirection(context, siteShownOf(url));
  final isListed =
      current == null || listed.any((address) => address.url == current);
  return [
    FormOption(
      const FormAddressStored(null),
      l10n.extFormAddressOwn,
      line: own.isEmpty ? null : siteShownOf(own),
    ),
    for (final (:name, :url) in listed)
      FormOption(
        FormAddressStored(url),
        name == url ? shown(url) : inOwnDirection(context, name),
        line: name == url ? null : siteShownOf(url),
      ),
    if (!isListed) FormOption(FormAddressStored(current), shown(current)),
    FormOption(const FormAddressTyped(), l10n.extFormAddressOther),
  ];
}

/// What a person can choose for the website address.
@immutable
sealed class FormAddressChoice {
  const FormAddressChoice();
}

/// The address [url], null for the extension's own.
final class FormAddressStored extends FormAddressChoice {
  const FormAddressStored(this.url);

  final String? url;

  @override
  bool operator ==(Object other) =>
      other is FormAddressStored && other.url == url;

  @override
  int get hashCode => Object.hash(FormAddressStored, url);
}

/// One they type.
final class FormAddressTyped extends FormAddressChoice {
  const FormAddressTyped();
}
