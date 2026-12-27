import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogData,
        CatalogError,
        CatalogFault,
        CatalogUnexpected,
        ExtensionLog;
import 'package:skystream/features/extensions/domain/hub_facts.dart';

/// How the deletion of what many extensions left ended: how many have nothing
/// here any more, how many couldn't be deleted, and why the first of those
/// couldn't. One that was installed again meanwhile is in neither.
typedef LeftEnd = ({int deleted, int failed, CatalogFault? fault});

/// What the extensions that went with one repository left behind, their
/// passwords among it, and how it goes (plan 6C, 6C-14).
///
/// It needs neither the page nor the hub's controller: a toast can offer it for
/// longer than either lives. No line it logs names an extension or a setting.
final class LeftSettings {
  LeftSettings(
    this._row, {
    required this._system,
    required this._catalog,
    required this._log,
    required this._onChanged,
  });

  final ExtensionSystem _system;
  final CatalogData _catalog;
  final ExtensionLog _log;

  /// Told when [row] is another one, with those that have nothing here any more.
  final void Function(Set<ExtensionId> deleted) _onChanged;

  /// How long one reading may take. Without an answer nothing is offered.
  static const Duration patience = Duration(seconds: 2);

  HubLeft _row;

  /// The repository's row in the hub, and who left something: nobody from the
  /// moment the deletion begins, but for those it couldn't do.
  HubLeft get row => _row;

  /// Whether the person is being asked: a second press asks nothing more.
  bool isAsked = false;

  /// Those of [row] that left something and aren't installed again, by one
  /// reading; those that were known, where that can't be read.
  Future<Set<ExtensionId>> look() async {
    try {
      return await _catalog.leavingData(_row.of).timeout(patience);
    } on Object catch (error) {
      _warn('what is left of settings could not be read', error);
      return _row.of;
    }
  }

  /// Deletes what [which] left, one after another, each under the catalog's
  /// lock by itself: an install the person asks for meanwhile waits for one of
  /// them at most. One that fails stops no other.
  Future<LeftEnd> delete(Set<ExtensionId> which) async {
    _change(_row.of.difference(which));
    final deleted = <ExtensionId>{}, failed = <ExtensionId>{};
    CatalogFault? fault;
    for (final id in which) {
      try {
        if (await _catalog.removeLeftData(id)) deleted.add(id);
      } on Object catch (error) {
        failed.add(id);
        if (fault != null) continue;
        fault = switch (error) {
          CatalogError(:final fault) => fault,
          _ => CatalogUnexpected(
            system: _system,
            subject: _system.name,
            cause: error,
          ).fault,
        };
        _warn('what is left of settings could not be deleted', error);
      }
    }
    _change(_row.of.union(failed), deleted: deleted);
    return (deleted: deleted.length, failed: failed.length, fault: fault);
  }

  /// [id] has nothing here any more: its own settings were deleted.
  void forget(ExtensionId id) => _row = _row.withOf(_row.of.difference({id}));

  void _change(Set<ExtensionId> of, {Set<ExtensionId> deleted = const {}}) {
    _row = _row.withOf(of);
    _onChanged(deleted);
  }

  void _warn(String what, Object error) =>
      _log('${_system.name} hub: $what (${error.runtimeType})', warning: true);
}
