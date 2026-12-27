import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfTextField;
import 'package:skystream/features/party/application/party_me.dart';
import 'package:skystream/features/party/domain/party_room.dart'
    show PartyPerson;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The way to begin a party, on a title's page and in the player: what it is, the
/// name that the others will see, and the button.
///
/// The name stands in its field however well this device knows it. A profile's was
/// given for the family's own list, and a party can be with people from outside:
/// nobody's goes out before they have seen which one.
///
/// On a TV the button stands above the field, as the lobby's does above the people:
/// OK begins it, and no keyboard opens unasked.
class PartyStart extends ConsumerStatefulWidget {
  const PartyStart({super.key, required this.onStart, this.asksAtOnce = false});

  final ValueChanged<PartyPerson> onStart;

  /// Whether the keyboard comes up by itself where no name is known.
  final bool asksAtOnce;

  @override
  ConsumerState<PartyStart> createState() => _PartyStartState();
}

class _PartyStartState extends ConsumerState<PartyStart> {
  late final _name = TextEditingController(
    text: ref.read(partyMeProvider)?.name,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _start() =>
      widget.onStart(ref.read(partyMeProvider.notifier).take(_name.text));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final start = NfButton(
      label: l10n.partyStart,
      style: isTv ? NfButtonStyle.tonal : NfButtonStyle.filled,
      size: NfButtonSize.l,
      stopId: 'party-start',
      onPressed: _start,
    );
    // Apart from the words above and the button below: a screen reader would have
    // them all as one field, and on a Mac nothing in a field is found.
    final name = Semantics(
      container: true,
      child: PartyNameField(
        controller: _name,
        autofocus: widget.asksAtOnce && !isTv && _name.text.isEmpty,
        onSubmitted: _start,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.spacing.s16,
      children: [
        Text(
          l10n.partyAbout,
          style: tokens.typography.body.copyWith(color: tokens.colors.text2),
        ),
        if (isTv) ...[
          // It grows with the focus: at the panel's whole width it would touch its
          // edges.
          Align(alignment: AlignmentDirectional.centerStart, child: start),
          name,
        ] else ...[
          name,
          start,
        ],
      ],
    );
  }
}

/// "Your name". Left empty, it is "Guest".
///
/// A profile that gets another name meanwhile, here or on another device, has it
/// in the field as well, unless something else was typed there.
class PartyNameField extends ConsumerWidget {
  const PartyNameField({
    super.key,
    required this.controller,
    required this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final VoidCallback onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(partyMeProvider, (was, now) {
      if (controller.text != (was?.name ?? '')) return;
      controller.text = now?.name ?? '';
    });
    final l10n = AppLocalizations.of(context)!;
    return NfTextField(
      controller: controller,
      label: l10n.partyName,
      hint: l10n.partyGuest,
      autofocus: autofocus,
      keyboardType: TextInputType.name,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => onSubmitted(),
      stopId: 'party-name',
    );
  }
}
