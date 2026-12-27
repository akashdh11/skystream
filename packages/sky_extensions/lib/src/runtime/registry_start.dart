/// Whether a runtime knows yet what the person installed.
library;

import 'dart:async';

import 'package:meta/meta.dart' show protected;

/// A runtime that is built with an empty registry and told by its join what
/// the person installed, once the rows are read: Stremio's and Nuvio's. Until
/// then its lists are empty, which says nothing of what is installed: a reader
/// that would take that for "nobody" waits.
mixin RegistryStart {
  final _ready = Completer<void>();

  /// Whether its lists say what is installed: from the first time it was told,
  /// that nobody is included. True too once it is closed, as nothing it is
  /// told then counts.
  bool get isRegistryReady => _ready.isCompleted;

  /// Done as soon as [isRegistryReady]. It never fails. A runtime that is
  /// built again closes the one before it, and has this for itself.
  Future<void> get whenRegistryReady => _ready.future;

  /// For the runtime to call once it was told, and at its close.
  @protected
  void registryIsReady() {
    if (!_ready.isCompleted) _ready.complete();
  }
}
