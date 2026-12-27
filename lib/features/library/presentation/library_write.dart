import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfToasts;
import 'package:skystream/common/data/try_write.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Runs [remove] and gives what it gives, or null when the store refuses it, as
/// on a full disk: then nothing was removed, and a message says so.
Future<T?> tryRemoval<T extends Object>(
  BuildContext context,
  Future<T> Function() remove,
) => tryWrite(
  NfToasts.of(context),
  remove,
  refused: AppLocalizations.of(context)!.libraryRemoveFailed,
);
