// What the log, a crash record and a report may say (plan 6F, ruling R1). Every
// name, address and value here is made up.
import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

// By path, as best_of_five.dart says.
// ignore: avoid_relative_lib_imports
import '../../../sky_test/lib/thread_time.dart';
import 'best_of_five.dart';

/// A value no line may keep. It has no shape a pattern knows.
const _v = 'Zq7vYtPw';
const _gone = kRedactedPlaceholder;

/// A torrent's hash in both of its spellings, and a ClearKey's id and key, in
/// hexadecimal and as a JSON Web Key has them.
const _hash = '0123456789abcdef0123456789ABCDEF01234567';
const _base32 = 'MADEUPMADEUPMADEUPMADEUPMADEUP22';
const _kid = '0123456789abcdef0123456789abcdef';
const _key = 'fedcba9876543210FEDCBA9876543210';
const _webKid = 'made-up-kid-made-up-01';
const _webKey = 'made-up-key_made-up-01';

/// Lines with [_v] in them, by what they are, and what is left of each.
const _lines = <String, (String, String)>{
  // Addresses.
  'a path that holds a key': (
    'GET https://a.example/$_v/stream/movie/1.json failed',
    'GET https://a.example/…(4).json failed',
  ),
  'a query': (
    'uri=https://a.example/x/list.m3u8?u=$_v, status 403',
    'uri=https://a.example/…(2).m3u8, status 403',
  ),
  'a fragment': ('https://a.example/#$_v', 'https://a.example/…(0)'),
  'user and password': (
    'rtsp://user:$_v@cam.example:554/live',
    'rtsp://cam.example:554/…(1)',
  ),
  'user and password, and no path': (
    '(https://user:$_v@a.example)',
    '(https://a.example)',
  ),
  'an ending nobody knows': (
    'https://a.example/f.$_v',
    'https://a.example/…(1)',
  ),
  'a JSON address': (
    r'{"u":"https:\/\/a.example\/'
        '$_v'
        r'\/b.mp4"}',
    r'{"u":"https:\/\/a.example\/…(2).mp4"}',
  ),
  "a magnet's tracker": (
    'magnet:?dn=Film&tr=udp%3A%2F%2Ft.example%3A80%2F$_v%2Fannounce&x=1',
    'magnet:?dn=Film&tr=udp://t.example:80/…(2)&x=1',
  ),
  'an address encoded twice': (
    'next%253Dhttps%253A%252F%252Fa.example%252F$_v%253Fa%253D1',
    'next%253Dhttps://a.example/…(1)',
  ),
  "a magnet's second tracker, written plainly": (
    'magnet:?tr=udp%3A%2F%2Ft.example%2F$_v%2Fa&tr=https://b.example/$_v/a&x=1',
    'magnet:?tr=udp://t.example/…(2)&tr=https://b.example/…(2)',
  ),
  'an address behind one that was cut before': (
    'https://a.example/…(4).m3u8&u=https://b.example/$_v, and more',
    'https://a.example/…(4).m3u8&u=https://b.example/…(1), and more',
  ),
  "an address in a file's": (
    'file:///a/page.html?u=https://b.example/$_v/x',
    'file:///a/page.html?u=https://b.example/…(2)',
  ),
  "an address in a file's, encoded": (
    'file%3A%2F%2F%2Fa%3Fu%3Dhttps%3A%2F%2Fb.example%2F$_v',
    'file:///a?u%3Dhttps://b.example/…(1)',
  ),
  // Hosts with a key in them, which an error names alone.
  'a host that is not found': (
    "SocketException: Failed host lookup: '$_v.a.example' (OS Error: x, y)",
    "SocketException: Failed host lookup: '….a.example' (OS Error: x, y)",
  ),
  'a host that does not answer': (
    'Connection refused, address = $_v.a.example, port = 443',
    'Connection refused, address = ….a.example, port = 443',
  ),
  "a host in Java's words": (
    'Unable to resolve host "$_v.a.example": No address',
    'Unable to resolve host "….a.example": No address',
  ),
  "a host in OkHttp's": (
    'Failed to connect to $_v.a.example/192.0.2.7:443',
    'Failed to connect to ….a.example/192.0.2.7:443',
  ),
  'a host that times out': (
    'HTTP connection timed out after 0:00:10.000000, host: $_v.a.example, '
        'port: 443',
    'HTTP connection timed out after 0:00:10.000000, host: ….a.example, '
        'port: 443',
  ),
  'a host in JSON': ('{"host": "$_v.a.example"}', '{"host": "….a.example"}'),
  "a host in a player's words": (
    'tcp: Failed to resolve hostname $_v.a.example: Name not known',
    'tcp: Failed to resolve hostname ….a.example: Name not known',
  ),
  'a host as an exception alone': (
    'java.net.UnknownHostException: $_v.a.example',
    'java.net.UnknownHostException: ….a.example',
  ),
  'a host whose certificate is another\'s': (
    'Hostname $_v.a.example not verified',
    'Hostname ….a.example not verified',
  ),
  'an address behind a sign that is encoded twice': (
    'next%253Dhttps://a.example/$_v/x',
    'next%253Dhttps://a.example/…(2)',
  ),
  'an address in a body inside a body': (
    r'{\"u\":\"https:\\/\\/a.example\\/'
        '$_v'
        r'\\/b\"}',
    r'{\"u\":\"https:\\/\\/a.example\/…(2)"}',
  ),
  // The short names.
  'key=': ('key=$_v', 'key=$_gone'),
  'sig=': ('a sig=$_v&x=1', 'a sig=$_gone&x=1'),
  'auth=': ('auth=$_v', 'auth=$_gone'),
  'pass=': ('user=me;pass=$_v;', 'user=me;pass=$_gone;'),
  'pwd=': ('PWD="$_v"', 'PWD="$_gone"'),
  'sid=': ('/list?sid=$_v', '/list?sid=$_gone'),
  'session=': ('session = $_v', 'session = $_gone'),
  'a session id': ('PHP session_id=$_v', 'PHP session_id=$_gone'),
  'a short name behind a joined word': ('x_key=$_v', 'x_key=$_gone'),
  'a short name in JSON': ('{"sid":"$_v","n":1}', '{"sid":"$_gone","n":1}'),
  'code= in a query': (
    'callback?state=1&code=$_v',
    'callback?state=1&code=$_gone',
  ),
  'code= behind an HTML &': ('a&amp;code=$_v', 'a&amp;code=$_gone'),
  'code= encoded': ('cb%3Fcode%3D$_v', 'cb%3Fcode%3D$_gone'),
  // What the redaction knows by name, in a dress it doesn't.
  'an encoded JSON pair': (
    '%7B%22access_token%22%3A%22$_v%22%7D',
    '%7B%22access_token%22%3A%22$_gone',
  ),
  'a pair encoded twice': ('api_key%253D$_v', 'api_key%253D$_gone'),
  'an HTML pair': (
    '&quot;password&quot;:&quot;$_v&quot;',
    '&quot;password&quot;:&quot;$_gone&quot;',
  ),
  'a short name, encoded': ('%22key%22%3A%22$_v', '%22key%22%3A%22$_gone'),
  'a short bearer': ('Authorization: Bearer ab1', 'Authorization: $_gone'),
  'another scheme': (
    'authorization: Digest username="u", response="$_v"',
    'authorization: $_gone',
  ),
  'another scheme, in quotes': (
    '{"Authorization": "Digest u, $_v", "a": 1}',
    '{"Authorization": "$_gone", "a": 1}',
  ),
  // Who it is.
  "a Mac's home folder": (
    "FileSystemException: '/Users/$_v/Movies/a.mp4'",
    "FileSystemException: '~/Movies/a.mp4'",
  ),
  'a home folder and nothing behind it': (
    "in '/Users/$_v', and /x",
    "in '~', and /x",
  ),
  "Linux's": ('/home/$_v/.config/app', '~/.config/app'),
  "Windows', with a space": (
    r'C:\Users\'
        '$_v Smith'
        r'\AppData\a.db',
    r'~\AppData\a.db',
  ),
  "Windows', in JSON": (
    r'"D:\\Users\\'
        '$_v'
        r'\\AppData"',
    r'"~\\AppData"',
  ),
  // What the app says of a torrent server that did not start: the server's own
  // line, and on Windows the command that could not list the old ones.
  "a server's own line, on Windows": (
    r'[Torrent] no server: Exception: TorrServer did not start: open C:\Users\'
        '$_v van $_v'
        r'\AppData\Roaming\app\torrserver\config.db: in use',
    r'[Torrent] no server: Exception: TorrServer did not start: open '
        r'~\AppData\Roaming\app\torrserver\config.db: in use',
  ),
  "a server's own line, on Linux and a Mac": (
    'did not start: open /home/$_v/.local/share/app/config.db: denied, '
        'mkdir /Users/$_v/Library/Application Support/app: denied',
    'did not start: open ~/.local/share/app/config.db: denied, '
        'mkdir ~/Library/Application Support/app: denied',
  ),
  "PowerShell's line, a quote in the name": (
    r"powershell.exe -Command Get-Process -Name 'TorrServer' | "
        r"Where-Object { $_.Path -eq 'C:\Users\"
        "$_v O''$_v"
        r"\AppData\Roaming\app\TorrServer.exe' } | ForEach-Object { $_.Id }",
    r"powershell.exe -Command Get-Process -Name 'TorrServer' | "
        r"Where-Object { $_.Path -eq '~\AppData\Roaming\app\TorrServer.exe' }"
        r' | ForEach-Object { $_.Id }',
  ),
  'a file address': (
    'file:///Users/$_v/a%20b/c.dart:12:3',
    'file://~/a%20b/c.dart:12:3',
  ),
  // A text inside a text, and lists.
  'a body inside a body': (
    r'{"body":"{\"access_token\":\"'
        '$_v'
        r'\",\"n\":1}"}',
    r'{"body":"{\"access_token\":\"'
        '$_gone'
        r'\",\"n\":1}"}',
  ),
  'one two bodies deep': (
    r'"{\\\"sid\\\":\\\"'
        '$_v'
        r'\\\",\\\"n\\\":1}"',
    r'"{\\\"sid\\\":\\\"'
        '$_gone'
        r'\\\",\\\"n\\\":1}"',
  ),
  "a body's cookie, quotes in it": (
    r'{\"Cookie\":\"a=\\\"b\\\"; c='
        '$_v'
        r'\", \"status\":403}',
    r'{\"Cookie\":\"'
        '$_gone'
        r'\", \"status\":403}',
  ),
  "a body's address, its slashes escaped": (
    r'{\"token\":\"a\\\/'
        '$_v'
        r'\\\/b\"}',
    r'{\"token\":\"'
        '$_gone'
        r'\"}',
  ),
  'a body cut off in its value': (
    r'{\"password\":\"'
        '$_v',
    r'{\"password\":\"'
        '$_gone'
        r'\"',
  ),
  'a header with a list': (
    '{"x-api-key":["$_v"],"status":403}',
    '{"x-api-key":"$_gone","status":403}',
  ),
  'one with two values': (
    '{"Set-Cookie": ["a=1; Path=/", "b=$_v"], "n": 1}',
    '{"Set-Cookie": "$_gone", "n": 1}',
  ),
  'a header as a list': (
    '[["x-api-key","$_v"],["Accept","*/*"]]',
    '[["x-api-key","$_gone"],["Accept","*/*"]]',
  ),
  'a cookie as one': ('["Cookie", "a=$_v"]', '["Cookie", "$_gone"]'),
  'a header as name and value': (
    '{"name":"X-Api-Key","value":"$_v"}',
    '{"name":"X-Api-Key","value":"$_gone"}',
  ),
  'a map as Dart prints it': (
    '{pass: $_v, sid: $_v}',
    '{pass: $_gone, sid: $_gone}',
  ),
  'a map of headers on one line': (
    '{authorization: Bearer $_v, status: 403}',
    '{authorization: $_gone, status: 403}',
  ),
  'a mail address': ('sent to $_v.s+tv@mail.example.', 'sent to $_gone.'),
  'one with digits for a host': ('<$_v@163.com>', '<$_gone>'),
  'one that is encoded': ('u=$_v%40mail.example&b', 'u=$_gone&b'),
  'two of them': ('$_v@a.example,$_v@b.example', '$_gone,$_gone'),
  // The codes that sign a device in.
  'device codes in JSON': (
    '{"device_code":"$_v","user_code": "$_v","interval":5}',
    '{"device_code":"…","user_code": "…","interval":5}',
  ),
  'device codes with a capital': (
    '{"deviceCode":"$_v","userCode":"$_v"}',
    '{"deviceCode":"…","userCode":"…"}',
  ),
  'a device code with a space in it': (
    '{"user_code":"$_v $_v","n":1}',
    '{"user_code":"…","n":1}',
  ),
  'a device code that is a number': (
    '{"user_code":12345678,"for":"$_v@a.example"}',
    '{"user_code":…,"for":"$_gone"}',
  ),
  'a device code in a body inside a body': (
    r'{\"user_code\":\"'
        '$_v'
        r'\",\"n\":1}',
    r'{\"user_code\":\"…\",\"n\":1}',
  ),
  'one two bodies deep, cut off': (
    r'{\\\"device_code\\\":\\\"'
        '$_v',
    r'{\\\"device_code\\\":\\\"…',
  ),
  'device codes as Dart prints a map': (
    '{user_code: $_v, device_code: $_v}',
    '{user_code: …, device_code: …}',
  ),
  'device codes in a query': (
    'user_code=$_v&n=1&device_code=$_v',
    'user_code=…&n=1&device_code=…',
  ),
  'device codes in words': (
    'Code(userCode=$_v) and device_code = $_v something went wrong',
    'Code(userCode=…) and device_code = … something went wrong',
  ),
  'a device code in encoded JSON': (
    '%7B%22user_code%22%3A%22$_v%22%2C%22n%22%3A1%7D',
    '%7B%22user_code%22%3A%22…%22%2C%22n%22%3A1%7D',
  ),
  'one in encoded JSON inside a body': (
    '%7B%5C%22user_code%5C%22%3A%5C%22$_v%5C%22%7D',
    '%7B%5C%22user_code%5C%22%3A%5C%22…%5C%22%7D',
  ),
  'a device code, encoded twice': ('device_code%253D$_v', 'device_code%253D…'),
  'a device code in HTML': (
    '&quot;user_code&quot;:&quot;$_v&quot;,',
    '&quot;user_code&quot;:&quot;…&quot;,',
  ),
  // What names a torrent.
  'a magnet': (
    'magnet:?xt=urn:btih:$_hash&dn=Film',
    'magnet:?xt=urn:btih:…&dn=Film',
  ),
  'a magnet of both kinds': (
    'magnet:?xt=urn:btih:$_base32&xt=urn:btmh:1220$_hash$_hash',
    'magnet:?xt=urn:btih:…&xt=urn:btmh:…',
  ),
  'a hash alone, and words behind it': (
    'urn:btih:$_hash something went wrong',
    'urn:btih:… something went wrong',
  ),
  'a hash in a body inside a body': (
    r'{"body":"{\"u\":\"magnet:?xt=urn:btih:'
        '$_hash'
        r'\",\"n\":1}"}',
    r'{"body":"{\"u\":\"magnet:?xt=urn:btih:…\",\"n\":1}"}',
  ),
  'an encoded magnet': (
    'magnet%3A%3Fxt%3Durn%3Abtih%3A$_hash%26dn%3DFilm',
    'magnet%3A%3Fxt%3Durn%3Abtih%3A…%26dn%3DFilm',
  ),
  'hashes, encoded twice and three times': (
    'urn%253Abtih%253A$_hash urn%25253abtmh%25253a1220$_hash$_hash',
    'urn%253Abtih%253A… urn%25253abtmh%25253a…',
  ),
  'a hash that is cut off': (
    'urn:btih:0123456789abcdef... [truncated]',
    'urn:btih:…... [truncated]',
  ),
  'a hash among the sources of a stream': (
    '{"sources":["tracker:udp://t.example:80/announce","dht:$_hash"]}',
    '{"sources":["tracker:udp://t.example:80/…(1)","dht:…"]}',
  ),
  'a hash in a field of its own': (
    '{"infoHash":"$_hash","fileIdx":1} {infoHash: $_hash, fileIdx: 1}',
    '{"infoHash":"…","fileIdx":1} {infoHash: …, fileIdx: 1}',
  ),
  // What unlocks a film.
  'a key with its id': ('$_kid:$_key', '…:…'),
  'a key with its id, and words around them': (
    'opened with $_kid=$_key, something went wrong',
    'opened with …=…, something went wrong',
  ),
  'a key whose id is a UUID': (
    '01234567-89ab-cdef-0123-456789abcdef:$_key',
    '…:…',
  ),
  'a list of keys': ('$_kid:$_key,$_key:$_kid;$_kid:$_key', '…:…,…:…;…:…'),
  'a map of keys': (
    '{"$_kid":"$_key", "$_key" : "$_kid"}',
    '{"…":"…", "…" : "…"}',
  ),
  'a map of keys in a body inside a body': (
    r'{\"'
        '$_kid'
        r'\":\"'
        '$_key'
        r'\"}',
    r'{\"…\":\"…\"}',
  ),
  'a map of keys two bodies deep': (
    r'{\\\"'
        '$_kid'
        r'\\\":\\\"'
        '$_key'
        r'\\\"}',
    r'{\\\"…\\\":\\\"…\\\"}',
  ),
  'a map of keys as Dart prints it': ('{$_kid: $_key}', '{…: …}'),
  'encoded keys': (
    'k%3D$_kid%3A$_key%7B%22$_kid%22%3A%22$_key%22%7D $_kid%253A$_key',
    'k%3D…%3A…%7B%22…%22%3A%22…%22%7D …%253A…',
  ),
  'a key that is cut off': (
    '$_kid:0123456789... [truncated]',
    '…:…... [truncated]',
  ),
  'a set of web keys': (
    '{"keys":[{"kty":"oct","kid":"$_webKid","k":"$_webKey"},'
        '{"k" : "$_webKey", "kid" : "$_webKid", "kty" : "oct"}],"type":"temporary"}',
    '{"keys":[{"kty":"oct","kid":"…","k":"…"},'
        '{"k" : "…", "kid" : "…", "kty" : "oct"}],"type":"temporary"}',
  ),
  'a web key with no id': (
    '{"k":"$_webKey","kty":"oct"}',
    '{"k":"…","kty":"oct"}',
  ),
  'a web key around another object': (
    '{"kid":"$_webKid","x":{"n":1},"k":"$_webKey"}',
    '{"kid":"…","x":{"n":1},"k":"…"}',
  ),
  'a web key that is cut off at both ends': (
    '"kid":"$_webKid","k":"$_webKey',
    '"kid":"…","k":"…',
  ),
  'a web key in a body inside a body': (
    r'{\"kid\":\"'
        '$_webKid'
        r'\",\"k\":\"'
        '$_webKey'
        r'\"}',
    r'{\"kid\":\"…\",\"k\":\"…\"}',
  ),
  'a web key two bodies deep': (
    r'{\\\"k\\\":\\\"'
        '$_webKey'
        r'\\\",\\\"kid\\\":\\\"'
        '$_webKid'
        r'\\\"}',
    r'{\\\"k\\\":\\\"…\\\",\\\"kid\\\":\\\"…\\\"}',
  ),
  'an encoded web key': (
    '%7B%22kty%22%3A%22oct%22%2C%22kid%22%3A%22$_webKid%22%2C%22k%22%3A%22'
        '$_webKey%22%7D',
    '%7B%22kty%22%3A%22oct%22%2C%22kid%22%3A%22…%22%2C%22k%22%3A%22…%22%7D',
  ),
  'web keys as Dart prints them': (
    '{keys: [{kty: oct, kid: $_webKid, k: $_webKey}], type: temporary}',
    '{keys: [{kty: oct, kid: …, k: …}], type: temporary}',
  ),
  "a key as an extension's link has it": (
    '{"drmKid":"$_webKid","drmKey":"$_webKey"} {kid: $_webKid, key: $_webKey}',
    '{"drmKid":"$_webKid","drmKey":"…"} {kid: …, key: …}',
  ),
  // The players' options, which the short name `key` and the pairs cover.
  'a decryption key': ('decryption_key=$_key', 'decryption_key=$_gone'),
  "a decryption key among mpv's options": (
    '"demuxer-lavf-o=a=b,cenc_decryption_key=$_key,c=d"',
    '"demuxer-lavf-o=a=b,cenc_decryption_key=$_gone,c=d"',
  ),
  'several decryption keys': (
    'decryption_key=$_key:decryption_keys=$_kid=$_key:$_key=$_kid',
    'decryption_key=$_gone',
  ),
  'several decryption keys alone': (
    'cenc_decryption_keys=$_kid=$_key:$_key=$_kid, something went wrong',
    'cenc_decryption_keys=…=…:…=…, something went wrong',
  ),
  'decryption keys in JSON': (
    '{"decryption_key":"$_key","decryption_keys":"$_kid=$_key"}',
    '{"decryption_key":"$_gone","decryption_keys":"…=…"}',
  ),
  'an encoded decryption key': (
    'cenc_decryption_key%3D$_key&n=1',
    'cenc_decryption_key%3D$_gone&n=1',
  ),
};

/// More of [_lines]: what a review found still there (plan 7B, task 7B-2).
const _more = <String, (String, String)>{
  // A value in quotes behind a name that has none.
  'a password with a space in quotes': (
    'login password="$_v and $_v" failed',
    'login password="$_gone" failed',
  ),
  'a token with a comma in quotes': (
    "token='$_v,$_v;$_v&$_v', status 403",
    "token='$_gone', status 403",
  ),
  'a short name with a space in quotes': (
    'pass = "$_v $_v" (3)',
    'pass = "$_gone" (3)',
  ),
  'a value whose closing quote was cut off': (
    'password="$_v $_v',
    'password="$_gone"',
  ),
  // The cookie of a site's session, outside a cookie's header.
  "PHP's session": ('PHPSESSID=$_v; path=/', 'PHPSESSID=$_gone; path=/'),
  "Java's session": ('a JSESSIONID=$_v b', 'a JSESSIONID=$_gone b'),
  "ASP's session": ('ASPSESSIONIDQABCDEFG=$_v', 'ASPSESSIONIDQABCDEFG=$_gone'),
  // Names in one word.
  "our bridge's names": (
    '{"tmdbKey":"$_v","debridKey": "$_v", "n":1}',
    '{"tmdbKey":"$_gone","debridKey": "$_gone", "n":1}',
  ),
  'a key in one word': (
    'accessKey=$_v authkey=$_v passkey=$_v passphrase=$_v tmdbKey=$_v',
    'accessKey=$_gone authkey=$_gone passkey=$_gone passphrase=$_gone '
        'tmdbKey=$_gone',
  ),
  "a service's own headers": (
    'X-Auth: $_v\nX-Session-Id: $_v\nX-Key: $_v\nX-Count: 3',
    'X-Auth: $_gone\nX-Session-Id: $_gone\nX-Key: $_gone\nX-Count: 3',
  ),
  "a service's own headers in a list": (
    '[Accept: */*, X-Key: $_v, X-Auth: $_v]',
    '[Accept: */*, X-Key: $_gone, X-Auth: $_gone]',
  ),
  // Lists and maps behind such a name.
  'several tokens': (
    '{"tokens":["$_v","$_v"],"n":1}',
    '{"tokens":"$_gone","n":1}',
  ),
  'several tokens by name': (
    '{"tokens":{"a":"$_v","b":{"c":"$_v"},"d":"$_v"},"n":1}',
    '{"tokens":$_gone,"n":1}',
  ),
  'one token with its parts': (
    '{"token":{"value":"$_v","expires":5},"n":1}',
    '{"token":$_gone,"n":1}',
  ),
  'several tokens as Dart prints them': (
    '{tokens: {a: $_v, b: $_v}, secrets: [$_v, $_v], n: 1}',
    '{tokens: $_gone, secrets: $_gone, n: 1}',
  ),
  'several tokens, cut off': (
    '{"tokens":{"a":"$_v","b":"$_v',
    '{"tokens":$_gone',
  ),
  'brackets inside the values of a map': (
    '{"tokens":{"a":"x}$_v","b":"]$_v{","c":"$_v"},"n":1}',
    '{"tokens":$_gone,"n":1}',
  ),
  'a bracket inside a value of a list': (
    '{"tokens":["a]$_v","$_v"],"n":1}',
    '{"tokens":"$_gone","n":1}',
  ),
  'a list of texts and maps': (
    '{"tokens":["$_v",{"a":"$_v"},["$_v"],"$_v"],"n":1}',
    '{"tokens":"$_gone","n":1}',
  ),
  'a bracket of the other kind': (
    '{tokens: {a: x]$_v, b: $_v}, n: 1}',
    '{tokens: $_gone, n: 1}',
  ),
  'a value that ends in a backslash, and a bracket after it': (
    r'{"tokens":{"a":"x\\","b":"}'
        '$_v'
        r'"},"n":1}',
    '{"tokens":$_gone,"n":1}',
  ),
  'a quote inside a value, and a bracket after it': (
    r'{"tokens":{"a":"x\"}'
        '$_v'
        r'","b":"'
        '$_v'
        r'"},"n":1}',
    '{"tokens":$_gone,"n":1}',
  ),
  'a map in a text inside a text': (
    r'{"body":"{\"tokens\":{\"a\":\"}\\\"}'
        '$_v'
        r'\"},\"n\":1}"}',
    r'{"body":"{\"tokens\":'
        '$_gone'
        r',\"n\":1}"}',
  ),
  'a quote that never closes in a map': (
    '{"tokens":{"a":"$_v},"n":"$_v"}',
    '{"tokens":$_gone',
  ),
  'names in one word in a map as Dart prints it': (
    '{tmdbKey: $_v, debridKey: $_v, secretKey: $_v, accesskey: $_v, n: 1}',
    '{tmdbKey: $_gone, debridKey: $_gone, secretKey: $_gone, '
        'accesskey: $_gone, n: 1}',
  ),
  'a class as Dart prints it': (
    'Keys(tmdbKey: $_v, n: 1)',
    'Keys(tmdbKey: $_gone, n: 1)',
  ),
  'names in a map as JavaScript prints it': (
    "{ pass: '$_v $_v', tmdbKey: '$_v, $_v', n: 1 }",
    "{ pass: '$_gone', tmdbKey: '$_gone', n: 1 }",
  ),
  // A torrent's hash by the name a debrid service gives it.
  'a hash by its name': (
    '{"hash":"$_hash","files":[1]} hash=$_hash link=$_base32 Hash: $_hash',
    '{"hash":"…","files":[1]} hash=… link=… Hash: …',
  ),
  // Addresses and pairs whose characters are written as numbers.
  'an address with its characters as numbers': (
    r'{"u":"https:\u002F\u002Fa.example\u002F'
        '$_v'
        r'\u002Fb.mp4"}',
    '{"u":"https://a.example/…(2).mp4"}',
  ),
  "an address with HTML's numbers": (
    'href=https:&#x2F;&#47;a.example&#x2F;$_v ok',
    'href=https://a.example/…(1) ok',
  ),
  'pairs with their characters as numbers': (
    r'a\u0026token\u003d'
        '$_v'
        r'\u0026n\u003d1 ann'
        '$_v'
        r'\u0040a.example',
    'a&token=$_gone&n=1 $_gone',
  ),
  'a text inside a text with its quotes as numbers': (
    r'{"b":"{\u0022token\u0022:\u0022'
        '$_v'
        r'\u0022}"}',
    r'{"b":"{\"token\":\"'
        '$_gone'
        r'\"}"}',
  ),
  "an address and a pair with a script's numbers": (
    r'https:\x2F\x2Fa.example\x2F'
        '$_v'
        r' \x22token\x22:\x22'
        '$_v'
        r'\x22',
    r'https://a.example/…(1) \"token\":\"'
        '$_gone'
        r'\"',
  ),
  // Names in one word outside a map, before what looks like a key.
  'a name in one word as a console prints it': (
    'debridKey: made-up-0123 TMDBKey: made-up-0123, RDKey=$_v',
    'debridKey: $_gone TMDBKey: $_gone, RDKey=$_gone',
  ),
  'a passphrase and a passkey as a console prints them': (
    'passphrase: $_v, passkey: "$_v $_v" ok',
    'passphrase: $_gone, passkey: "$_gone" ok',
  ),
  // Lists and maps whose name goes on.
  'a map behind a longer name': (
    '{"tokenInfo":{"a":"$_v"},"n":1} password_list: [$_v, $_v] ok',
    '{"tokenInfo":$_gone,"n":1} password_list: $_gone ok',
  ),
  "a list of torrents' hashes": (
    '{"hashes":["$_hash","$_hash"],"torrentHash":"$_hash"} info_hash=$_hash',
    '{"hashes":"$_gone","torrentHash":"…"} info_hash=…',
  ),
  // A stick or a drive on Linux.
  "a drive's folder": (
    '/media/$_v/Films/a.mkv and /run/media/$_v/Films/a.mkv',
    '~/Films/a.mkv and ~/Films/a.mkv',
  ),
  // Signing in.
  'a code first in a form': ('code=$_v&client_id=5', 'code=$_gone&client_id=5'),
  "a code's verifier": ('code_verifier=$_v n=1', 'code_verifier=… n=1'),
};

/// Lines that say nothing of the kind, and stay.
const _stays = [
  '',
  'monkey=1 turkey=2',
  'code=404',
  'code: ENOENT, errno = 2',
  'session: 12 minutes',
  "'package:a/b.dart': Failed assertion: line 1 pos 2: 'key != null'",
  'if (key == null) return',
  'logicalKey: LogicalKeyboardKey#a1b2c, the cacheKey: not found',
  'commitHash: $_hash, hashes: 3',
  r'C:\xampp\htdocs \x41\x42',
  'SkyStream 3.0.0+120 at 12:30:05.123, media_kit@1.2.3',
  'https://a.example',
  'https://a.example/',
  'Opened https://a.example/…(4).m3u8, https://b.example/….',
  "Failed host lookup: 'films.a.example' (OS Error: x, errno = 7)",
  'address = 127.0.0.1, port = 4444; failed to connect to /192.0.2.7:443',
  'address = null, and connect to the network',
  '/home/grid',
  '/data/user/0/dev.akash.skystream/files/a.db',
  '_HomeState@18311458.build (package:a/b.dart:1:2)',
  '#3  main (package:skystream/main.dart:10:3)',
  'Film: The Key (2024), S1 E2, 100 %',
  'Users / home, and @ alone, a@b',
  '{"type":"token","id":"5"}',
  '["monkey","banana"], "keys":[1,2]',
  r'{\"title\":\"The Key\",\"year\":2020}',
  // A code that is an error's number, and what else looks like a key.
  '{"code":403,"error":"x"} {"code":"ENOENT"}',
  'error code=403',
  'No user code yet, the device code: out of date, user_code == null',
  'urn:btih: is how a magnet names its torrent',
  'commit $_hash, $_hash:$_hash',
  'md5 $_kid, $_kid:12 of 40, $_kid $_key',
  '01234567-89ab-cdef-0123-456789abcdef: 5, $_kid:1234567',
  '01234567-89ab-cdef-0123-456789abcdef: 01234567-89ab-cdef-0123-456789abcdef',
  'a kid: 3 years, and k: 3',
  'a, kid: 3, k: 3',
  'dht: 12 nodes, dht:on',
  '{"k":"v","n":1} {k: 3, n: 1}',
  '[{"kid":"a","alg":"b"},{"k":"c"},{"kty":"d"}]',
  '{"kid":"a","x":{"k":"b"}}',
  '{"token":{},"tokens":[]}',
  'token={}, passwords: [ ], sid={}',
  '{"hash":"$_kid$_key"} digest sha256:$_kid$_key',
  'code=404&retry=1',
  'sorted by itemKey, the monkeyKey: 3',
  '/data/media/0/Films/a.mkv',
  r'C:\u00e9t\u00e9',
  'X-Count: 3, X-Cache: HIT',
];

/// How many milliseconds [work] takes: its first run where that was quick, and
/// the best of five where it wasn't.
int _timed(void Function() work) {
  final once = threadTime(work).inMilliseconds;
  return once < 50 ? once : bestOfFive(work).inMilliseconds;
}

void main() {
  final all = {..._lines, ..._more};
  test('no two of them have one name', () {
    expect(all, hasLength(_lines.length + _more.length));
  });

  for (final MapEntry(key: what, value: (line, left)) in all.entries) {
    test('$what goes', () {
      final clean = cleanForLog(line, home: '/nobody/here');
      expect(clean, left);
      expect(clean, isNot(contains(_v)));
      expect(cleanForLog(clean, home: '/nobody/here'), clean, reason: 'twice');
    });
  }

  test(
    'what stands behind a secret stays, however often a line is cleaned',
    () {
      // The log cleans a line when it is written and again when it is read.
      const behind = 'statusCode=403 HttpException: 502 afterwards';
      for (final (secret, left) in [
        ('token=$_v', 'token=$_gone'),
        ('sid=$_v', 'sid=$_gone'),
        ('ann@mail.example', _gone),
        ('password="$_v $_v"', 'password="$_gone"'),
        ('{"token":"$_v"}', '{"token":"$_gone"}'),
        ('{"tokens":{"a":"$_v"}}', '{"tokens":$_gone}'),
        ('Bearer $_v$_v', 'Bearer $_gone'),
        ('hash=$_hash', 'hash=…'),
      ]) {
        var clean = '$secret $behind';
        for (var i = 0; i < 3; i++) {
          clean = cleanForLog(clean, home: '/nobody/here');
          expect(clean, '$left $behind', reason: '$secret, time ${i + 1}');
        }
      }
      // Of the others some take the whole line. What is left then stays.
      for (final MapEntry(key: what, value: (line, _)) in all.entries) {
        final once = cleanForLog('$line $behind', home: '/nobody/here');
        expect(cleanForLog(once, home: '/nobody/here'), once, reason: what);
      }
    },
  );

  test('a text with every character that could mark a secret', () {
    final marks = String.fromCharCodes([
      for (var unit = 0xFDD0; unit <= 0xFDEF; unit++) unit,
    ]);
    final clean = cleanForLog('$marks token=$_v a', home: '/nobody/here');
    expect(clean, isNot(contains(_v)));
    expect(clean, endsWith('token=$_gone a'));
  });

  test('everything else stays', () {
    for (final line in _stays) {
      expect(cleanForLog(line, home: '/nobody/here'), line);
    }
  });

  test("this computer's own home folder goes wherever it lies", () {
    String clean(String line, String home) => cleanForLog(line, home: home);
    expect(
      clean('/srv/homes/ann/a, /srv/homes/ann', '/srv/homes/ann'),
      '~/a, ~',
    );
    expect(clean('/srv/homes/anna/a', '/srv/homes/ann'), '/srv/homes/anna/a');
    expect(clean('/home/ann', '/home/ann'), '~');
    // On Android it is the top, or nothing.
    expect(clean('/data/a', '/data'), '/data/a');
    expect(clean('/data/a', '/'), '/data/a');
  });

  test("this computer's own home folder goes in every spelling of it", () {
    // Two words, and no `\` behind them: where the name ends, only the folder
    // itself can say.
    const home =
        r'C:\Users\Ann '
        '$_v';
    for (final (line, left) in [
      ("in 'C:\\Users\\Ann $_v'", "in '~'"),
      ('c:\\users\\ann ${_v.toLowerCase()}, x', '~, x'),
      ('open C:/Users/Ann $_v/AppData/a.db', 'open ~/AppData/a.db'),
      ('"C:\\\\Users\\\\Ann $_v"', '"~"'),
      ('file:///C:/Users/Ann%20$_v/a.dart:1:2', 'file:///~/a.dart:1:2'),
    ]) {
      final clean = cleanForLog(line, home: home);
      expect(clean, left);
      expect(cleanForLog(clean, home: home), left, reason: 'twice');
    }
    // Somebody whose name goes on is somebody else, and still a person.
    expect(
      cleanForLog(
        r'C:\Users\Ann '
        '$_v'
        r'x\a',
        home: home,
      ),
      r'~\a',
    );
    // Where big and small letters differ, two folders do.
    expect(cleanForLog('/srv/Ann/a', home: '/srv/ann'), '/srv/Ann/a');
  });

  test('a stack is cleaned as a message is', () {
    const stack =
        'java.io.IOException: https://a.example/$_v/x answered 403\n'
        '\tat a.b.C.d(C.kt:12)\n'
        'Caused by: a.b.E: key=$_v\n'
        '#0      f (file:///Users/$_v/a/lib/b.dart:1:2)';
    expect(
      cleanForLog(stack, home: '/nobody/here'),
      'java.io.IOException: https://a.example/…(2) answered 403\n'
      '\tat a.b.C.d(C.kt:12)\n'
      'Caused by: a.b.E: key=$_gone\n'
      '#0      f (file://~/a/lib/b.dart:1:2)',
    );
  });

  test("a stack's places in the code keep their numbers", () {
    // To the patterns the first two hold a credential and its value.
    const places = [
      '#1      refresh (package:a/token_service.dart:12:3)',
      'package:a/api_key.dart 7:9  load',
      '\tat a.b.Session.key(Session.kt:12)',
    ];
    expect(cleanStackForLog(places.join('\n')), places.join('\n'));
    expect(
      cleanStackForLog(
        '#0      f (file:///Users/$_v/a/lib/b.dart:1:2)\n'
        '#1      g (https://a.example/$_v/main.dart.js:1:2)',
        home: '/nobody/here',
      ),
      '#0      f (file://~/a/lib/b.dart:1:2)\n'
      '#1      g (https://a.example/…(2))',
    );
  });

  test('a stack without names keeps the build and the addresses', () {
    // What a release of Dart 3.14 writes (`--split-debug-info`), as an emulator's
    // log had it; the numbers are made up.
    const stack =
        'Warning: This VM has been configured to produce stack traces that '
        'violate the Dart standard.\n'
        '*** *** *** *** *** *** *** *** *** *** *** *** *** *** *** ***\n'
        'pid: 4321, tid: 4388, name 1.ui\n'
        'os: android arch: arm64 comp: yes sim: no\n'
        "build_id: '$_kid'\n"
        'isolate_dso_base: 7a10000000, vm_dso_base: 0\n'
        'isolate_instructions: 7a10660000, vm_instructions: 0\n'
        '    #00 abs 0000007a10a4c1d8 virt 0000000000a4c1d8 '
        '_kDartSnapshotText+0x3ec1d8\n'
        '<asynchronous suspension>\n'
        '    #01 abs 0000007a10b00010 virt 0000000000b00010 '
        '_kDartSnapshotText+0x4a0010\n';
    expect(cleanStackForLog(stack, home: '/nobody/here'), stack);
    // Read back from the log's file, or quoted in an error, it is a message.
    expect(cleanForLog(stack, home: '/nobody/here'), stack);
  });

  test("a stack's other lines are messages", () {
    expect(
      cleanStackForLog(
        'java.io.IOException: https://a.example/$_v/x answered 403, sid=$_v\n'
        '\tat a.b.C.d(C.kt:12)\n'
        'Caused by: a.b.E: no user $_v@mail.example',
        home: '/nobody/here',
      ),
      'java.io.IOException: https://a.example/…(2) answered 403, sid=$_gone\n'
      '\tat a.b.C.d(C.kt:12)\n'
      'Caused by: a.b.E: no user $_gone',
    );
  });

  test('a message that begins as a place in the code is a message', () {
    expect(cleanStackForLog('at login, password=$_v'), isNot(contains(_v)));
    expect(cleanStackForLog('at login (pass=$_v)'), isNot(contains(_v)));
    // And these are places.
    const places = [
      '    at token_refresh (plugin.js:12:3)',
      'at async Session.token_get (main.js:3)',
      '    at eval (eval at token_x (a.js:1:2), <anonymous>:1:2)',
    ];
    for (final place in places) {
      expect(cleanStackForLog(place), place);
    }
  });

  test(
    "a stack's messages lose the codes, hashes and keys, its places none",
    () {
      expect(
        cleanStackForLog(
          'a.b.E: {"user_code":"$_v"} urn:btih:$_hash $_kid:$_key\n'
          '#1      userCode (package:a/device_code.dart:12:3)\n'
          '\tat a.b.Kid.k(Kid.kt:12)',
        ),
        'a.b.E: {"user_code":"…"} urn:btih:… …:…\n'
        '#1      userCode (package:a/device_code.dart:12:3)\n'
        '\tat a.b.Kid.k(Kid.kt:12)',
      );
    },
  );

  group('in time', () {
    // Each repeated to 100,000 characters: what a pattern starts on and then
    // doesn't find.
    const pieces = [
      'a',
      '%',
      '25',
      '%25',
      '%253',
      'http',
      'http%3A%2F%2F',
      '%3A%2F%2F',
      'https://',
      'https://a/',
      '/',
      r'\',
      '/Users',
      '/Users/',
      '/home/',
      r'C:\Users\',
      'a b',
      '@',
      'a@',
      'a@b.',
      '%40',
      'a%40',
      'a.',
      '.',
      ')',
      'https://a/)',
      'https://a/…(1)&',
      'file://',
      'file:///a?u=',
      '%3Dhttps',
      '%3Dhttps://',
      'address = ',
      'connect to a.',
      'host: a.',
      'host ',
      r'https:\\/',
      r'https:\\/\\/',
      'key',
      'key ',
      'key=',
      'key="',
      '"key"',
      'sid ',
      'sess',
      'session_id',
      'token%22',
      'token&quot;',
      'authorization',
      'authorization ',
      'authorization:"',
      'authorization: a,',
      '"token":',
      '"token":"',
      '"token":["',
      '"token",',
      r'"token\\\\":\\\\"',
      '"token":[ ',
      '"',
      '{pass',
      '{ ',
      'at a ',
      '&code',
      '&',
      '; ',
      'user_code',
      'user_code ',
      'user_code=',
      '"user_code":"',
      'user_code%3D%22',
      'btih:',
      'dht:',
      '01234567-89ab-cdef-',
      'urn%3Abtih%3A',
      '0123456789abcdef',
      '$_kid ',
      '$_kid:',
      '"$_kid":"',
      '$_kid%22%3A%22',
      '{',
      '}',
      '{"kid":"a","k":"b"}',
      '{"kid":"a","k":"b",',
      '{k: 1, ',
      '"k',
      '"k":',
      'kid',
      '%22',
      '%5C',
      '&quot;',
      '&quot;k&quot;:',
      '%7B%22k%22%3A',
      r'\u002F',
      r'\u00',
      r'https:\u002F\u002F',
      '&#',
      '&#x2F;',
      '/media/',
      '/run/media/',
      'aKey',
      'aKey=',
      '"aKey":"',
      'X-',
      'X-a-',
      'X-Auth: ',
      'phpsess',
      'aspsessionid',
      'token:{',
      'tokens:[',
      '"tokens":{',
      '"tokens":{}',
      'token: [ ]',
      'token:["a",',
      r'token:{\"',
      r'token:{"\\',
      '{aKey: ',
      '{pass: "',
      'password="',
      'password= ',
      'hash',
      'hash:',
      'hash="',
      'link=$_kid',
      'code=',
      'code=abcdefgh',
    ];

    test('a line of 100,000 characters, whatever it repeats', () {
      for (final piece in pieces) {
        final line = '${piece * (100000 ~/ piece.length)}!';
        final used = _timed(() => cleanForLog(line, home: '/Users/a'));
        expect(used, lessThan(400), reason: piece);
      }
    });

    test('and each pattern alone', () {
      for (final MapEntry(key: name, value: pattern)
          in debugLogPatterns.entries) {
        for (final piece in pieces) {
          final line = '${piece * (100000 ~/ piece.length)}!';
          final used = _timed(() => pattern.allMatches(line).length);
          expect(used, lessThan(200), reason: '$name: $piece');
        }
      }
    });

    test('an error with a stack of 4,000 characters', () {
      final stack = StringBuffer();
      for (var i = 0; stack.length < 4000; i++) {
        stack.writeln('#$i  _HomeState.build (package:a/home_page.dart:$i:3)');
      }
      final text = '$stack';
      cleanForLog(text);
      final used = bestOfFive(() {
        for (var i = 0; i < 20; i++) {
          cleanForLog(text);
        }
      });
      expect(used.inMicroseconds / 20, lessThan(2000));
    });
  });
}
