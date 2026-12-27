/// The one change signal every runtime's registry gives (plan 2J-4, Ruling
/// 2J-4), which the views over the runtimes follow.
library;

/// A runtime whose registry changes as its join registers what the person
/// installed and switched on: the plugins, add-ons and scrapers it serves,
/// which its lists show (`SkyStreamRuntime.registered`,
/// `CloudStreamRuntime.providers`, `StremioRuntime.addons` and
/// `searchCatalogs`, `NuvioRuntime.activeScrapers`).
///
/// - **[registryChanged]** fires, with no value, after a change of the
///   registry: a reader subscribes, then reads the runtime's lists, which
///   hold the change. What counts as a change is each runtime's, as Ruling
///   2J-4 lists it. One change no list shows: CloudStream's switch, which
///   fires too, while its lists read the same either way. A reader takes the
///   switch from its preference, `PrefKeys.cloudStreamEnabled`.
/// - **It is a broadcast stream:** each reader hears what fires after its
///   subscribe. An event comes after the call that fired it has returned,
///   never inside it, and each change is its own event: a reader that wants
///   one look at a burst waits for the turn to end.
/// - **It ends at the runtime's close:** a reader's `onDone` runs, the close
///   waits for no reader, and nothing fires after.
///
/// A reader subscribes to it directly. Riverpod 3 tells a listener only of a
/// value that differs from the last, and every event here is the same, so a
/// provider of it would tell once (Ruling 2J-23, B2).
abstract interface class RegistryChanges {
  /// Fires after each change of the registry. See [RegistryChanges].
  Stream<void> get registryChanged;
}
