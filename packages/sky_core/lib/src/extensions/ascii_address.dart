/// The letters beyond ASCII in the host of an address, as the internet's name
/// servers know them.
library;

import 'dart:math' as math;

/// [address], a person's or a link's, with its host in the letters that a name
/// server knows: `https://bücher.example/a` is `https://xn--bcher-kva.example/a`
/// (RFC 3492, as every browser asks for it). Everything after the host stays, and
/// so does a text that is no address, such as a short code: without a scheme only
/// what has a dot counts as a host, and not a sentence's full stop.
String asciiAddressOf(String address) {
  final found = _host.firstMatch(address);
  if (found == null) return address;
  final [scheme, user, host] = found.groups([1, 2, 3]);
  if (!host!.contains(_beyondAscii) || scheme == null && !host.contains('.')) {
    return address;
  }
  final known = [
    for (final label in host.split(_dot))
      label.contains(_beyondAscii)
          ? 'xn--${_punycodeOf(label.toLowerCase())}'
          : label,
  ].join('.');
  return '${scheme ?? ''}${user ?? ''}$known${address.substring(found.end)}';
}

final RegExp _host = RegExp(
  r'^([a-z][a-z0-9+.-]*://)?([^/?#@\s]*@)?([^/?#@:\s]+)',
  caseSensitive: false,
);
final RegExp _beyondAscii = RegExp(r'[^\x00-\x7f]');

/// The full stops of East Asian keyboards are dots too.
final RegExp _dot = RegExp('[.\u3002\uff0e\uff61]');

/// RFC 3492, section 6.3, with its names and numbers.
String _punycodeOf(String label) {
  const base = 36, tMin = 1, tMax = 26;
  final points = label.runes.toList();
  final basic = points.where((point) => point < 0x80).toList();
  final out = StringBuffer()..writeAll(basic.map(String.fromCharCode));
  if (basic.isNotEmpty) out.write('-');
  void digit(int value) =>
      out.writeCharCode(value < 26 ? 0x61 + value : 0x30 + value - 26);

  var n = 0x80, delta = 0, bias = 72, handled = basic.length;
  while (handled < points.length) {
    final next = points.where((point) => point >= n).reduce(math.min);
    delta += (next - n) * (handled + 1);
    n = next;
    for (final point in points) {
      if (point < n) delta++;
      if (point != n) continue;
      var q = delta;
      for (var k = base; ; k += base) {
        final t = (k - bias).clamp(tMin, tMax);
        if (q < t) break;
        digit(t + (q - t) % (base - t));
        q = (q - t) ~/ (base - t);
      }
      digit(q);
      bias = _biasAfter(delta, handled + 1, isFirst: handled == basic.length);
      delta = 0;
      handled++;
    }
    delta++;
    n++;
  }
  return '$out';
}

int _biasAfter(int delta, int points, {required bool isFirst}) {
  var left = isFirst ? delta ~/ 700 : delta ~/ 2;
  left += left ~/ points;
  var k = 0;
  while (left > 455) {
    left ~/= 35;
    k += 36;
  }
  return k + 36 * left ~/ (left + 38);
}
