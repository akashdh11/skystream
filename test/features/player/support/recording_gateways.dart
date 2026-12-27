/// A gateway that writes down what it is asked and serves nothing.
library;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Each source it wraps gets an address of its own.
class RecordingGateway implements ProxyGateway {
  RecordingGateway({this.serves = true});

  /// Whether it can serve what the port asks for.
  final bool serves;

  final List<String> asked = <String>[];

  /// What it handed out and hasn't got back.
  final List<Uri> out = <Uri>[];

  int _wrapped = 0;

  RemoteSource _loop(RemoteSource source, String reason) {
    final wrapped = RemoteSource(
      uri: Uri.parse('http://127.0.0.1:9000/$reason/${++_wrapped}'),
      mediaType: source.mediaType,
      isLiveHint: source.isLiveHint,
    );
    out.add(wrapped.uri);
    return wrapped;
  }

  @override
  Future<RemoteSource> wrap(RemoteSource source, ProxyReason reason) async {
    asked.add('wrap:${reason.name}');
    if (!serves) throw ProxyUnavailable(reason, 'no port');
    return _loop(source, reason.name);
  }

  @override
  void release(RemoteSource wrapped) {
    asked.add('release');
    if (!out.remove(wrapped.uri)) {
      throw StateError('${wrapped.uri} was given back before, or never given');
    }
  }
}
