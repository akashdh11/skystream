part of 'js_pool_test.dart';

/// The recursion through a bridge channel (Ruling 2D-8): each case is `search`
/// with a spec `<channel>:<period>`, and calls the channel every period
/// levels, 1 being every level.
const _recursionPackage = 'dev.skystream.test.recursion';
const _recursionScript = r'''
function search(spec, cb) {
  var parts = spec.split(':');
  var channel = parts[0];
  var period = Number(parts[1]);
  var depth = 0;
  function down(n) {
    depth = n;
    if (period > 0 && n % period === 0) {
      if (channel === 'console') console.log('level ' + n);
      else if (channel === 'preference') getPreference('level');
      else nativeMd5('level ' + n);
    }
    return down(n + 1) + 1;
  }
  try { down(0); } catch (e) { throw new Error(String(e) + ' at depth ' + depth); }
}
function getHome(cb) { cb({ success: true, data: {} }); }
''';

/// The recursion's cases, as the final review named them: a channel call at
/// every level, every 100 levels and every 400 levels, and `console.log`
/// every 200. Those periods are out of the [_hostLibraryDepth] levels the
/// optimised host library reaches. A debug build's QuickJS is unoptimised, so
/// its recursion ends far sooner (about 50 levels on macOS), and a period of
/// 100 would call its channel only at level 0. So each period is scaled to
/// the depth a plain recursion reaches on the device, and is at least 1.
const _recursionCases = [
  ('md5', 1),
  ('preference', 100),
  ('md5', 400),
  ('console', 200),
];

/// The levels a plain recursion reaches on the host library, which the
/// periods in [_recursionCases] are out of.
const _hostLibraryDepth = 459;

/// The package of one empty export: the first time's baseline, registered
/// with the runtime as the template and the synthetic plugins are.
const _emptyPackage = 'dev.skystream.test.empty';
const _emptyScript = '''
function getHome(cb) { cb({ success: true, data: {} }); }
''';

/// The runaway: a getHome that never returns.
const _runawayPackage = 'dev.skystream.test.runaway';
const _runawayScript = '''
function getHome(cb) { while (true) {} }
''';

/// The package of one empty export that the runaway test opens beside the
/// runaway, on the same worker.
const _neighbourPackage = 'dev.skystream.test.neighbour';
