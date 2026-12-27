import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfAlertAction, NfAlertRole, NfContext, showNfAlert;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show namesGithubProxy;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/fault_text.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a person is told of a repository of [hub] that was added: "Added
/// Orbit · 3 providers", and of a collection how many it brought. It names no
/// address.
String addedTextOf(
  AppLocalizations l10n,
  AddDone done, {
  HubSystem hub = HubSystem.skystream,
}) {
  final name = _named(l10n, done.name);
  if (!done.isCollection) {
    return l10n.extAddAdded(
      name,
      done.lists == 0
          ? l10n.extRepoEmpty
          : HubTexts.of(l10n, hub).listed(done.lists),
    );
  }
  final brought = done.brought.length;
  final all = brought + done.skipped.length;
  if (done.skipped.isNotEmpty) {
    return l10n.extAddFollowedSome(brought, all, name);
  }
  return brought == 0
      ? l10n.extAddAddedNamed(name)
      : l10n.extAddFollowed(brought, name);
}

/// "Already added · Orbit". One without a name is [nameless], a repository
/// unless it is said.
String alreadyAddedTextOf(
  AppLocalizations l10n,
  AddAlready already, {
  String? nameless,
}) => l10n.extAddAlready(_named(l10n, already.name, nameless: nameless));

/// [name] in its own direction; without one, [nameless], or a repository.
String _named(AppLocalizations l10n, String name, {String? nameless}) =>
    name.isEmpty
    ? nameless ?? l10n.repositoryGeneric
    : keptInOwnDirection(
        name,
        page: Bidi.isRtlLanguage(l10n.localeName)
            ? TextDirection.rtl
            : TextDirection.ltr,
      );

/// Says what of a collection couldn't be added, each by its host with its
/// reason, over a page of [context]: a toast is gone before anybody has read
/// it. It completes when it is closed.
Future<void> showLeftOut(BuildContext context, AddDone done) =>
    showNfAlert<void>(context, builder: (_) => _LeftOut(done));

class _LeftOut extends ConsumerWidget {
  const _LeftOut(this.done);

  final AddDone done;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final body = tokens.typography.body;
    // The lists of a collection are SkyStream's alone.
    const system = ExtensionSystem.skystream;
    // Said once, with the first that it may help: where GitHub is blocked, all
    // of them fail alike.
    final offered = !ref.watch(githubProxyOn);
    final helped = done.skipped.indexWhere(
      (one) => namesGithubProxy(one.fault, system: system, offered: offered),
    );
    return NfAlert(
      title: addedTextOf(l10n, done),
      actions: [
        NfAlertAction(
          id: 'ok',
          label: l10n.ok,
          role: NfAlertRole.main,
          onPressed: () => NfAlert.close(context),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: tokens.spacing.s12,
        children: [
          for (final (at, (:host, :fault)) in done.skipped.indexed)
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_named(l10n, host), style: body),
                  Text(
                    faultTextOf(
                      l10n,
                      fault,
                      system: system,
                      offerGithubProxy: at == helped,
                    ),
                    style: body.copyWith(color: tokens.colors.text2),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
