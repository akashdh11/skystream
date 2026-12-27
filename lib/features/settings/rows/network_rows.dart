import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;
import 'package:skystream/common/net/doh_watch.dart' show dohSilentProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohSettingsProvider, dohSettingsStoreProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/doh_address_form.dart'
    show showDohAddressForm;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Network: whether site addresses are looked up through DNS over HTTPS.
final dnsRow = SwitchRow(
  id: 'network.dns',
  icon: NfIcons.shieldCheck,
  title: (l10n) => l10n.dnsOverHttps,
  value: _isOn,
  line: (l10n, _) => l10n.settingsDnsLine,
);

/// Network: which service is asked, while DNS over HTTPS is on.
///
/// It says when that service doesn't answer, and the service is asked again for
/// as long as the row is on the screen.
final dnsServiceRow = ChoiceRow<DnsService>(
  id: 'network.dns-service',
  icon: NfIcons.server,
  title: (l10n) => l10n.dohProvider,
  shownWhen: (scope) => scope.watch(_isOn.shown),
  value: _service,
  options: [
    for (final provider in _offered)
      SettingsOption(
        DnsService(provider),
        (l10n) => _nameOf(l10n, provider),
        line: (l10n, _) {
          final host = _hostOf(provider.endpoint(''));
          // A site it blocks fails like one that is down.
          return provider == DohProvider.adguard
              ? l10n.settingsDnsBlocksAds(host)
              : host;
        },
      ),
    SettingsOption(
      const DnsService(DohProvider.custom),
      (l10n) => l10n.custom,
      line: (l10n, scope) {
        final host = _hostOf(
          scope.watch(dohSettingsProvider.select((dns) => dns.customUrl)),
        );
        return host.isEmpty ? l10n.enterCustomDohUrl : host;
      },
      covers: (service) => service.provider == DohProvider.custom,
      ask: (context, ref) async {
        final address = await showDohAddressForm(
          context,
          address: ref.read(dohSettingsProvider).customUrl,
        );
        return address == null
            ? null
            : DnsService(DohProvider.custom, address: address);
      },
    ),
  ],
  line: (l10n, scope) {
    final service = scope.watch(_service.shown);
    final host = _hostOf(service.address);
    if (service.provider == DohProvider.custom && host.isEmpty) {
      return l10n.customNotSet;
    }
    final name = service.provider == DohProvider.custom
        ? host
        : _nameOf(l10n, service.provider);
    return scope.watch(dohSilentProvider) ? l10n.settingsDnsSilent(name) : name;
  },
  other: (l10n, service) => _nameOf(l10n, service.provider),
);

/// Network: whether extensions from GitHub come through another address.
final githubProxyRow = SwitchRow(
  id: 'network.github-proxy',
  icon: NfIcons.branch,
  title: (l10n) => l10n.githubProxy,
  value: const PrefValue(PrefKeys.githubProxyEnabled),
  line: (l10n, _) => l10n.githubProxySubtitle,
);

/// The services to choose from, the default first. DNS.Watch is gone: it has
/// closed its service (Ruling 6B-R10). Whoever has it stored sees its name.
const List<DohProvider> _offered = [
  DohProvider.cloudflare,
  DohProvider.google,
  DohProvider.adguard,
  DohProvider.quad9,
  DohProvider.dnsSb,
  DohProvider.canadianShield,
];

String _nameOf(AppLocalizations l10n, DohProvider provider) =>
    switch (provider) {
      DohProvider.cloudflare => l10n.cloudflare,
      DohProvider.google => l10n.google,
      DohProvider.adguard => l10n.adguard,
      DohProvider.dnsWatch => l10n.dnsWatch,
      DohProvider.quad9 => l10n.quad9,
      DohProvider.dnsSb => l10n.dnsSb,
      DohProvider.canadianShield => l10n.canadianShield,
      DohProvider.custom => l10n.custom,
    };

/// The host of [address], all of it that is ever shown: many a service has an id
/// of its user's behind it.
String _hostOf(String address) => Uri.tryParse(address)?.host ?? '';

/// A DNS over HTTPS service: one the app knows, or one of the person's own.
@immutable
final class DnsService {
  /// The service of [provider]; [address] is that of a custom one.
  const DnsService(this.provider, {this.address = ''});

  /// Which service it is.
  final DohProvider provider;

  /// Where a custom one is, or an empty text.
  final String address;

  @override
  bool operator ==(Object other) =>
      other is DnsService &&
      other.provider == provider &&
      other.address == address;

  @override
  int get hashCode => Object.hash(provider, address);

  /// Its name in the store and its host, never its address.
  @override
  String toString() => 'DnsService(${provider.name}, ${_hostOf(address)})';
}

const _isOn = _DnsIsOn();
const _service = _DnsServiceValue();

/// One part of the DNS over HTTPS settings, which are saved as a whole: a part
/// reads the rest as it is saved, so the two take turns.
abstract base class _DnsPart<T> extends SettingValue<T> {
  const _DnsPart();

  T _of(DohSettings settings);

  DohSettings _with(DohSettings settings, T value);

  @override
  ProviderListenable<T> get current => dohSettingsProvider.select(_of);

  @override
  T get initial => _of(const DohSettings());

  @override
  Set<String> get names => {
    PrefKeys.dohEnabled.name,
    PrefKeys.dohProvider.name,
    PrefKeys.dohCustomUrl.name,
  };

  @override
  Set<String> get shared => names;

  @override
  Future<void> save(SettingsReader read, T value) async {
    final store = read(dohSettingsStoreProvider);
    var saved = read(dohSettingsProvider);
    try {
      saved = await store.load();
    } on Object {
      // v2's settings can't be read: what is in force without them stands, and
      // a choice made now is kept all the same.
    }
    await store.save(_with(saved, value));
  }
}

final class _DnsIsOn extends _DnsPart<bool> {
  const _DnsIsOn();

  @override
  bool _of(DohSettings settings) => settings.enabled;

  @override
  DohSettings _with(DohSettings settings, bool value) =>
      settings.copyWith(enabled: value);
}

final class _DnsServiceValue extends _DnsPart<DnsService> {
  const _DnsServiceValue();

  @override
  DnsService _of(DohSettings settings) => DnsService(
    settings.provider,
    address: settings.provider == DohProvider.custom ? settings.customUrl : '',
  );

  /// A person's own address stays when they pick another service.
  @override
  DohSettings _with(DohSettings settings, DnsService value) =>
      settings.copyWith(
        provider: value.provider,
        customUrl: value.provider == DohProvider.custom ? value.address : null,
      );
}
