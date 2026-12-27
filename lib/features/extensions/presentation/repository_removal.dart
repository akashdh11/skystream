import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show confirmNf;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogError, CatalogRemoval, CatalogRemovalChanged, ShelfRepository;
import 'package:skystream/common/extensions/extension_shelves.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/left_settings.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How [removeRepositoryAsking] ended.
typedef RepositoryRemoval = ({
  bool isGone,
  CatalogError? error,
  LeftSettings? left,
});

/// Asks whether the repository with the token [repository], called [name], may
/// go, and removes it. Answers whether it is gone, what went wrong, and what the
/// extensions left that went with it.
///
/// **The question says what will happen,** by the numbers of the very rule that
/// removes (6C-R15, `ExtensionCatalog.planRemoval`). It opens at once, says the
/// numbers a moment later, and others when something changes while it is open.
/// The removal is told what was said, and does that or nothing: when it would do
/// something else by then, the question comes back with that.
///
/// It stands [over] the app and reads from [container], for the page it was
/// pressed on may go meanwhile: a tablet that is turned builds another.
Future<RepositoryRemoval> removeRepositoryAsking(
  BuildContext over,
  ProviderContainer container, {
  required HubSystem hub,
  required String repository,
  required String name,
}) async {
  final l10n = AppLocalizations.of(over)!;
  final texts = HubTexts.of(l10n, hub);
  final controller = container.read(hubControllerProvider(hub).notifier);
  final shelf = extensionShelfProvider(hub.system);
  final says = ValueNotifier(texts.removalAtOnce);
  CatalogRemoval? said;
  var isAgain = false;
  var isOver = false;
  var isReading = false;
  // Whether something changed while the plan was read.
  var isBehind = false;
  // How often it was said what will happen.
  var times = 0;

  void say(CatalogRemoval plan) {
    String? nameOf(String url) {
      for (final one
          in container.read(shelf).value?.repositories ??
              const <ShelfRepository>[]) {
        if (one.url == url) return HubName.of(one).shown;
      }
      return null;
    }

    final on = container
        .read(shelf)
        .value
        ?.installed
        .where((one) => one.repository == repository)
        .length;
    said = plan;
    times++;
    says.value = [
      if (isAgain) l10n.extRemoveRepoChanged,
      texts.removal(plan, nameOf: nameOf, on: on),
    ].join(' ');
  }

  // One plan at a time, however often the shelf changes while a check runs, and
  // one more after it when it did: so the numbers come meanwhile, and the last
  // are of the shelf as it is.
  Future<void> read() async {
    isBehind = true;
    if (isReading) return;
    isReading = true;
    while (isBehind) {
      isBehind = false;
      final before = times;
      CatalogRemoval? plan;
      try {
        plan = await controller.planRemoval(repository);
      } on Object {
        // Nothing more is said, and the removal finds out for itself.
      }
      if (isOver) return;
      // What the removal itself has said since is newer.
      if (plan != null && times == before) say(plan);
    }
    isReading = false;
  }

  // What changes a number changes the shelf. And the hub, which removes, stays
  // for as long as it is asked, though its page went meanwhile.
  final changes = container.listen(shelf, (_, _) => unawaited(read()));
  final stays = container.listen(hubControllerProvider(hub), (_, _) {});
  try {
    unawaited(read());
    while (true) {
      if (!over.mounted) return (isGone: false, error: null, left: null);
      final agrees = await confirmNf(
        over,
        title: l10n.removeRepoConfirm(texts.named(name)),
        bodyNow: says,
        confirmLabel: l10n.cloudStreamRemove,
        danger: true,
      );
      if (!agrees) return (isGone: false, error: null, left: null);
      try {
        final (:error, :left) = await controller.removeRepository(
          repository,
          planned: said ?? CatalogRemoval(),
        );
        return (isGone: error == null, error: error, left: left);
      } on CatalogRemovalChanged catch (changed) {
        // Pressed before the numbers came, it is no change: they are news.
        isAgain = said != null;
        say(changed.now);
      }
    }
  } finally {
    isOver = true;
    changes.close();
    stays.close();
    says.dispose();
  }
}
