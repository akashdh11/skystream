export 'package:sky_net/sky_net.dart' show mirrorHostMatches;

class ProxyOptions {
  final List<String> mirrorHosts;
  final List<String> keepCookies;
  final String? referer;

  ProxyOptions({
    this.mirrorHosts = const [],
    this.keepCookies = const [],
    this.referer,
  });

  factory ProxyOptions.fromJson(Map<String, dynamic> json) {
    return ProxyOptions(
      mirrorHosts:
          (json['mirrorHosts'] as List?)?.map((e) => e.toString()).toList() ??
          [],
      keepCookies:
          (json['keepCookies'] as List?)?.map((e) => e.toString()).toList() ??
          [],
      referer: json['referer']?.toString(),
    );
  }
}
