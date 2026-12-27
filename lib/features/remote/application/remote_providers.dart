import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart' show DeviceInfoPlugin;
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/links/system_settings.dart'
    show systemSettingsProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/features/remote/data/channel_nearby.dart';
import 'package:skystream/features/remote/data/linux_nearby.dart';
import 'package:skystream/features/remote/data/remote_host.dart'
    show kRemotePort;
import 'package:skystream/features/remote/data/windows_nearby.dart';
import 'package:skystream/features/remote/domain/nearby.dart';
import 'package:skystream/features/remote/domain/remote_message.dart'
    show nameOf;
import 'package:skystream/features/remote/domain/remote_invitation.dart';
import 'package:url_launcher/url_launcher.dart' show launchUrl;

part 'remote_providers.g.dart';

/// The home network of this system.
@Riverpod(keepAlive: true)
Nearby nearby(Ref ref) => switch (defaultTargetPlatform) {
  TargetPlatform.windows => WindowsNearby(),
  TargetPlatform.linux => LinuxNearby(),
  _ => const ChannelNearby(),
};

/// What the owner calls this device, for the screen of the other one: Android's
/// name for it, or a computer's. An iPhone says only "iPhone" to apps.
@Riverpod(keepAlive: true)
Future<String> ownName(Ref ref) async {
  String? name;
  try {
    final info = DeviceInfoPlugin();
    name = switch (defaultTargetPlatform) {
      TargetPlatform.android => (await info.androidInfo).name,
      TargetPlatform.iOS => (await info.iosInfo).name,
      TargetPlatform.macOS => (await info.macOsInfo).computerName,
      TargetPlatform.windows => (await info.windowsInfo).computerName,
      _ => Platform.localHostname,
    };
  } on Object {
    // The platform doesn't say.
  }
  return nameOf(name) ?? 'SkyStream';
}

/// Whether this device is one that a phone steers: a TV or a computer. The
/// others are the remotes.
@Riverpod(keepAlive: true)
bool isSteered(Ref ref) {
  final facts = ref.watch(deviceFactsProvider);
  return facts.isTv || facts.isDesktopOs;
}

/// The devices that the home network has now, but this one, while somebody
/// looks. An error is a [NearbyFault], and ends the search: the page asks again
/// when its reader comes back to it.
@Riverpod(retry: neverRetry)
Stream<List<NearbyHost>> foundHosts(Ref ref) =>
    ref.watch(nearbyProvider).find();

/// The port that a device asks for. It gets any free one where somebody else has
/// this.
@Riverpod(keepAlive: true)
int remotePort(Ref ref) => kRemotePort;

/// Opens the page of the system's settings where its owner lets SkyStream into
/// the network; null where there is none that an app can open. The app never
/// changes such a setting itself.
@Riverpod(keepAlive: true)
Future<void> Function()? networkSettings(Ref ref) {
  const mac =
      'x-apple.systempreferences:com.apple.preference.security'
      '?Privacy_LocalNetwork';
  return switch (defaultTargetPlatform) {
    TargetPlatform.windows => () => launchUrl(
      Uri.parse('ms-settings:network-status'),
    ),
    TargetPlatform.macOS => () => launchUrl(Uri.parse(mac)),
    _ => ref.watch(systemSettingsProvider),
  };
}

/// The invitation that a camera opened the app with, until the remote's page
/// has asked about it. It holds the digits, so it is nowhere else.
@Riverpod(keepAlive: true)
class OpenInvitation extends _$OpenInvitation {
  @override
  RemoteInvitation? build() => null;

  void put(RemoteInvitation invitation) => state = invitation;

  /// Gives it out, once.
  RemoteInvitation? take() {
    final invitation = state;
    state = null;
    return invitation;
  }
}
