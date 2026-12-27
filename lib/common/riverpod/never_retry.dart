/// The `retry` of a provider that must not be run again by Riverpod: never.
///
/// Riverpod 3 retries a provider that failed with an exception (anything that
/// is not an `Error`), up to ten times with a growing delay, and keeps the
/// provider loading meanwhile. For a provider whose failure someone has to see
/// at once, that holds the failure back:
///
/// - `dataReadyProvider` would run the import again in the background and hide
///   the failure from the migration screen, while the user is still to choose
///   between trying again and going on without the rest;
/// - `playerDataReadyProvider` would keep the player's wait on screen, where
///   the player's route host leaves as soon as the data has failed.
///
/// Pass it as `@Riverpod(keepAlive: true, retry: neverRetry)`.
Duration? neverRetry(int retryCount, Object error) => null;
