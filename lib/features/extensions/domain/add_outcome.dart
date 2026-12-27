import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFault, CatalogSkipped;

/// What came of an address that a person had added (plan 6C-10).
///
/// None of them holds the address: it can hold a key.
@immutable
sealed class AddOutcome {
  const AddOutcome();
}

/// Its repository is there now.
final class AddDone extends AddOutcome {
  const AddDone({
    required this.token,
    required this.name,
    this.lists = 0,
    this.isCollection = false,
    this.brought = const [],
    this.skipped = const [],
  });

  /// What its row and its page are named by (6C-R17).
  final String token;

  /// What it calls itself, else its host.
  final String name;

  /// How many extensions it lists; 0 for a collection.
  final int lists;

  final bool isCollection;

  /// The tokens of the repositories that a collection brought. Those that were
  /// there already are none of them.
  final List<String> brought;

  /// What a collection lists and couldn't be added.
  final List<CatalogSkipped> skipped;

  @override
  String toString() =>
      'AddDone($token, $lists listed'
      '${isCollection ? ', ${brought.length} brought, ${skipped.length} skipped' : ''})';
}

/// It was there already. [token] is null in the moment nobody can say which.
final class AddAlready extends AddOutcome {
  const AddAlready({required this.token, required this.name});

  final String? token;
  final String name;

  @override
  String toString() => 'AddAlready($token)';
}

/// It couldn't be added, for [fault].
final class AddRefused extends AddOutcome {
  const AddRefused(this.fault);

  final CatalogFault fault;

  @override
  String toString() => 'AddRefused($fault)';
}

/// Nothing came of it, and there is nothing to say: the person cancelled it, or
/// removed the repository again while its list was read.
final class AddDropped extends AddOutcome {
  const AddDropped();

  @override
  String toString() => 'AddDropped()';
}
