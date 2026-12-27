import 'dart:io' show Platform;

import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'system_settings.g.dart';

/// Opens the app's own page in the system's settings, where a person gives back
/// a leave they once refused. Completes with false when it didn't open. Null
/// where the system has no such page: on a computer.
@Riverpod(keepAlive: true)
Future<bool> Function()? systemSettings(Ref ref) =>
    Platform.isAndroid || Platform.isIOS ? openAppSettings : null;
