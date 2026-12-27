// Debrid that nobody has set up, for a test that draws the app's shell without
// the settings that start-up reads: the dot on Settings asks how debrid stands.
import 'package:skystream/common/extensions/debrid_settings.dart';

final noDebrid = debridStandingProvider.overrideWith(_NoDebrid.new);

final class _NoDebrid extends DebridStandingNotifier {
  @override
  DebridStanding build() => const DebridOff();
}
