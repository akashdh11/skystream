import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFault, ShelfItem, StremioBuiltIns, StremioOffer;
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/common/l10n/site_check_text.dart' show siteCheckText;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/stremio_detail.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What Stremio's page says, in the person's language (plan 6G, §4). It draws
/// nothing, and **no address is ever among it**: an add-on is named by its name,
/// and its server by the host (6G-R8).
final class StremioTexts {
  StremioTexts(this.l10n) : _hub = HubTexts.of(l10n, HubSystem.stremio);

  final AppLocalizations l10n;

  /// What every system's page says in the same words.
  final HubTexts _hub;

  /// How many kinds of titles a row names.
  static const int _kinds = 3;

  /// [name] in a sentence, or by itself.
  String named(String name) => _hub.named(name);

  // A row.

  /// The second line: what [item] gives, and for what. "Catalogs, Details ·
  /// Movies, Series". Empty for one whose manifest was never read.
  String line(ShelfItem? item) => item == null
      ? ''
      : [
          offers(item),
          namesInARow(l10n, _hub.kinds(item.types).take(_kinds)),
        ].where((part) => part.isNotEmpty).join(' · ');

  String offers(ShelfItem item) => namesInARow(l10n, [
    for (final offer in StremioOffer.values)
      if (item.offers.contains(offer))
        switch (offer) {
          StremioOffer.catalogs => l10n.extAddonCatalogs,
          StremioOffer.details => l10n.sourcesDetails,
          StremioOffer.links => l10n.sources,
          StremioOffer.subtitles => l10n.subtitles,
        },
  ]);

  /// What [item] is, in its author's words. Of the app's two starters the app
  /// says it itself. Empty where nobody does.
  String about(ShelfItem? item) => switch (item?.builtIn) {
    final it? when it == StremioBuiltIns.cinemeta.id => l10n.extAboutCinemeta,
    final it? when it == StremioBuiltIns.openSubtitles.id =>
      l10n.extAboutOpenSubtitles,
    _ => item?.description?.trim() ?? '',
  };

  /// The third line.
  String note(StremioNote note, DateTime now) => switch (note) {
    StremioRemoved() => l10n.extRowRemoved,
    StremioAsked() => l10n.extHubChecking,
    StremioOff(helps: true) => l10n.extAddonOffHelps,
    StremioOff() => l10n.off,
    StremioNeedsSetup() => l10n.extAddonNeedsSetup,
    StremioAtSite(:final at) => _hub.site(at),
    StremioNoAnswer(:final fault, :final at) => switch (at) {
      final at? => l10n.extAddonNoAnswer(
        _hub.ago(at, now),
        HubTexts.firstSentence(reason(fault)),
      ),
      null => HubTexts.firstSentence(reason(fault)),
    },
    StremioAnswered(:final at) => l10n.extAddonAnswered(_hub.ago(at, now)),
  };

  /// Why something failed, whole.
  String reason(CatalogFault fault) => _hub.reason(fault);

  // The detail.

  /// What [detail] says over its buttons, and more about it.
  ({String title, String? more})? state(StremioDetail detail, DateTime now) {
    if (detail.failed case final failed?) {
      return (title: l10n.extRowInstallFailed, more: reason(failed.fault));
    }
    final note = detail.row?.note;
    return switch (note) {
      null => null,
      StremioAtSite(:final at) => switch (siteCheckText(
        l10n,
        at.state,
        elsewhere: at.elsewhere,
        canUpdate: at.canUpdate,
      )) {
        final whole => (
          title: this.note(note, now),
          more: whole == this.note(note, now) ? null : whole,
        ),
      },
      // Whole, where its first sentence isn't all of it.
      StremioNoAnswer(:final fault, at: final _?) => (
        title: this.note(note, now),
        more: switch (reason(fault)) {
          final whole when whole == HubTexts.firstSentence(whole) => null,
          final whole => whole,
        },
      ),
      StremioNoAnswer(:final fault) => (title: reason(fault), more: null),
      // Off, and what came of asking it all the same.
      StremioOff(:final last?) => (
        title: this.note(note, now),
        more: switch (last) {
          StremioNoAnswer(:final fault, at: final at?) => l10n.extAddonNoAnswer(
            _hub.ago(at, now),
            reason(fault),
          ),
          StremioNoAnswer(:final fault) => reason(fault),
          _ => this.note(last, now),
        },
      ),
      _ => (title: this.note(note, now), more: null),
    };
  }

  /// "Priority 2 of 3".
  String priority(({int place, int of}) at) =>
      l10n.extAddonPriority(at.place, at.of);

  /// What [act]'s button says.
  String act(StremioAct act) => switch (act.kind) {
    StremioActKind.check when act.isBusy => l10n.extHubChecking,
    StremioActKind.check when act.isRetry => l10n.retry,
    StremioActKind.check => l10n.extAddonCheck,
    StremioActKind.install when act.isBusy => l10n.extRowInstalling,
    StremioActKind.install => l10n.install,
    StremioActKind.addAgain => l10n.extAddonAgain,
    StremioActKind.setUp => l10n.extAddonSetUp,
    StremioActKind.verify => l10n.clearanceVerify,
    StremioActKind.browser => l10n.extUpdateWebView,
    StremioActKind.signIn => l10n.wifiSignInOpen,
    StremioActKind.moveUp => l10n.extAddonMoveUp,
    StremioActKind.moveDown => l10n.extAddonMoveDown,
    StremioActKind.configure => l10n.extAddonConfigure,
    StremioActKind.remove => l10n.cloudStreamRemove,
  };

  /// What is known about [detail]'s add-on. [host] is where it is.
  List<({String label, String value})> facts(
    StremioDetail detail, {
    required String? host,
  }) {
    final item = detail.item;
    final gives = item == null ? '' : offers(item);
    return [
      if (host != null && host.isNotEmpty)
        (label: l10n.extAddonServer, value: named(host)),
      if (gives.isNotEmpty) (label: l10n.extAddonGives, value: gives),
      if (item != null && item.types.isNotEmpty)
        (
          label: l10n.extDetailTypes,
          value: namesInARow(l10n, _hub.kinds(item.types)),
        ),
      if (item?.version case final version?)
        (label: l10n.version, value: named(version)),
    ];
  }

  /// What removing an add-on does; [helps] says that it is Cinemeta, which goes
  /// on helping the others (6G-R7).
  String removal({required bool helps}) =>
      [l10n.extAddonRemoveBody, if (helps) l10n.extAddonRemoveHelps].join(' ');
}
