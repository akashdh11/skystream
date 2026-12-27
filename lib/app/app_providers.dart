import 'package:nightfall/nightfall.dart' show ArtworkMemoryPressureObserver;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_providers.g.dart';

/// What the kit does with the images when the system runs short of memory: the
/// one [ArtworkMemoryPressureObserver] of the app.
///
/// It registers itself nowhere. The app's memory-pressure bus is the one
/// observer of the platform's warnings and calls this one (1G-13), so adding it
/// to the binding as well would have it told twice. A test overrides the
/// provider with an observer that counts.
@Riverpod(keepAlive: true)
ArtworkMemoryPressureObserver artworkMemoryPressureObserver(Ref ref) =>
    ArtworkMemoryPressureObserver();

/// How long Android's own setting says a touch is held before it is a long
/// press, or null for the platform's default.
///
/// Start-up reads the setting before the first frame
/// (`readSystemLongPressTimeout`, 1D's contract request 2) and overrides this
/// provider with the answer (1G-14), and `SkyStreamApp` hands it to its
/// `InputModalityScope`. Until then, off Android, and where the platform gives
/// no usable answer, it is null: the scope then takes the default of the
/// platform it runs on.
@Riverpod(keepAlive: true)
Duration? systemLongPressTimeout(Ref ref) => null;
