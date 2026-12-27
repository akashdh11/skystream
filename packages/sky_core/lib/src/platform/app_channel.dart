/// The build's release channel (plan 1A, overview §3.1). Android, iOS and macOS take it from the flavor;
/// Windows and Linux from `--dart-define=SKYSTREAM_CHANNEL=preview`, or else the flavor, which CMake also reads for
/// the native identity, the way [resolve] does.
///
/// A preview build installs beside the production app and never touches its
/// data: each channel has its own application ID and display name, and the
/// platforms place an app's data by them.
enum AppChannel {
  production(applicationId: 'dev.akash.skystream', displayName: 'SkyStream'),
  preview(
    applicationId: 'dev.akash.skystream.preview',
    displayName: 'SkyStream Preview',
  );

  const AppChannel({required this.applicationId, required this.displayName});

  /// The Android application ID, the Apple bundle ID and the Linux
  /// application ID.
  final String applicationId;

  /// The app's name as people see it, and its product name on Windows.
  final String displayName;

  /// The channel this build was made for.
  static final AppChannel current = resolve(
    channelDefine: const String.fromEnvironment('SKYSTREAM_CHANNEL'),
    flavorDefine: const String.fromEnvironment('FLUTTER_APP_FLAVOR'),
  );

  /// `SKYSTREAM_CHANNEL` wins, then the flavor; nothing set is production. Anything else throws [ArgumentError].
  static AppChannel resolve({
    required String channelDefine,
    required String flavorDefine,
  }) {
    final (source, name) = channelDefine.isNotEmpty
        ? ('SKYSTREAM_CHANNEL', channelDefine)
        : ('FLUTTER_APP_FLAVOR', flavorDefine);
    if (name.isEmpty) return production;
    for (final channel in values) {
      if (channel.name == name) return channel;
    }
    throw ArgumentError.value(
      name,
      source,
      'is not a channel; use ${values.map((c) => c.name).join(' or ')}',
    );
  }

  /// The last segment of path_provider's support folder: `displayName` on 'windows', `applicationId` on 'linux'.
  ///
  /// [operatingSystem] is a `Platform.operatingSystem` value. Any other system
  /// throws [ArgumentError].
  String supportDirectoryName(String operatingSystem) =>
      switch (operatingSystem) {
        'windows' => displayName,
        'linux' => applicationId,
        _ => throw ArgumentError.value(
          operatingSystem,
          'operatingSystem',
          'names no folder for the channel; only windows and linux do',
        ),
      };
}
