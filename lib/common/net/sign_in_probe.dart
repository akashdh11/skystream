/// Whether the Wi-Fi first wants a sign-in on a page, as a hotel's does:
/// [SignInProbe], asked where a film doesn't start.
///
/// The system is asked, and no server: Android, Windows and Linux know it. An
/// iPhone, an iPad and a Mac don't tell an app, so there [AppleSignIn] asks as
/// the system itself does.
library;

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_net/sky_net.dart' show isWebAddress;
import 'package:skystream/common/links/open_link.dart' show openInBrowser;
import 'package:skystream/common/net/apple_sign_in.dart';
import 'package:skystream/common/net/sign_in_source.dart';

part 'sign_in_probe.g.dart';

/// Tells whether the Wi-Fi first wants a sign-in, and opens the page for it.
///
/// It asks only when it is asked: not at the start of the app, and not by a
/// timer.
abstract interface class SignInProbe {
  /// Whether [isWanted] sends a request: then it may not be asked by a timer.
  bool get asksTheNetwork;

  /// Whether the Wi-Fi first wants a sign-in. True only where that is known: an
  /// error, a system that doesn't tell and no answer in time are all false. Each
  /// call asks anew, and those who ask at the same moment share one ask. It never
  /// fails.
  Future<bool> isWanted();

  /// Opens the page to sign in at, or what leads to it, for the button beside the
  /// message. False when nothing could be opened. It never fails.
  Future<bool> open();
}

/// The app's [SignInProbe], over what the system knows.
@Riverpod(keepAlive: true)
SignInProbe signInProbe(Ref ref) =>
    SystemSignInProbe(signInSourceOr(signInSourceOfThisDevice));

/// A [SignInProbe] that asks a [SignInSource], and bears what goes wrong there.
final class SystemSignInProbe implements SignInProbe {
  SystemSignInProbe(this._source);

  final SignInSource _source;

  /// The ask that runs, which whoever asks meanwhile shares.
  Future<bool>? _asking;

  @override
  bool get asksTheNetwork => _source.asksTheNetwork;

  @override
  Future<bool> isWanted() =>
      _asking ??= _or(_source.isWanted).whenComplete(() => _asking = null);

  @override
  Future<bool> open() => _or(_source.open);

  static Future<bool> _or(Future<bool> Function() ask) async {
    try {
      return await ask();
    } on Object {
      return false;
    }
  }
}

/// How this device's system tells.
@visibleForTesting
SignInSource signInSourceOfThisDevice() => switch (defaultTargetPlatform) {
  TargetPlatform.android => const AndroidSignIn(),
  TargetPlatform.windows => const WindowsSignIn(),
  TargetPlatform.linux => const LinuxSignIn(),
  TargetPlatform.iOS || TargetPlatform.macOS => AppleSignIn(),
  TargetPlatform.fuchsia => const NoSignIn(),
};

/// What the runners of Android (`SignIn.kt`) and Windows (`sign_in.cpp`) are
/// asked: `isWanted`, and on Android alone `open`. Each answers with a bool.
@visibleForTesting
const MethodChannel signInChannel = MethodChannel('skystream/sign_in');

/// How long a system is waited for that has the answer at hand.
@visibleForTesting
const Duration kSignInMost = Duration(seconds: 2);

Future<bool> _askRunner(String method) async =>
    await signInChannel.invokeMethod<bool>(method).timeout(kSignInMost) ??
    false;

/// Android marks a network that has a sign-in page before the internet.
///
/// Which page that is it tells its own apps alone, so its Wi-Fi settings are
/// opened: a tap on the network there leads to the sign-in, on a TV too.
final class AndroidSignIn implements SignInSource {
  const AndroidSignIn();

  @override
  bool get asksTheNetwork => false;

  @override
  Future<bool> isWanted() => _askRunner('isWanted');

  @override
  Future<bool> open() => _askRunner('open');
}

/// Windows counts such a network as one with constrained access.
final class WindowsSignIn implements SignInSource {
  const WindowsSignIn({@visibleForTesting this._open = openInBrowser});

  final Future<bool> Function(Uri address) _open;

  /// The address that Windows itself opens for it. The network leads on from
  /// there to its page.
  static final Uri _leadsOn = Uri.parse(
    'http://www.msftconnecttest.com/redirect',
  );

  @override
  bool get asksTheNetwork => false;

  @override
  Future<bool> isWanted() => _askRunner('isWanted');

  @override
  Future<bool> open() => _open(_leadsOn);
}

/// On Linux NetworkManager looks for such a page, unless that is switched off.
/// Without NetworkManager nobody tells.
final class LinuxSignIn implements SignInSource {
  const LinuxSignIn({
    @visibleForTesting this._system = DBusClient.system,
    @visibleForTesting this._open = openInBrowser,
  });

  final DBusClient Function() _system;
  final Future<bool> Function(Uri address) _open;

  static const String _name = 'org.freedesktop.NetworkManager';

  @override
  bool get asksTheNetwork => false;

  @override
  Future<bool> isWanted() async {
    const portal = DBusUint32(2);
    final says = await _properties();
    return says['Connectivity'] == portal &&
        says['ConnectivityCheckEnabled'] != const DBusBoolean(false);
  }

  /// Opens the page that NetworkManager itself asks for. The network leads on
  /// from there to its own.
  @override
  Future<bool> open() async {
    if ((await _properties())['ConnectivityCheckUri'] case DBusString(
      :final value,
    )) {
      final page = Uri.tryParse(value);
      return page != null && isWebAddress(page) && await _open(page);
    }
    return false;
  }

  Future<Map<String, DBusValue>> _properties() async {
    final client = _system();
    try {
      final answer = await client
          .callMethod(
            destination: _name,
            path: DBusObjectPath('/org/freedesktop/NetworkManager'),
            interface: 'org.freedesktop.DBus.Properties',
            name: 'GetAll',
            values: const [DBusString(_name)],
            replySignature: DBusSignature('a{sv}'),
            // Whoever has switched it off keeps it off.
            noAutoStart: true,
          )
          .timeout(kSignInMost);
      return answer.returnValues.single.asStringVariantDict();
    } finally {
      await client.close();
    }
  }
}
