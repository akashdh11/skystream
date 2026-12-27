/// The bot checks that stand between a sources panel and links (plan 4A,
/// 4A-R7): the app's one way to follow such checks, [SearchChecks], over whom
/// the panel asked for links.
library;

import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:skystream/common/extensions/host_checks.dart' show HostChecks;
import 'package:skystream/common/extensions/link_gatherer.dart';
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableState;
import 'package:skystream/common/search/search_checks.dart';

/// The site checks that the finders of [_gatherer]'s list have met since it
/// began, a row a site, and who is asked again once a site cleared: a finder
/// that gave no link.
///
/// To [SearchChecks] each finder is a search's section, known by [_keyOf] it,
/// which holds no address.
final class SourcesChecks {
  /// Follows the checks met at [since] or after: a time taken before anybody
  /// was asked.
  SourcesChecks({
    required HostChecks checks,
    required LinkGatherer gatherer,
    required String Function(ExtensionId finder) keyOf,
    required void Function() onChange,
    required DateTime since,
  }) : _checks = checks,
       _gatherer = gatherer,
       _keyOf = keyOf,
       _onChange = onChange {
    restart(since);
  }

  final HostChecks _checks;
  final LinkGatherer _gatherer;
  final String Function(ExtensionId finder) _keyOf;
  final void Function() _onChange;

  SearchChecks? _followed;

  /// Each finder as [SearchChecks] knows it, made once.
  final _asked = <ExtensionId, SearchableProvider>{};

  List<SearchCheck> get rows => _followed!.rows;

  bool get isOpen => _followed!.open;
  set isOpen(bool isOpen) => _followed!.open = isOpen;

  /// The list has begun anew: the rows go, and with them whom the last one had
  /// yet to ask again. A Verify that is under way goes on.
  void restart(DateTime since) {
    final last = _followed?..end();
    _followed = SearchChecks(
      checks: _checks,
      since: since,
      sections: _sections,
      askAgain: _askAgain,
      onChange: _onChange,
      after: last,
    )..follow();
  }

  /// The list has changed.
  void listChanged() => _followed!.sectionsChanged();

  /// Shows [host]'s check to the person.
  Future<void> verify(String host) => _followed!.verify(host);

  /// Shows each that needs the person, one after the other, while the panel
  /// [stands].
  Future<void> verifyAll({required Future<bool> Function() stands}) =>
      _followed!.verifyAll(stands: stands);

  /// Takes back that [host]'s check is not to open by itself.
  void unsilence(String host) => _followed!.unsilence(host);

  /// The panel has gone.
  void end() => _followed!.end();

  Iterable<SearchSection> _sections() => [
    for (final LinkFinder(:id, :name, :state, :linkCount)
        in _gatherer.snapshot.finders)
      SearchSection(
        provider: _asked[id] ??= SearchableProvider(
          id: _keyOf(id),
          system: id.system,
          plugin: id,
          name: name,
          state: SearchableState.ready,
        ),
        status: switch (state) {
          LinkFinderState.waiting => SearchSectionStatus.searching,
          _ when linkCount > 0 => SearchSectionStatus.results,
          LinkFinderState.answered => SearchSectionStatus.none,
          LinkFinderState.failed => SearchSectionStatus.failed,
        },
      ),
  ];

  bool _askAgain(String key) {
    for (final MapEntry(key: finder, value: asked) in _asked.entries) {
      if (asked.id != key) continue;
      _gatherer.retry({finder});
      return true;
    }
    return false;
  }
}
