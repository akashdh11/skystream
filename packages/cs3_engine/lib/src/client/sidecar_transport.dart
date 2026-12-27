part of 'cs3_client.dart';

/// The desktops: a `java` process speaking the protocol over its standard
/// streams, owned by the client's worker for its whole life (a [Process] can't
/// leave the isolate that started it).
final class _SidecarTransport implements Cs3Transport {
  _SidecarTransport._(this._process, {required bool detached}) {
    final output = Completer<void>();
    // Plugins and native code can write any bytes; a malformed one must not end
    // the connection.
    _process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(_onLine, onDone: output.complete);
    _process.stderr.transform(const Utf8Decoder(allowMalformed: true)).listen((
      text,
    ) {
      // Keep only the tail for error reports; plugins log a lot over a long
      // session.
      if (_stderr.length > 64 * 1024) {
        final tail = _stderr.toString().substring(_stderr.length - 16 * 1024);
        _stderr
          ..clear()
          ..write(tail);
      }
      _stderr.write(text);
    });
    // Write failures on a dead process surface here; the exit handler below
    // reports them.
    _process.stdin.done.catchError((Object _) {});
    // A detached engine has no exit code: its output closing is its end.
    // Elsewhere the exit code comes on its own, in no set order with the last
    // lines (a final event, an answer): those are read first, for up to 2 s, as
    // a process the engine started may hold its output open.
    final gone = detached
        ? output.future.then((_) => null)
        : _process.exitCode.then<int?>((code) async {
            await output.future.timeout(_lastLines, onTimeout: () {});
            return code;
          });
    _gone = gone.then((code) {
      final tail = _stderr
          .toString()
          .split('\n')
          .reversed
          .take(20)
          .toList()
          .reversed
          .join('\n');
      final reason =
          'engine exited${code == null ? '' : ' with code $code'}:\n$tail';
      _exitError = StateError(reason);
      // Heard first: the client stops before any call fails, so a caller sees
      // it stopped.
      _ended.complete(reason);
      for (final pending in _pending.values) {
        pending.completeError(StateError(reason));
      }
      _pending.clear();
    });
  }

  final Process _process;

  /// Completes when the engine has ended, and the calls it left have failed.
  late final Future<void> _gone;
  final _ended = Completer<String>();
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  final _events = StreamController<String>.broadcast(sync: true);
  final _stderr = StringBuffer();
  StateError? _exitError;
  bool _closing = false;

  static Future<_SidecarTransport> start(
    String dataDir,
    String? java,
    List<String> jvmFlags,
  ) async {
    String? unpackError;
    var executable = java ?? Platform.environment['CS3_JAVA'];
    if (executable == null) {
      try {
        executable = await _bundledJava(dataDir);
      } catch (e) {
        unpackError = '$e';
      }
    }
    executable ??= await _machineJava();
    final classpath = '${_assetsDir()}${_sep}engine$_sep*';
    try {
      final process = await Process.start(
        executable,
        [
          ...jvmFlags,
          '-cp',
          classpath,
          'dev.akash.cs3engine.jvm.MainKt',
          '--stdio',
          dataDir,
        ],
        mode: _detached
            ? ProcessStartMode.detachedWithStdio
            : ProcessStartMode.normal,
      );
      return _SidecarTransport._(process, detached: _detached);
    } on ProcessException catch (e) {
      throw Cs3EngineException(
        'JavaNotFound',
        'CloudStream extensions need Java 17 or newer, which could not be started ($executable): ${e.message}'
            '${unpackError != null ? '. The bundled Java runtime did not unpack: $unpackError' : ''}',
      );
    }
  }

  static final _sep = Platform.pathSeparator;

  /// How long, once the engine has exited, its last lines may take to be read.
  static const _lastLines = Duration(seconds: 2);

  /// On Linux the engine runs detached, not as the app's child. While Dart
  /// waits on a child it started, it collects any child of the app that ends,
  /// and a native library that runs a helper of its own then waits for it
  /// forever: the player froze (2026-10-03). The collecting is the whole
  /// process's, so the worker running it changes nothing. Elsewhere it stays a
  /// child: Windows needs it gone, files released, before [close] completes,
  /// which only its exit code tells.
  static final _detached = Platform.isLinux;

  /// This package's assets, inside the app bundle.
  static String _assetsDir() {
    final exe = File(Platform.resolvedExecutable).parent;
    final assets = Platform.isMacOS
        ? '${exe.parent.path}/Frameworks/App.framework/Resources/flutter_assets'
        : '${exe.path}${_sep}data${_sep}flutter_assets';
    return '$assets${_sep}packages${_sep}cs3_engine${_sep}assets';
  }

  /// The Java runtime bundled with this build for this platform, unpacked on
  /// first use (and after an update brings a new one) into a `runtime` folder
  /// beside [dataDir]. Null without one.
  static Future<String?> _bundledJava(String dataDir) async {
    final os = Platform.isMacOS
        ? 'macos'
        : (Platform.isWindows
              ? 'windows'
              : (Platform.isLinux ? 'linux' : null));
    final arch = switch (Abi.current()) {
      Abi.macosArm64 || Abi.linuxArm64 || Abi.windowsArm64 => 'arm64',
      Abi.macosX64 || Abi.linuxX64 || Abi.windowsX64 => 'x64',
      _ => null,
    };
    if (os == null || arch == null) return null;
    final archive = File(
      '${_assetsDir()}${_sep}runtime${_sep}runtime-$os-$arch.tar.gz',
    );
    final info = File(
      '${_assetsDir()}${_sep}runtime${_sep}runtime-$os-$arch.json',
    );
    if (!archive.existsSync() || !info.existsSync()) return null;

    final sha256 =
        (jsonDecode(await info.readAsString())
                as Map<String, dynamic>)['sha256']
            as String;
    final root = Directory('${Directory(dataDir).parent.path}${_sep}runtime');
    final home = Directory('${root.path}$_sep${sha256.substring(0, 16)}');
    final java = File(
      '${home.path}${_sep}bin${_sep}java${Platform.isWindows ? '.exe' : ''}',
    );
    if (await java.exists()) return java.path;

    // Unpacked beside and moved into place, so a half-unpacked runtime is never
    // used.
    await root.create(recursive: true);
    final unpacking = await root.createTemp('unpacking-');
    try {
      // Windows 10 and later ship bsdtar; with it, tar keeps modes and needs no
      // unpacking in Dart.
      final windows = Platform.environment['SystemRoot'] ?? r'C:\Windows';
      final tar = Platform.isWindows
          ? '$windows${_sep}System32${_sep}tar.exe'
          : 'tar';
      final result = await Process.run(tar, [
        '-xzf',
        archive.path,
        '-C',
        unpacking.path,
      ]);
      if (result.exitCode != 0) {
        throw StateError(
          'tar exited with ${result.exitCode}: ${result.stderr}',
        );
      }
      await unpacking.rename(home.path);
    } finally {
      if (await unpacking.exists()) await unpacking.delete(recursive: true);
    }
    // Runtimes of earlier versions of the app go.
    await for (final entry in root.list()) {
      if (entry.path == home.path) continue;
      try {
        await entry.delete(recursive: true);
      } catch (_) {
        // In use by another instance of the app; next time.
      }
    }
    return java.path;
  }

  /// The machine's Java 17 or newer: macOS's java_home, `JAVA_HOME`, Android
  /// Studio's bundled runtime (which a developer running the app from source
  /// usually has), then `PATH`.
  static Future<String> _machineJava() async {
    if (Platform.isMacOS) {
      final home = await Process.run('/usr/libexec/java_home', ['-v', '17+']);
      if (home.exitCode == 0) {
        return '${(home.stdout as String).trim()}/bin/java';
      }
    }
    final javaHome = Platform.environment['JAVA_HOME'];
    if (javaHome != null && javaHome.isNotEmpty) {
      return '$javaHome${_sep}bin${_sep}java';
    }
    final userHome =
        Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '';
    final androidStudio = [
      if (Platform.isMacOS)
        '/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java',
      if (Platform.isWindows) ...[
        r'C:\Program Files\Android\Android Studio\jbr\bin\java.exe',
        '$userHome\\AppData\\Local\\Programs\\Android Studio\\jbr\\bin\\java.exe',
      ],
      if (Platform.isLinux) ...[
        '/opt/android-studio/jbr/bin/java',
        '$userHome/android-studio/jbr/bin/java',
        '/snap/android-studio/current/jbr/bin/java',
      ],
    ];
    for (final java in androidStudio) {
      if (await File(java).exists()) return java;
    }
    return 'java';
  }

  void _onLine(String line) {
    // An event goes to the root isolate as written, and is decoded there, once.
    // The engine writes each as `{"event": ...}`, so the prefix spares decoding
    // it here too; any other line is decoded to be routed.
    if (line.startsWith('{"event":')) {
      if (!_events.isClosed) _events.add(line);
      return;
    }
    final Object? message;
    try {
      message = jsonDecode(line);
    } on FormatException {
      // Not a protocol message (native code or the JVM writing to stdout).
      _stderr.writeln(line);
      return;
    }
    if (message is! Map<String, dynamic>) return;
    // Events arrive between responses and carry no request id.
    if (message.containsKey('event')) {
      if (!_events.isClosed) _events.add(line);
    } else {
      _pending.remove(message['id'])?.complete(message);
    }
  }

  @override
  Stream<String> get events => _events.stream;

  @override
  bool get eventsOnChannel => false;

  @override
  int? get pid => _process.pid;

  @override
  Future<String> get ended => _ended.future;

  @override
  Future<Map<String, dynamic>> send(int id, String request) {
    final exited = _exitError;
    if (exited != null) return Future.error(exited);
    if (_closing) return Future.error(StateError(Cs3Client._closedReason));
    final completer = _pending[id] = Completer<Map<String, dynamic>>();
    try {
      _process.stdin.writeln(request);
    } catch (e) {
      _pending.remove(id);
      completer.completeError(
        StateError('engine is not accepting requests: $e'),
      );
    }
    return completer.future;
  }

  @override
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    // Closing stdin lets the engine finish briefly and exit by itself; a stuck
    // one is killed.
    try {
      await _process.stdin.close();
    } catch (_) {
      // Already gone.
    }
    try {
      await _gone.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      _process.kill();
      await _gone.timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          _process.kill(ProcessSignal.sigkill);
        },
      );
    }
    await _events.close();
  }
}
