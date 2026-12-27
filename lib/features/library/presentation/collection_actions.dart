/// What a person does with a whole collection (batch 1, part 12): makes one, names it
/// anew, deletes it.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAlert,
        NfAlertAction,
        NfAlertRole,
        NfIcons,
        NfMenuAction,
        NfToasts,
        showNfAlert;
import 'package:sky_data/sky_data.dart' show TitleCollection;
import 'package:skystream/common/browse/card_actions.dart' show showCardActions;
import 'package:skystream/common/browse/collection_sheet.dart'
    show showCollectionNameForm;
import 'package:skystream/common/data/data_providers.dart'
    show collectionStoreProvider;
import 'package:skystream/common/data/try_write.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/library/presentation/library_write.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

enum _CollectionAction { rename, changeOrder, delete }

/// Asks for a name, makes a collection of it and opens its page, which says how
/// titles come into it.
Future<void> makeCollection(BuildContext context, WidgetRef ref) async {
  final store = ref.read(collectionStoreProvider);
  final navigator = ref.read(appNavigatorProvider);
  final toasts = NfToasts.of(context);
  final refused = AppLocalizations.of(context)!.settingsNotSavedUndone;
  final name = await showCollectionNameForm(context);
  if (name == null) return;
  final id = await tryWrite(toasts, () => store.make(name), refused: refused);
  if (id == null) return;
  // The lists hear of it a moment after the write, and a page that opens before
  // them would take the collection for one that has gone.
  await store
      .watchAll()
      .handleError((Object _) {})
      .any((all) => all.any((one) => one.id == id));
  await navigator.openCollection(id);
}

/// Opens the menu of [collection] at [at], or under what has focus, and does what is
/// picked. [onChangeOrder] is null where its titles aren't shown.
Future<void> showCollectionMenu(
  BuildContext context,
  WidgetRef ref,
  TitleCollection collection, {
  Offset? at,
  VoidCallback? onChangeOrder,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final picked = await showCardActions(
    context,
    title: collection.name,
    subtitle: l10n.collectionTitles(collection.count),
    at: at,
    actions: [
      NfMenuAction(
        label: l10n.collectionRename,
        value: _CollectionAction.rename,
        icon: NfIcons.textSize,
      ),
      if (onChangeOrder != null)
        NfMenuAction(
          label: l10n.collectionChangeOrder,
          value: _CollectionAction.changeOrder,
          icon: NfIcons.sort,
        ),
      NfMenuAction(
        label: l10n.delete,
        value: _CollectionAction.delete,
        icon: NfIcons.trash,
        danger: true,
      ),
    ],
  );
  if (!context.mounted) return;
  switch (picked) {
    case _CollectionAction.rename:
      await _rename(context, ref, collection);
    case _CollectionAction.changeOrder:
      onChangeOrder?.call();
    case _CollectionAction.delete:
      await _delete(context, ref, collection);
    case null:
      break;
  }
}

Future<void> _rename(
  BuildContext context,
  WidgetRef ref,
  TitleCollection collection,
) async {
  final store = ref.read(collectionStoreProvider);
  final toasts = NfToasts.of(context);
  final refused = AppLocalizations.of(context)!.settingsNotSavedUndone;
  final name = await showCollectionNameForm(context, name: collection.name);
  if (name == null || name == collection.name) return;
  await tryWrite(
    toasts,
    () => store.rename(collection.id, name).then((_) => true),
    refused: refused,
  );
}

Future<void> _delete(
  BuildContext context,
  WidgetRef ref,
  TitleCollection collection,
) async {
  final store = ref.read(collectionStoreProvider);
  final sure = await showNfAlert<bool>(
    context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return NfAlert(
        title: l10n.collectionDeleteAsk(
          inOwnDirection(context, collection.name),
        ),
        body: l10n.collectionDeleteKeeps,
        actions: [
          NfAlertAction(
            id: 'cancel',
            label: l10n.cancel,
            onPressed: () => NfAlert.close(context),
          ),
          NfAlertAction(
            id: 'delete',
            label: l10n.delete,
            role: NfAlertRole.danger,
            onPressed: () => NfAlert.close(context, true),
          ),
        ],
      );
    },
  );
  if (!(sure ?? false) || !context.mounted) return;
  await tryRemoval(
    context,
    () => store.remove(collection.id).then((_) => true),
  );
}
