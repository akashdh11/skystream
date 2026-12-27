import 'package:nightfall/nightfall.dart' show NfToast, NfToastKind, NfToasts;
import 'package:sky_data/sky_data.dart' show DataStoreException;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Runs [write], a change of what a person keeps, and gives what it gives, or null
/// when the store refuses it, as on a full disk: then nothing has changed, and a
/// message in [toasts] says [refused].
///
/// It needs no context, so what the person does after they have left the page, as
/// an Undo, has its answer too.
Future<T?> tryWrite<T extends Object>(
  NfToasts toasts,
  Future<T> Function() write, {
  required String refused,
}) async {
  try {
    return await write();
  } on DataStoreException catch (error) {
    talker.warning('Library: a change was refused: $error');
    toasts.show(NfToast(refused, kind: NfToastKind.error));
    return null;
  }
}
