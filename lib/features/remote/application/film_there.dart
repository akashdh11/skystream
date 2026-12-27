import 'dart:async';
import 'dart:typed_data';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/features/remote/application/remote_providers.dart'
    show isSteeredProvider;
import 'package:skystream/features/remote/application/remote_session.dart';

part 'film_there.g.dart';

/// What plays on the device that this phone steers.
typedef FilmOnDevice = ({
  String name,
  String deviceName,
  bool plays,

  /// The file of its picture, once it is there.
  Uint8List? picture,
});

/// The film on this phone's device, for the bar over the navigation: null while
/// nothing plays there or the device isn't reached, and always on a TV or a
/// computer, which ask nobody.
///
/// It asks the device a moment after somebody first wants to know, so that the
/// app's first page is there before the store of the pairings is read.
@Riverpod(keepAlive: true)
class FilmThere extends _$FilmThere {
  static const _begins = Duration(seconds: 3);

  /// How long the bar stays without a film: the next episode comes in a moment,
  /// and so does the line after a look at another app.
  static const _lingers = Duration(seconds: 3);

  Timer? _goes;

  @override
  FilmOnDevice? build() {
    if (ref.watch(isSteeredProvider)) return null;
    final begins = Timer(_begins, () {
      ref.listen(
        remoteSessionProvider,
        (_, now) => _take(now),
        fireImmediately: true,
      );
      ref.read(remoteSessionProvider.notifier).watchFilm();
    });
    ref.onDispose(() {
      begins.cancel();
      _goes?.cancel();
    });
    return null;
  }

  void _take(RemoteSessionState now) {
    if (now case RemoteSessionState(isOn: true, :final film?, :final device?)) {
      _goes?.cancel();
      _goes = null;
      state = (
        name: film.name,
        deviceName: device.name,
        plays: now.pace.plays,
        picture: now.picture,
      );
    } else if (state != null) {
      _goes ??= Timer(_lingers, () {
        _goes = null;
        state = null;
      });
    }
  }
}
