import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFault, CloudStreamUiWindow;

/// What the plain host shows of a CloudStream plugin's screen (plan 2F-10,
/// D7): the plugin's windows, whether the screen was asked to close or has
/// ended, and the last action's failure. `cloudStreamScreenControllerProvider`
/// holds one for each screen's session (overview §4.5's "the CloudStream screen
/// host's state").
///
/// Its windows' texts and its [words] are the plugin's and the person's own:
/// [toString] gives only their shape.
@immutable
final class CloudStreamScreenState {
  /// A screen showing [windows], bottom to top, whose last action failed for
  /// [fault], with the plugin's own [words], when it is not null.
  const CloudStreamScreenState({
    this.windows = const [],
    this.closing = false,
    this.ended = false,
    this.fault,
    this.words,
  });

  /// The plugin's windows, bottom to top: the last is on top, and is the one
  /// the person uses. Empty before the first come, and once the screen has
  /// ended.
  final List<CloudStreamUiWindow> windows;

  /// Whether the whole screen was asked to close and still stands: its author's
  /// code may have something to do yet, or it hangs.
  final bool closing;

  /// Whether the screen has ended. Its windows take nothing more, and its
  /// overlay leaves.
  final bool ended;

  /// Why the last action, or a close, failed. Null once an action succeeds.
  final CatalogFault? fault;

  /// What the plugin's code said as it failed, redacted and cut
  /// (`ExtensionFailure.message`), or null when the failure isn't its own.
  final String? words;

  @override
  bool operator ==(Object other) =>
      other is CloudStreamScreenState &&
      listEquals(other.windows, windows) &&
      other.closing == closing &&
      other.ended == ended &&
      other.fault == fault &&
      other.words == words;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(windows), closing, ended, fault, words);

  @override
  String toString() =>
      'CloudStreamScreenState(${windows.length} windows, closing: $closing, '
      'ended: $ended, failed: ${fault != null})';
}
