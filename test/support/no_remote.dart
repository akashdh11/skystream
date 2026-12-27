// A device that steers no other, for a test that draws the app's shell without the
// facts that start-up reads: the shell asks what plays on the TV.
import 'package:skystream/features/remote/application/remote_providers.dart'
    show isSteeredProvider;

final noRemote = isSteeredProvider.overrideWithValue(true);
