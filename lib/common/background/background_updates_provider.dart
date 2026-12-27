import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'background_updates_provider.g.dart';

/// Whether start-up schedules the extensions' update pass in the background:
/// the seam Ruling 2H-9 names, true unless something overrides it.
///
/// A build turns the pass off with its define,
/// `--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true`
/// (`lib/core/startup/background_updates.dart`), which is fixed when the app
/// is built, so a test that must run no pass overrides this instead. Start-up
/// schedules the pass only when both let it, and safe start leaves extensions
/// in. "Check for updates" reads neither: the person asked for it.
@Riverpod(keepAlive: true)
bool backgroundUpdatesWanted(Ref ref) => true;
