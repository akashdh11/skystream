import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAlertAction,
        NfAlertRole,
        NfContext,
        NfForm,
        NfPickerOption,
        NfSlider,
        NfTextField,
        showNfForm,
        showNfPicker;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/domain/remote_message.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The device's volume on a slider.
Future<void> showRemoteVolume(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return showNfForm<void>(
    context,
    title: l10n.volume,
    builder: (_) => const _Volume(),
  );
}

class _Volume extends ConsumerWidget {
  const _Volume();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final volume = ref.watch(remoteSessionProvider.select((now) => now.volume));
    final tokens = context.nf;
    return NfForm(
      fields: [
        Row(
          spacing: tokens.spacing.s16,
          children: [
            Expanded(
              child: NfSlider(
                value: (volume.level ?? 0).clamp(0, volume.most),
                min: 0,
                max: volume.most,
                label: l10n.volume,
                describe: (level) => '$level',
                stopId: 'form.volume',
                onChanged: (level) => ref
                    .read(remoteSessionProvider.notifier)
                    .send(VolumeOrder(level)),
              ),
            ),
            ExcludeSemantics(
              child: Text(
                '${volume.level ?? 0}',
                style: tokens.typography.titleM,
              ),
            ),
          ],
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'close',
          label: l10n.close,
          onPressed: () => NfForm.close(context),
        ),
      ],
    );
  }
}

/// The subtitles of what plays, and none.
Future<void> showRemoteSubtitles(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context)!;
  final session = ref.read(remoteSessionProvider.notifier);
  final tracks = ref.read(remoteSessionProvider).tracks.subtitles;
  final picked = await showNfPicker(
    context,
    title: l10n.subtitles,
    options: [
      NfPickerOption(l10n.off),
      for (final track in tracks) NfPickerOption(track.name),
    ],
    current: tracks.indexWhere((track) => track.isOn) + 1,
  );
  if (picked == null) return;
  session.send(SubtitleOrder(picked == 0 ? null : tracks[picked - 1].id));
}

/// The voices of what plays.
Future<void> showRemoteAudio(BuildContext context, WidgetRef ref) async {
  final session = ref.read(remoteSessionProvider.notifier);
  final tracks = ref.read(remoteSessionProvider).tracks.audio;
  final picked = await showNfPicker(
    context,
    title: AppLocalizations.of(context)!.audio,
    options: [for (final track in tracks) NfPickerOption(track.name)],
    current: tracks.indexWhere((track) => track.isOn),
  );
  if (picked != null) session.send(AudioOrder(tracks[picked].id));
}

/// Types into the field that is open on the device [name], or searches there
/// where none is.
Future<void> showRemoteKeyboard(BuildContext context, String name) {
  final l10n = AppLocalizations.of(context)!;
  return showNfForm<void>(
    context,
    title: l10n.remoteKeyboard,
    builder: (_) => _Keyboard(name),
  );
}

/// What is typed may be a password: it isn't said in a dump of the widgets.
class _Typed extends TextEditingController {
  _Typed({super.text});

  @override
  String toString() => describeIdentity(this);
}

class _Keyboard extends ConsumerStatefulWidget {
  const _Keyboard(this.name);

  final String name;

  @override
  ConsumerState<_Keyboard> createState() => _KeyboardState();
}

class _KeyboardState extends ConsumerState<_Keyboard> {
  late final FieldNews _field = ref.read(remoteSessionProvider).field;
  late final _Typed _text = _Typed(text: _field.text);

  /// What was typed goes out when the fingers rest a moment: a device with a
  /// slow remote control's search asks for each text that it gets.
  Timer? _rests;

  static const _rest = Duration(milliseconds: 120);

  void _edited(String _) {
    _rests?.cancel();
    _rests = Timer(_rest, _send);
  }

  void _send({bool isDone = false}) {
    _rests?.cancel();
    _rests = null;
    ref
        .read(remoteSessionProvider.notifier)
        .send(
          TextOrder(
            _text.text,
            isDone: isDone,
            only: _field.isHidden ? _field.number : null,
          ),
        );
  }

  void _done() {
    _send(isDone: true);
    NfForm.close(context);
  }

  @override
  void dispose() {
    _rests?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // The field on the device has gone, or the focus went from a password's to
    // another one. Where there was none, Search opens for the text there.
    ref.listen(remoteSessionProvider.select((now) => now.field), (was, now) {
      final isAnother = _field.isHidden && now.number != _field.number;
      if ((was?.isOpen ?? false) && (!now.isOpen || isAnother)) {
        NfForm.close(context);
      }
    });
    return NfForm(
      fields: [
        NfTextField(
          controller: _text,
          label: l10n.remoteTypeOn(inOwnDirection(context, widget.name)),
          helper: _field.isHidden ? l10n.remoteTypeHidden : null,
          obscure: _field.isSecret,
          autofocus: true,
          // The keyboard learns no address and no key, and offers no words.
          keyboardType: _field.isHidden ? TextInputType.url : null,
          textInputAction: TextInputAction.done,
          onChanged: _edited,
          onSubmitted: (_) => _done(),
          stopId: 'form.text',
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'done',
          label: l10n.exploreDone,
          role: NfAlertRole.main,
          onPressed: _done,
        ),
      ],
    );
  }
}
