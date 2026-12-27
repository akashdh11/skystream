// Rows the Nuvio redaction tables share: the console's order
// (nuvio_secrets_test.dart), real QuickJS (nuvio_environment_test.dart) and a
// failure's text (nuvio_runtime_test.dart). Each is a settings text, a line a
// scraper logs or throws, and the value that must not reach the log.

/// Re-check 7's rows (Ruling 2E-85): a settings text, a space, then a
/// credential's name ending in `=` with its value right after it, `=>`
/// among them; a scheme word as the setting, with a token holding no
/// credential's word and each separator after it (the gap); and a setting
/// that is a whole cookie's name, against a cookie header's second pair, an
/// unclosed quoted value and a `'='` value; and a setting that is a
/// Cloudflare cookie's name in a cookie record (Ruling 2E-86). Then
/// re-check 8's (Ruling 2E-88): a header's name that ends in a scheme word
/// after a setting, and a setting that is the cookie word in a plural or
/// suffixed cookie name.
const kRecheck7Rows = [
  ('alice123', 'login alice123 password="hunter2xyz"', 'hunter2xyz'),
  ('alice123', "login alice123 password='hunter2xyz'", 'hunter2xyz'),
  (
    'alice123',
    'login alice123 access_token="ya29SECRETVALUE"',
    'ya29SECRETVALUE',
  ),
  (
    'alice123',
    'login alice123 refresh_token=>SECRETVALUE12345',
    'SECRETVALUE12345',
  ),
  ('alice123', 'login alice123 api_key={SECRETVALUE12345}', 'SECRETVALUE12345'),
  ('Bearer', 'Authorization: Bearer Q1A2B3C4D5E6F7A8: x', 'Q1A2B3C4D5E6F7A8'),
  ('Bearer', 'Authorization: Bearer Q1A2B3C4D5E6F7A8 : x', 'Q1A2B3C4D5E6F7A8'),
  ('Bearer', 'Authorization: Bearer Q1A2B3C4D5E6F7A8 = x', 'Q1A2B3C4D5E6F7A8'),
  ('Bearer', 'Bearer Q1A2B3C4D5E6F7A8": x', 'Q1A2B3C4D5E6F7A8'),
  ('Bearer', 'Bearer access_token: SECRETVALUE12345', 'SECRETVALUE12345'),
  (
    'session_cookie',
    'session_cookie=a1b2c3; b=SESSION987654321',
    'SESSION987654321',
  ),
  (
    'session_cookie',
    '{"session_cookie":"SESSION123456789 and more',
    'SESSION123456789',
  ),
  ('session_cookie', "session_cookie'='SESSION123456789'", 'SESSION123456789'),
  (
    'cf_clearance',
    'cf_clearance=a1b2c3; b=SESSION987654321',
    'SESSION987654321',
  ),
  (
    'cf_clearance',
    '{"cf_clearance":"SESSION123456789 and more',
    'SESSION123456789',
  ),
  ('cf_clearance', "cf_clearance'='SESSION123456789'", 'SESSION123456789'),
  ('cookie', 'cookie=a1b2c3; b=SESSION987654321', 'SESSION987654321'),
  ('cookie', '{"cookie":"SESSION123456789 and more', 'SESSION123456789'),
  ('cookie', "cookie'='SESSION123456789'", 'SESSION123456789'),
  // Ruling 2E-86: a setting that is a Cloudflare cookie's name, in each of a
  // cookie record's four forms.
  (
    'cf_clearance',
    '{"name":"cf_clearance","value":"SESSION123456789"}',
    'SESSION123456789',
  ),
  (
    'cf_clearance',
    '{"value":"SESSION123456789","name":"cf_clearance"}',
    'SESSION123456789',
  ),
  (
    'cf_clearance',
    'Cookie(name=cf_clearance, value=SESSION123456789)',
    'SESSION123456789',
  ),
  (
    'cf_clearance',
    '{n: cf_clearance, v: SESSION123456789}',
    'SESSION123456789',
  ),
  (
    '__cf_bm',
    '{"name":"__cf_bm","value":"SESSION123456789"}',
    'SESSION123456789',
  ),
  (
    '__cf_bm',
    '{"value":"SESSION123456789","name":"__cf_bm"}',
    'SESSION123456789',
  ),
  (
    '__cf_bm',
    'Cookie(name=__cf_bm, value=SESSION123456789)',
    'SESSION123456789',
  ),
  ('__cf_bm', '{n: __cf_bm, v: SESSION123456789}', 'SESSION123456789'),
  // Ruling 2E-88: `console.log(user, 'X-Plex-Token', token)`, a token the
  // scrub cannot know (form a); `user + ' xy.Basic =' + token` (form b);
  // and the cookie word as the setting, in a plural or suffixed name.
  (
    'alice123',
    'alice123 X-Plex-Token 9a8b7c6d5e4f3a2b1c0d',
    '9a8b7c6d5e4f3a2b1c0d',
  ),
  ('alice123', 'alice123 xy.Basic =SECRETVALUE12345', 'SECRETVALUE12345'),
  (
    'cookie',
    'cookies: a=SESSION123456789; b=SESSION987654321',
    'SESSION987654321',
  ),
  (
    'cookie',
    '{"cookies":"SESSION123456789; b=SESSION987654321"}',
    'SESSION987654321',
  ),
  (
    'Cookie',
    'Set-Cookie2: a=SESSION123456789; b=SESSION987654321',
    'SESSION987654321',
  ),
];
