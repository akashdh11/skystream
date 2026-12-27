/// The DNS-over-HTTPS resolvers a user can choose from.
enum DohProvider {
  /// Cloudflare.
  cloudflare('https://cloudflare-dns.com/dns-query', [
    '1.1.1.1',
    '2606:4700:4700::1111',
    '1.0.0.1',
    '2606:4700:4700::1001',
  ]),

  /// Google Public DNS.
  google('https://dns.google/dns-query', [
    '8.8.8.8',
    '2001:4860:4860::8888',
    '8.8.4.4',
    '2001:4860:4860::8844',
  ]),

  /// AdGuard DNS.
  adguard('https://dns.adguard-dns.com/dns-query', [
    '94.140.14.14',
    '2a10:50c0::ad1:ff',
    '94.140.15.15',
    '2a10:50c0::ad2:ff',
  ]),

  /// DNS.WATCH, which has closed its service. It stays for whoever has it
  /// stored.
  dnsWatch('https://resolver2.dns.watch/dns-query', []),

  /// Quad9.
  quad9('https://dns.quad9.net/dns-query', [
    '9.9.9.9',
    '2620:fe::fe',
    '149.112.112.112',
    '2620:fe::9',
  ]),

  /// DNS.SB.
  dnsSb('https://doh.dns.sb/dns-query', [
    '185.222.222.222',
    '2a09::',
    '45.11.45.11',
    '2a11::',
  ]),

  /// Canadian Shield, from CIRA.
  canadianShield('https://private.canadianshield.cira.ca/dns-query', [
    '149.112.121.10',
    '2620:10a:80bb::10',
    '149.112.122.10',
    '2620:10a:80bc::10',
  ]),

  /// A resolver whose URL the user typed in.
  custom('', []);

  const DohProvider(this._endpoint, this.addresses);

  final String _endpoint;

  /// The addresses at which the service itself says it can be reached, IPv4 and
  /// IPv6 in turns, the one to try first at the front. So it is found where the
  /// system's DNS doesn't tell its name. None for [custom], which goes by what
  /// the user typed in.
  ///
  /// From the services' own pages, read on 2026-12-22:
  /// developers.cloudflare.com/1.1.1.1/ip-addresses,
  /// developers.google.com/speed/public-dns/docs/using,
  /// adguard-dns.io/en/public-dns.html, docs.quad9.net/services and
  /// dns.sb/doh. Canadian Shield's page can't be read by a program: its
  /// addresses are those of its name.
  final List<String> addresses;

  /// The URL this provider is queried at.
  ///
  /// [customUrl] is what the user typed in. Only [custom] uses it, and it is
  /// returned as it is, empty or not.
  String endpoint(String customUrl) => this == custom ? customUrl : _endpoint;

  /// The addresses of the service at [host], or none if it isn't one of these.
  static List<String> addressesOf(String host) {
    for (final provider in values) {
      if (provider != custom && Uri.parse(provider._endpoint).host == host) {
        return provider.addresses;
      }
    }
    return const [];
  }
}
