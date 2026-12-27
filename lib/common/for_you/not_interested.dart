/// "Not interested" on a card of "For you", and its Undo (batch 2, part E).
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfToast, NfToastAction, NfToastKind, NfToasts;
import 'package:sky_core/sky_core.dart' show TmdbTitle;
import 'package:skystream/common/for_you/for_you.dart' show forYouProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Leaves [title] out of "For you" from now on, and says so through [host], the
/// screen its card is on. [onGone] is called once it is out, and [onBack] once it
/// is taken back.
///
/// Where the device refuses to keep that, as on a full disk, it holds until the
/// app closes, as any setting does, and the message says so. A TV's message has no
/// button, so there it can't be taken back.
Future<void> notInterestedIn(
  BuildContext host,
  WidgetRef ref,
  TmdbTitle title, {
  void Function()? onGone,
  void Function()? onBack,
}) async {
  final l10n = AppLocalizations.of(host)!;
  final toasts = NfToasts.of(host);
  final isTv = host.nf.device == DeviceClass.tv;
  final forYou = ref.read(forYouProvider.notifier);
  Future<bool> kept(Future<void> write) async {
    try {
      await write;
      return true;
    } on Object catch (error) {
      talker.warning('For you: a change was not kept (${error.runtimeType})');
      toasts.show(NfToast(l10n.settingsNotSaved, kind: NfToastKind.error));
      return false;
    }
  }

  final isKept = await kept(forYou.notInterested(title));
  onGone?.call();
  if (!isKept) return;
  Future<void> undo() async {
    await kept(forYou.interestedAgain(title));
    onBack?.call();
  }

  toasts.show(
    NfToast(
      l10n.collectionTakenOut(l10n.forYou),
      action: isTv
          ? null
          : NfToastAction(
              label: l10n.libraryUndo,
              onPressed: () => unawaited(undo()),
            ),
    ),
  );
}
