import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show AppSecrets;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        ExtensionPasswordUnread,
        MainBridge,
        SkyStreamForm,
        SkyStreamFormEdits,
        SkyStreamFormValues,
        SkyStreamRuntime;
import 'package:skystream/common/data/data_providers.dart'
    show
        extensionDataStoreProvider,
        extensionPluginStoreProvider,
        secureStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/form_more.dart';
import 'package:skystream/common/extensions/nuvio_form.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;

part 'extension_form.g.dart';

/// The form of one extension's own settings (6D-R2): what it can be set to, and
/// what it was set to as the form opened.
///
/// A SkyStream extension's and a Nuvio scraper's are the same form. What only
/// the second one's format has stands in [more].
@immutable
final class ExtensionForm {
  const ExtensionForm({
    required this.id,
    required this.form,
    required this.values,
    required this.asksScript,
    this.isOff = false,
    this.isLeftAlone = false,
    this.more,
  });

  final ExtensionId id;

  /// What can be set. While [SkyStreamForm.complete] is false and it has no
  /// fault, the script's part is still to come, where [asksScript].
  final SkyStreamForm form;

  /// What was stored as the form opened, for all of the form's life: a value
  /// the extension writes meanwhile moves nothing under a finger, and stays
  /// where the person changed nothing.
  final SkyStreamFormValues values;

  /// Whether the extension runs, so that its script is asked. One that is off,
  /// and every one in a safe start, isn't: its form has the manifest's part
  /// alone, and a save of it is taken up when it runs again.
  final bool asksScript;

  /// Whether it isn't asked because the person switched it off. One that is on
  /// may not run either: its files are gone, or the app is still starting.
  final bool isOff;

  /// Whether its script failed, and it is left alone until the app starts again,
  /// for having hung twice: asking it once more can't help.
  final bool isLeftAlone;

  /// What the form has beyond [form], for a source that has such; null for none.
  ///
  /// A save of a form with this part writes all that the form shows, changed or
  /// not (6G-R6).
  final FormMore? more;

  /// The values are left out: they hold passwords.
  @override
  String toString() =>
      'ExtensionForm(${id.label}, $form, '
      '${asksScript ? 'its script is asked' : 'its script is not asked'})';
}

/// The settings form of the extension [id], from its opening to its close: the
/// manifest's part at once, then the whole, once the script has answered
/// ([SkyStreamRuntime.formOf]; a Nuvio scraper's is [nuvioFormOf]). It reads
/// again what is stored only after a save of it, and when it is opened again.
/// "Try again" is an invalidation of it: what a person has typed is the page's.
///
/// Its values wait for no script. An error is the database's, whose text holds
/// no value.
@riverpod
Stream<ExtensionForm> extensionForm(Ref ref, ExtensionId id) async* {
  final scope = CallScope();
  ref.onDispose(scope.cancel);
  if (id.system == ExtensionSystem.nuvio) {
    yield* _nuvioForm(ref, id, scope);
    return;
  }
  final plugins = ref.read(extensionPluginStoreProvider);
  final data = ref.read(extensionDataStoreProvider);
  final runtime = _runtimeOf(ref);
  final hands = data.handsOf(id.id);
  final row = await plugins.get(id);
  final values = SkyStreamFormValues(
    hands: hands,
    preferences: MainBridge.preferencesIn(id.id, await data.valuesOf(id.id)),
    address: switch (row?.customBaseUrl) {
      '' => null,
      final address => address,
    },
  );
  if (runtime == null || !runtime.isRegistered(id.id)) {
    yield ExtensionForm(
      id: id,
      form: SkyStreamForm.ofDetails(await plugins.details(id)),
      values: values,
      asksScript: false,
      isOff: row?.enabled == false,
    );
    return;
  }
  yield* runtime
      .formOf(id.id, scope: scope)
      .map(
        (form) => ExtensionForm(
          id: id,
          form: form,
          values: values,
          asksScript: true,
          isLeftAlone:
              form.fault != null &&
              runtime.isRegistered(id.id) &&
              !runtime.canLoadAgain(id.id),
        ),
      );
}

/// A Nuvio scraper's form. In a start that leaves extensions out no runtime is
/// made for it, and there is nothing in it.
Stream<ExtensionForm> _nuvioForm(
  Ref ref,
  ExtensionId id,
  CallScope scope,
) async* {
  if (ref.read(safeStartDecisionProvider).skipExtensions) {
    yield ExtensionForm(
      id: id,
      form: const SkyStreamForm(version: 0),
      values: const SkyStreamFormValues(preferences: {}),
      asksScript: false,
      more: const FormMore(),
    );
    return;
  }
  final secrets = ref.read(secureStoreProvider);
  yield* nuvioFormOf(
    id,
    runtime: ref.read(nuvioRuntimeProvider),
    scope: scope,
    isInTheOpen: () => secrets is AppSecrets && secrets.unprotected,
  ).map(
    (part) => ExtensionForm(
      id: id,
      form: part.form,
      values: part.values,
      asksScript: true,
      isLeftAlone:
          part.form.fault != null && ref.read(jsPoolProvider).isRefused(id),
      more: part.more,
    ),
  );
}

/// A save that wrote nothing: the device's protected storage doesn't answer, and
/// a password can't be kept without it.
///
/// [anyway] saves all the same, with a new key, at the price of the other
/// passwords that were kept with the old one.
final class FormKeyShut implements Exception {
  const FormKeyShut({required this.anyway});

  final SaveExtensionForm anyway;

  @override
  String toString() => 'FormKeyShut';
}

/// Saves what a person changed in an extension's form ([saveExtensionForm]).
typedef SaveExtensionForm = Future<bool> Function(
  ExtensionForm opened,
  SkyStreamFormEdits edits,
);

/// Saves the edits to a form that was opened (6D-R3), all or nothing, and has
/// the extension take them up at once, once. It gives whether there was
/// anything to save.
///
/// - **Only what the person changed** is written, against what the form showed
///   ([SkyStreamFormValues.changesOf]). An address that can't be one throws a
///   [FormatException], which doesn't quote it, and writes nothing.
/// - **All or nothing:** the values and the website address go in one
///   transaction. One that fails throws the database's error, which holds no
///   value, and the extension runs on as it was.
/// - **Its registration counts one up,** by which Home asks it again: through
///   the join, which registers it anew when its stored address has moved, else
///   through [SkyStreamRuntime.preferencesChanged]. Never both, or Home would
///   ask twice.
/// - **One whose code comes from another address by now** (plan 6C, 6C-13), as
///   after an update from a mirror while the form was open, is not written: it
///   throws a [StateError]. What the person typed was for the old one.
/// - **One that isn't registered** is only written.
/// - **A form of it that is still open** is read anew.
///
/// **A Nuvio scraper's** is saved as [nuvioSaveOf] says, in one write of its row,
/// and its next run sees it. Where the device's protected storage is what
/// refuses, it throws [FormKeyShut].
@Riverpod(keepAlive: true)
SaveExtensionForm saveExtensionForm(Ref ref) => (opened, edits) async {
  final id = opened.id;
  if (id.system == ExtensionSystem.nuvio) {
    return _saveNuvioForm(ref, opened, edits);
  }
  final save = opened.values.changesOf(opened.form, edits);
  if (save.isEmpty) return false;
  final runtime = _runtimeOf(ref);
  // As it runs now: the join may still be behind an earlier save.
  final running = runtime?.addressOf(id.id);
  final moved = await ref
      .read(extensionDataStoreProvider)
      .saveForm(
        id,
        save.values,
        address: save.address,
        hands: opened.values.hands,
      );
  final joins = moved && save.address?.url != running;
  if (!joins) runtime?.preferencesChanged(id.id);
  if (ref.mounted) ref.invalidate(extensionFormProvider(id));
  return true;
};

Future<bool> _saveNuvioForm(
  Ref ref,
  ExtensionForm opened,
  SkyStreamFormEdits edits, {
  bool anyway = false,
}) async {
  final (:values, :remove, :form) = nuvioSaveOf(
    opened.form,
    opened.more!,
    edits,
  );
  try {
    await ref
        .read(nuvioRuntimeProvider)
        .saveSettings(
          opened.id,
          values,
          remove: remove,
          form: form,
          anyway: anyway,
        );
  } on ExtensionPasswordUnread {
    throw FormKeyShut(
      anyway: (opened, edits) =>
          _saveNuvioForm(ref, opened, edits, anyway: true),
    );
  }
  if (ref.mounted) ref.invalidate(extensionFormProvider(opened.id));
  return true;
}

/// The runtime, or null in a start that leaves extensions out.
SkyStreamRuntime? _runtimeOf(Ref ref) =>
    ref.read(safeStartDecisionProvider).skipExtensions
    ? null
    : ref.read(skyStreamRuntimeProvider);
