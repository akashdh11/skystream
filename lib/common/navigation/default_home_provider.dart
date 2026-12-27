import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;

part 'default_home_provider.g.dart';

/// The tab the app falls back to: where it lands when a link or a restored
/// location has no tab of its own, and where Back goes from another tab.
///
/// Home until the Default Home Screen setting overrides this provider with the
/// saved choice (plan 1G).
@Riverpod(keepAlive: true)
AppDestination defaultHomeDestination(Ref ref) => AppDestination.home;
