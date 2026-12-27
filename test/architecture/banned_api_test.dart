import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/banned_api_rules.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

// The two tables below are data, one case to a line. `dart format` would break
// every case into six lines.
// dart format off

const _cases = <(String rule, String path, String code, int hits)>[
  ('backdrop-filter', 'lib/app/a.dart', 'Widget f() => BackdropFilter(filter: x, child: y);', 1),
  ('backdrop-filter', 'lib/app/a.dart', "// BackdropFilter\nconst s = 'BackdropFilter';", 0),
  ('image-filter-blur', 'lib/app/a.dart', "import 'dart:ui' as ui;\nfinal f = ui.ImageFilter.blur(sigmaX: 2);", 1),
  ('shader-mask', 'packages/nightfall/lib/src/kit/a.dart', 'Widget f() => ShaderMask(shaderCallback: s, child: c);', 1),
  ('animated-opacity', 'lib/app/a.dart', 'Widget f() => AnimatedOpacity(opacity: 1, duration: d, child: c);', 1),
  ('opacity-not-literal', 'lib/app/a.dart', 'Widget f(Animation<double> a) => Opacity(opacity: a.value, child: c);', 1),
  ('opacity-not-literal', 'lib/app/a.dart', 'Widget f() => const Opacity(opacity: 0.5, child: c);', 0),
  ('network-image', 'lib/features/home/presentation/a.dart', "Widget f() => Image.network('u');", 1),
  ('network-image', 'packages/nightfall/lib/src/artwork/nf_artwork.dart', 'final p = CachedNetworkImageProvider(u);', 0),
  ('media-query-of', 'lib/app/a.dart', 'Size f(BuildContext c) => MediaQuery.of(c).size;', 1),
  ('media-query-of', 'lib/app/a.dart', 'Size f(BuildContext c) => MediaQuery.sizeOf(c);', 0),
  ('raw-overlay', 'lib/features/home/presentation/a.dart', 'void f(BuildContext c) => showDialog<void>(context: c, builder: b);', 1),
  ('raw-overlay', 'lib/app/a.dart', 'void f(ScaffoldMessengerState m) => m.showSnackBar(s);', 1),
  ('raw-overlay', 'packages/nightfall/lib/src/overlays/dialog.dart', 'void f(BuildContext c) => showGeneralDialog<void>(context: c, pageBuilder: b);', 0),
  ('provider-in-widget-file', 'lib/features/home/presentation/a.dart',
      '@riverpod\nint n(Ref ref) => 1;\nclass W extends StatelessWidget { Widget build(BuildContext c) => w; }', 1),
  ('provider-in-widget-file', 'lib/features/home/application/a.dart', '@riverpod\nint n(Ref ref) => 1;', 0),
  ('timer-periodic-in-state', 'lib/features/home/presentation/a.dart',
      'class _S extends State<W> { void initState() { Timer.periodic(d, (_) {}); } }', 1),
  ('timer-periodic-in-state', 'lib/app/background/a.dart', 'class Poller { void start() { Timer.periodic(d, (_) {}); } }', 0),
  ('feature-singleton', 'lib/features/home/application/a.dart', 'final c = Clearance.instance;', 1),
  ('feature-singleton', 'lib/features/home/presentation/a.dart', 'void f() => WidgetsBinding.instance.addPostFrameCallback(cb);', 0),
  ('feature-singleton', 'lib/app/composition.dart', 'final c = Clearance.instance;', 0),
  ('hero', 'lib/app/a.dart', "Widget f() => Hero(tag: 't', child: c);", 1),
  ('ink-sparkle', 'packages/nightfall/lib/src/theme/a.dart', 'final f = InkSparkle.splashFactory;', 1),
  ('stretch-overscroll', 'lib/app/a.dart', 'const p = BouncingScrollPhysics();', 1),
  ('precache-image', 'lib/app/a.dart', 'Future<void> f(BuildContext c) => precacheImage(p, c);', 1),
  ('precache-artwork', 'lib/features/home/presentation/a.dart', 'Future<void> f(BuildContext c) => precacheArtwork(c, url: u, kind: k, size: s);', 1),
  ('precache-artwork', 'packages/nightfall/lib/src/kit/hero/nf_hero.dart', 'Future<void> f(BuildContext c) => precacheArtwork(c, url: u, kind: k, size: s);', 0),
  ('precache-artwork', 'packages/nightfall/lib/src/kit/hero/nf_hero_queue.dart', 'Future<void> f(BuildContext c) => precacheArtwork(c, url: u, kind: k, size: s);', 1),
  ('removed-package', 'lib/app/a.dart', "import 'package:flutter_hooks/flutter_hooks.dart';", 1),
  ('scaffold', _screen, 'Widget f() => Scaffold(body: b);', 1),
  ('scaffold', 'lib/app/shell/app_shell.dart', 'Widget f() => Scaffold(body: b);', 0),
  ('scaffold', _kit, 'Widget f() => Scaffold(body: b);', 1),
  ('dropdown-menu', _screen, 'Widget f() => DropdownMenu<int>(dropdownMenuEntries: e);', 1),
  ('raw-page-route', _screen, 'Route<void> r() => MaterialPageRoute<void>(builder: b);', 1),
  ('raw-page-route', _logic, 'final r = CupertinoPageRoute<void>(builder: b);', 1),
  ('raw-page-route', 'lib/app/bootstrap/startup_failure_app.dart', 'final r = PageRouteBuilder<void>(pageBuilder: b);', 0),
];

// Paths for the cases below. A rule that skips a folder is tried inside it, and
// in a folder that only starts with the same letters.
const _app = 'lib/app/a.dart';
const _screen = 'lib/features/home/presentation/a.dart';
const _logic = 'lib/features/home/application/a.dart';
const _kit = 'packages/nightfall/lib/src/kit/a.dart';
const _artwork = 'packages/nightfall/lib/src/artwork/a.dart';
const _overlays = 'packages/nightfall/lib/src/overlays/a.dart';
const _theme = 'packages/nightfall/lib/src/theme/a.dart';
const _titleBar = 'lib/app/shell/desktop_title_bar.dart';
const _player = 'lib/features/player/';

/// The forms the cases above leave out, a rule and a direction at a time: a
/// name behind an import prefix, with `const` or `new`, torn off, in a comment,
/// inside another call, a look-alike name, an exempt folder and its neighbour.
/// The last column names the form for the test report.
final _moreCases = <(String rule, String path, String code, int hits, String form)>[
  // backdrop-filter
  ('backdrop-filter', _app, 'Widget f() => ui.BackdropFilter(filter: x);', 1, 'behind an import prefix'),
  ('backdrop-filter', _app, 'Widget f() => const BackdropFilter(filter: x);', 1, 'with const'),
  ('backdrop-filter', _app, 'class B extends BackdropFilter {}', 1, 'as a supertype'),
  ('backdrop-filter', _app, 'BackdropFilter? last;', 1, 'as a variable type'),
  ('backdrop-filter', _app, '/// Unlike [BackdropFilter], this is solid.\nclass A {}', 0, 'in a doc comment'),
  ('backdrop-filter', _app, "import 'a.dart' show BackdropFilter;\nimport 'b.dart' hide BackdropFilter;", 0, 'in show and hide lists'),
  ('backdrop-filter', _app, 'Widget f() => MyBackdropFilter();', 0, 'a longer name'),
  ('backdrop-filter', _artwork, 'Widget f() => BackdropFilter(filter: x);', 1, 'an exempt folder exempts its own rules only'),

  // image-filter-blur
  ('image-filter-blur', _app, 'final f = ImageFilter.blur(sigmaX: 2);', 1, 'without a prefix'),
  ('image-filter-blur', _app, 'final f = const ui.ImageFilter.blur(sigmaX: 2);', 1, 'with const and a prefix'),
  ('image-filter-blur', _app, 'final f = new ImageFilter.blur(sigmaX: 2);', 1, 'with new'),
  ('image-filter-blur', _app, 'final f = ImageFilter.blur;', 1, 'torn off'),
  ('image-filter-blur', _app, 'final f = ui.ImageFilter.blur;', 1, 'torn off behind a prefix'),
  ('image-filter-blur', _app, 'final f = ImageFilter.matrix(m);', 0, 'another constructor'),
  ('image-filter-blur', _app, "// ImageFilter.blur(sigmaX: 2)\nconst s = 'ImageFilter.blur(';", 0, 'in a comment and a string'),
  ('image-filter-blur', _app, 'Widget f() => ImageFiltered(imageFilter: .blur(sigmaX: 2), child: c);', 1, 'a dot shorthand'),
  ('image-filter-blur', _app, 'final ImageFilter f = const .blur(sigmaX: 2);', 1, 'a const dot shorthand'),
  ('image-filter-blur', _app, 'final f = .blur;', 0, 'a dot shorthand with no call reads a getter or an enum value'),
  ('image-filter-blur', _app, 'final ImageFilter f = .matrix(m);', 0, 'another dot shorthand'),

  // shader-mask
  ('shader-mask', _app, 'Widget f() => ui.ShaderMask(shaderCallback: s, child: c);', 1, 'behind an import prefix'),
  ('shader-mask', _app, "// ShaderMask\nconst s = 'ShaderMask';", 0, 'in a comment and a string'),
  ('shader-mask', _app, 'Widget f() => ShaderMaskLayer();', 0, 'a longer name'),

  // animated-opacity
  ('animated-opacity', _app, 'Widget f() => SliverAnimatedOpacity(opacity: o, duration: d, sliver: s);', 1, 'the sliver form'),
  ('animated-opacity', _app, 'Widget f(Animation<double> a) => FadeTransition(opacity: a, child: c);', 0, 'FadeTransition, the replacement'),

  // opacity-not-literal
  ('opacity-not-literal', _app, 'Widget f() => const Opacity(opacity: a.value, child: c);', 1, 'const does not make a value a literal'),
  ('opacity-not-literal', _app, 'Widget f() => new Opacity(opacity: a.value, child: c);', 1, 'with new'),
  ('opacity-not-literal', _app, 'Widget f() => ui.Opacity(opacity: a.value, child: c);', 1, 'behind an import prefix'),
  ('opacity-not-literal', _app, 'Widget f() => Opacity.new(opacity: a.value, child: c);', 1, 'the .new form'),
  ('opacity-not-literal', _app, 'Widget f() => SliverOpacity(opacity: o, sliver: s);', 1, 'the sliver form'),
  ('opacity-not-literal', _app, 'Widget f() => Opacity(child: c, opacity: kDim);', 1, 'a named constant, opacity last'),
  ('opacity-not-literal', _app, 'Widget f() => Opacity(opacity: 0.5, child: Opacity(opacity: x, child: c));', 1, 'a nested Opacity is read too'),
  ('opacity-not-literal', _app, 'Widget f() => Opacity(opacity: 1, child: c);', 0, 'an int literal'),
  ('opacity-not-literal', _app, 'Widget f() => Opacity(opacity: .5, child: c);', 0, 'a double literal'),
  ('opacity-not-literal', _app, 'Widget f() => Opacity(opacity: 0.5, child: Foo(opacity: x));', 0, "another widget's opacity is not the Opacity's"),
  ('opacity-not-literal', _app, 'Widget f(Animation<double> a) => FadeTransition(opacity: a, child: c);', 0, 'FadeTransition, the replacement'),

  // network-image
  ('network-image', _app, "Widget f() => new Image.network('u');", 1, 'Image.network with new'),
  ('network-image', _app, "Widget f() => w.Image.network('u');", 1, 'Image.network behind a prefix'),
  ('network-image', _app, 'final b = Image.network;', 1, 'Image.network torn off'),
  ('network-image', _app, "Widget f() => Image(image: NetworkImage('u'));", 1, 'NetworkImage'),
  ('network-image', _app, 'Widget f() => CachedNetworkImage(imageUrl: u);', 1, 'CachedNetworkImage'),
  ('network-image', _app, 'final p = CachedNetworkImageProvider(u);', 1, 'CachedNetworkImageProvider outside the artwork folder'),
  ('network-image', _app, 'Widget f() => FadeInImage.memoryNetwork(placeholder: b, image: u);', 1, 'FadeInImage'),
  ('network-image', _app, 'Widget f() => new FadeInImage.memoryNetwork(placeholder: b, image: u);', 1, 'FadeInImage with new and a named constructor'),
  ('network-image', _app, "Widget f() => Image.asset('a');", 0, 'Image.asset'),
  ('network-image', _app, 'Widget f() => Image.memory(b);', 0, 'Image.memory'),
  ('network-image', _artwork, "Widget f() => Image.network('u');", 0, 'Image.network in the artwork folder'),
  ('network-image', _artwork, 'Widget f() => FadeInImage(placeholder: p, image: i);', 0, 'FadeInImage in the artwork folder'),
  ('network-image', 'packages/nightfall/lib/src/artwork_old/a.dart', 'final p = NetworkImage(u);', 1, 'a folder whose name only starts the same'),
  ('network-image', _kit, 'final p = NetworkImage(u);', 1, 'nightfall outside the artwork folder'),
  ('network-image', _app, "final Image img = .network('u');", 1, 'a dot shorthand'),
  ('network-image', _app, "Widget f() => Frame(image: .network('u'));", 1, 'a dot shorthand in an argument'),
  ('network-image', _app, "final Image img = .asset('a');", 0, 'another dot shorthand'),
  ('network-image', _artwork, "final Image img = .network('u');", 0, 'a dot shorthand in the artwork folder'),
  ('network-image', _app, 'Mode m = .network;', 0, 'an enum value named network'),

  // media-query-of
  ('media-query-of', _app, 'EdgeInsets f(BuildContext c) => MediaQuery.maybeOf(c)!.padding;', 1, 'maybeOf'),
  ('media-query-of', _app, 'Size f(BuildContext c) => w.MediaQuery.of(c).size;', 1, 'behind an import prefix'),
  ('media-query-of', _app, 'final q = MediaQuery.of;', 1, 'torn off'),
  ('media-query-of', _app, 'EdgeInsets f(BuildContext c) => MediaQuery.paddingOf(c);', 0, 'paddingOf'),
  ('media-query-of', _app, 'Size? f(BuildContext c) => MediaQuery.maybeSizeOf(c);', 0, 'maybeSizeOf'),
  ('media-query-of', _app, '/// Reads [MediaQuery.of] once.\nclass A {}', 0, 'in a doc comment'),
  // The exemptions are single files: the title bar rebuilds the media whole (1E Ruling 11), as the scope over the app
  // (plan 7C, R2) and the player's TvLookScale, KeptInsets and PartyRoom do.
  ('media-query-of', 'lib/app/desktop/system_access_scope.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 0, 'the scope over the app, which rebuilds the media whole'),
  ('media-query-of', 'lib/app/keyboard_inset_guard.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 0, 'the guard over the app, which rebuilds the media whole'),
  ('media-query-of', 'lib/app/desktop/system_access.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 1, 'the file beside it'),
  ('media-query-of', _titleBar, 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 0, 'the title bar, which rebuilds the media whole'),
  ('media-query-of', _titleBar, 'MediaQueryData? f(BuildContext c) => MediaQuery.maybeOf(c);', 0, 'maybeOf in the title bar'),
  ('media-query-of', 'lib/app/shell/app_shell.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 1, 'the title bar\'s neighbour in its folder'),
  ('media-query-of', 'lib/app/shell/desktop_title_bar_old.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 1, 'a file whose name only starts the same'),
  ('backdrop-filter', _titleBar, 'Widget f() => BackdropFilter(filter: x);', 1, 'the title bar is exempt from the media rule only'),
  ('media-query-of', '${_player}presentation/screen/tv_look_scale.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 0, "the player's TvLookScale"),
  ('media-query-of', '${_player}presentation/screen/kept_insets.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 0, "the player's KeptInsets"),
  ('media-query-of', '${_player}presentation/screen/party/party_room.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 0, "the player's PartyRoom"),
  ('media-query-of', '${_player}presentation/screen/player_screen.dart', 'MediaQueryData f(BuildContext c) => MediaQuery.of(c);', 1, "its neighbour in the player's folder"),

  // raw-overlay
  for (final name in ['showDialog', 'showModalBottomSheet', 'showGeneralDialog', 'showBottomSheet', 'showMenu', 'showAdaptiveDialog', 'showCupertinoDialog', 'showCupertinoModalPopup', 'showSearch', 'showDatePicker', 'showDateRangePicker', 'showTimePicker', 'showAboutDialog', 'showCupertinoSheet'])
    ('raw-overlay', _app, 'void f(BuildContext c) => $name<void>(context: c);', 1, name),
  ('raw-overlay', _app, 'void f(BuildContext c) => ScaffoldMessenger.of(c).showMaterialBanner(b);', 1, 'showMaterialBanner after a call'),
  ('raw-overlay', _app, 'void f(ScaffoldMessengerState? m) => m?.showMaterialBanner(b);', 1, 'showMaterialBanner, null-aware'),
  for (final name in ['showDatePicker', 'showDateRangePicker', 'showTimePicker', 'showAboutDialog', 'showCupertinoSheet'])
    ('raw-overlay', _overlays, 'void f(BuildContext c) => $name<void>(context: c);', 0, '$name in the overlays folder'),
  ('raw-overlay', _overlays, 'void f(ScaffoldMessengerState m) => m.showMaterialBanner(b);', 0, 'showMaterialBanner in the overlays folder'),
  // The routes those functions push, pushed by hand.
  for (final route in ['DialogRoute', 'CupertinoDialogRoute', 'RawDialogRoute', 'ModalBottomSheetRoute']) ...[
    ('raw-overlay', _app, 'void f(NavigatorState n) => n.push($route<void>(context: c, builder: b));', 1, '$route as a constructor'),
    ('raw-overlay', _app, 'void f(NavigatorState n) => n.push(m.$route<void>(context: c, builder: b));', 1, '$route behind an import prefix'),
    ('raw-overlay', _app, 'class R extends $route<void> {}', 1, '$route as a type'),
    ('raw-overlay', _overlays, 'Route<void> f(BuildContext c) => $route<void>(context: c, builder: b);', 0, '$route as a constructor in the overlays folder'),
    ('raw-overlay', _overlays, 'class R extends $route<void> {}', 0, '$route as a type in the overlays folder'),
  ],
  ('raw-overlay', _app, 'void f(NavigatorState n) => n.push(MaterialPageRoute<void>(builder: b));', 0, 'a page route opens no overlay'),
  ('raw-overlay', _app, 'void f(NavigatorState n) => n.push(NfDialogRoute<void>(builder: b));', 0, 'a longer route name'),
  ('raw-overlay', _app, 'void f(BuildContext c) => m.showDialog<void>(context: c, builder: b);', 1, 'behind an import prefix'),
  ('raw-overlay', _app, 'void f(BuildContext c) => Scaffold.of(c).showBottomSheet(b);', 1, 'the Scaffold method'),
  ('raw-overlay', _app, 'void f(BuildContext c) => ScaffoldMessenger.of(c).showSnackBar(s);', 1, 'showSnackBar after a call'),
  ('raw-overlay', _app, 'void f(ScaffoldMessengerState? m) => m?.showSnackBar(s);', 1, 'showSnackBar, null-aware'),
  ('raw-overlay', _app, 'void f(ScaffoldMessengerState m) => m..showSnackBar(s);', 1, 'showSnackBar in a cascade'),
  ('raw-overlay', _app, 'void f(BuildContext c) => showNfDialog<void>(c, builder: b);', 0, "the kit's presenter"),
  ('raw-overlay', _app, 'void f(BuildContext c) => NfToasts.of(c).show(t);', 0, "the kit's toasts"),
  ('raw-overlay', _app, 'Widget f(bool showMenu) => showMenu ? a : b;', 0, 'a variable named like an overlay function is no call'),
  ('raw-overlay', _overlays, 'void f(ScaffoldMessengerState m) => m.showSnackBar(s);', 0, 'showSnackBar in the overlays folder'),
  ('raw-overlay', 'packages/nightfall/lib/src/overlays_old/a.dart', 'void f(BuildContext c) => showDialog<void>(context: c);', 1, 'a folder whose name only starts the same'),

  // provider-in-widget-file
  for (final provider in ['Provider', 'FutureProvider', 'StreamProvider', 'NotifierProvider', 'AsyncNotifierProvider', 'StreamNotifierProvider', 'StateProvider', 'StateNotifierProvider', 'ChangeNotifierProvider'])
    ('provider-in-widget-file', _screen, 'final p = $provider<int>(f);\nclass W extends StatelessWidget {}', 1, provider),
  for (final widget in ['StatelessWidget', 'StatefulWidget', 'ConsumerWidget', 'ConsumerStatefulWidget', 'State<W>', 'ConsumerState<W>'])
    ('provider-in-widget-file', _screen, '@riverpod\nint n(Ref ref) => 1;\nclass W extends $widget {}', 1, 'next to a class extending $widget'),
  ('provider-in-widget-file', _screen, 'final p = Provider.autoDispose<int>(f);\nclass W extends StatelessWidget {}', 1, '.autoDispose'),
  ('provider-in-widget-file', _screen, 'final p = FutureProvider.family<int, String>(f);\nclass W extends StatelessWidget {}', 1, '.family'),
  ('provider-in-widget-file', _screen, 'final p = Provider.autoDispose.family<int, String>(f);\nclass W extends StatelessWidget {}', 1, '.autoDispose.family'),
  ('provider-in-widget-file', _screen, 'final p = r.NotifierProvider<N, int>(N.new);\nclass W extends StatelessWidget {}', 1, 'behind an import prefix'),
  ('provider-in-widget-file', _screen, 'final p = r.Provider.autoDispose.family<int, String>(f);\nclass W extends StatelessWidget {}', 1, 'behind an import prefix, with .autoDispose.family'),
  ('provider-in-widget-file', _screen, 'final p = new Provider<int>(f);\nclass W extends StatelessWidget {}', 1, 'with new'),
  ('provider-in-widget-file', _screen, '@Riverpod(keepAlive: true)\nclass N extends Notifier<int> {}\nclass W extends StatelessWidget {}', 1, '@Riverpod(...) on a class'),
  ('provider-in-widget-file', _screen, '@r.riverpod\nint n(Ref ref) => 1;\nclass W extends StatelessWidget {}', 1, '@riverpod behind an import prefix'),
  ('provider-in-widget-file', _screen, 'final a = Provider<int>(f), b = 1;\nclass W extends StatelessWidget {}', 1, 'one of two variables'),
  ('provider-in-widget-file', _screen, '@riverpod\nint a(Ref ref) => 1;\n@riverpod\nint b(Ref ref) => 2;\nclass W extends StatelessWidget {}', 2, 'one violation per provider'),
  ('provider-in-widget-file', _screen, 'final s = ProviderScope(child: c);\nclass W extends StatelessWidget {}', 0, 'ProviderScope is no provider'),
  ('provider-in-widget-file', _screen, 'final p = Provider<int>(f);\nclass N extends Notifier<int> {}', 0, 'a class that is no widget'),
  ('provider-in-widget-file', _screen, '@immutable\nclass W extends StatelessWidget {}', 0, 'another annotation'),
  ('provider-in-widget-file', _screen, 'final w = Widget(x);\nclass W extends StatelessWidget {}', 0, 'a variable that is no provider'),

  // timer-periodic-in-state
  ('timer-periodic-in-state', _screen, 'class _S extends ConsumerState<W> { void f() { Timer.periodic(d, (_) {}); } }', 1, 'ConsumerState'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> { void f() { async.Timer.periodic(d, (_) {}); } }', 1, 'behind an import prefix'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> { void f() { final t = Timer.periodic; } }', 1, 'torn off'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> { void f() { Timer.periodic(a, (_) {}); Timer.periodic(b, (_) {}); } }', 2, 'every call counts'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> { void f() { Timer(d, cb); Timer.run(cb); Stream.periodic(d); } }', 0, 'Timer.run and Stream.periodic'),
  ('timer-periodic-in-state', _screen, 'class A { void f() { Timer.periodic(d, cb); } }\nclass _S extends State<W> {}', 0, 'a class before the State'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> {}\nclass A { void f() { Timer.periodic(d, cb); } }', 0, 'a class after the State'),
  ('timer-periodic-in-state', _screen, 'void f() { Timer.periodic(d, cb); }\nclass _S extends State<W> {}', 0, 'a top-level function before the State'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> {}\nvoid f() { Timer.periodic(d, cb); }', 0, 'a top-level function after the State'),
  ('timer-periodic-in-state', _screen, 'class W extends StatefulWidget { void f() { Timer.periodic(d, cb); } }', 0, 'the widget class, not its State'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> { late final Timer t = .periodic(d, cb); }', 1, 'a dot shorthand'),
  ('timer-periodic-in-state', _screen, 'class _S extends ConsumerState<W> { void f() { final Timer t = .periodic(d, cb); } }', 1, 'a dot shorthand in a ConsumerState'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> { void f() { final Timer t = const .periodic(d, cb); } }', 1, 'a const dot shorthand'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> { late final Duration d = .zero; }', 0, 'another dot shorthand'),
  ('timer-periodic-in-state', _screen, 'class _S extends State<W> { Cadence c = .periodic; }', 0, 'an enum value named periodic'),
  ('timer-periodic-in-state', _screen, 'class A { late final Timer t = .periodic(d, cb); }', 0, 'a dot shorthand outside a State'),
  ('timer-periodic-in-state', _screen, 'final Timer t = .periodic(d, cb);', 0, 'a top-level dot shorthand'),

  // feature-singleton
  ('feature-singleton', _logic, 'final c = ui.Clearance.instance;', 1, 'behind an import prefix'),
  ('feature-singleton', _logic, 'final c = _Cache.instance;', 1, 'a private class'),
  ('feature-singleton', _logic, 'void f() => Clearance.instance.clear();', 1, 'a member called on it'),
  ('feature-singleton', _logic, 'final c = GetIt.instance<Clearance>();', 1, 'called as a function'),
  ('feature-singleton', _logic, 'int f(Clearance c) => c.instance;', 0, 'a member of an object'),
  ('feature-singleton', _logic, 'final c = Clearance.instances;', 0, 'another member'),
  for (final binding in ['WidgetsBinding', 'SchedulerBinding', 'ServicesBinding', 'RendererBinding', 'PaintingBinding', 'GestureBinding', 'SemanticsBinding', 'FocusManager', 'HardwareKeyboard', 'PlatformDispatcher'])
    ('feature-singleton', _logic, 'final b = $binding.instance;', 0, binding),
  ('feature-singleton', _logic, 'final d = ui.PlatformDispatcher.instance;', 0, 'a Flutter binding behind a prefix'),
  ('feature-singleton', _logic, '/// Replaces [Clearance.instance].\nclass A {}', 0, 'in a doc comment'),
  ('feature-singleton', 'lib/common/a.dart', 'final c = Clearance.instance;', 0, 'lib/common is outside lib/features'),
  ('feature-singleton', 'packages/sky_data/lib/src/a.dart', 'final c = Clearance.instance;', 0, 'a package is outside lib/features'),
  ('feature-singleton', _logic, 'final Clearance c = .instance;', 1, 'a dot shorthand'),
  ('feature-singleton', _logic, 'final Clearance c = .instance();', 1, 'a dot shorthand called'),
  ('feature-singleton', _logic, 'final int v = .instance.value;', 1, 'a dot shorthand with a member read off it'),
  ('feature-singleton', _logic, 'final Clearance c = .instances;', 0, 'another dot shorthand'),
  ('feature-singleton', 'lib/common/a.dart', 'final Clearance c = .instance;', 0, 'a dot shorthand outside lib/features'),
  ('feature-singleton', '${_player}domain/stream_resolver.dart', 'final c = Clearance.instance;', 0, "the player's functions about a link"),
  ('feature-singleton', '${_player}domain/clear_key.dart', 'final c = Clearance.instance;', 1, 'their neighbour in the folder'),

  // hero
  ('hero', _app, "Widget f() => const Hero(tag: 't', child: c);", 1, 'with const'),
  ('hero', _app, "Widget f() => w.Hero(tag: 't', child: c);", 1, 'behind an import prefix'),
  ('hero', _app, 'Hero? flight;', 1, 'as a variable type'),
  ('hero', _app, 'final b = Hero.defaultFlightShuttleBuilder;', 1, 'through a static member'),
  ('hero', _app, 'Widget f() => HeroMode(enabled: false, child: c);', 0, 'HeroMode'),
  ('hero', _app, 'Widget f() => HeroCarousel(items: i);', 0, 'a longer name'),
  ('hero', _app, "// Hero\nconst s = 'Hero';", 0, 'in a comment and a string'),

  // ink-sparkle
  ('ink-sparkle', _app, 'final f = InkSparkle.constantTurbulenceSeedSplashFactory;', 1, 'the other factory'),
  ('ink-sparkle', _app, 'final f = InkRipple.splashFactory;', 0, 'InkRipple'),
  ('ink-sparkle', _app, 'final f = NoSplash.splashFactory;', 0, 'NoSplash'),

  // stretch-overscroll
  ('stretch-overscroll', _app, 'Widget f() => StretchingOverscrollIndicator(axisDirection: a, child: c);', 1, 'StretchingOverscrollIndicator'),
  ('stretch-overscroll', _app, 'const p = ClampingScrollPhysics();', 0, 'ClampingScrollPhysics'),
  ('stretch-overscroll', _theme, 'const p = BouncingScrollPhysics();', 0, 'the theme folder'),
  ('stretch-overscroll', _kit, 'const p = BouncingScrollPhysics();', 1, 'nightfall outside the theme folder'),
  ('stretch-overscroll', 'packages/nightfall/lib/src/theme_old/a.dart', 'const p = BouncingScrollPhysics();', 1, 'a folder whose name only starts the same'),
  ('stretch-overscroll', _theme, 'Widget f() => StretchingOverscrollIndicator(axisDirection: a, child: c);', 1, 'StretchingOverscrollIndicator in the theme folder'),
  ('stretch-overscroll', _theme, 'const p = BouncingScrollPhysics();\nWidget f() => StretchingOverscrollIndicator(axisDirection: a, child: c);', 1, 'the theme folder allows BouncingScrollPhysics only'),

  // precache-image
  ('precache-image', _app, 'Future<void> f(BuildContext c) => m.precacheImage(p, c);', 1, 'behind an import prefix'),
  ('precache-image', _app, 'Future<void> f(BuildContext c) => precache(p, c);', 0, 'a longer or shorter name'),
  ('precache-image', _artwork, 'Future<void> f(BuildContext c) => precacheImage(p, c);', 0, 'the artwork folder'),

  // removed-package
  for (final package in ['flutter_hooks', 'hooks_riverpod', 'shimmer', 'dpad', 'visibility_detector', 'expressive_loading_indicator', 'dynamic_color'])
    ('removed-package', _app, "import 'package:$package/$package.dart' as p;", 1, package),
  ('removed-package', _app, "export 'package:flutter_hooks/flutter_hooks.dart';", 1, 'an export'),
  ('removed-package', _app, "import 'stub.dart' if (dart.library.io) 'package:shimmer/shimmer.dart';", 1, 'a conditional import'),
  ('removed-package', _app, "import 'package:flutter_riverpod/flutter_riverpod.dart';", 0, 'flutter_riverpod stays'),
  ('removed-package', _app, "import 'package:shimmer_extras/x.dart';", 0, 'a look-alike package'),
  ('removed-package', _app, "// import 'package:shimmer/shimmer.dart';\nconst s = 'package:shimmer/shimmer.dart';", 0, 'in a comment and a string'),

  // scaffold, dropdown-menu and raw-page-route: Esc's dead ends (Ruling
  // 3B-18), each exempting lib/app/ and nothing else.
  ('scaffold', _screen, 'Widget f() => m.Scaffold(body: b);', 1, 'behind an import prefix'),
  ('scaffold', _screen, 'Widget f() => const Scaffold(body: b);', 1, 'with const'),
  ('scaffold', _screen, 'Widget f() => new Scaffold(body: b);', 1, 'with new'),
  ('scaffold', _screen, 'final f = Scaffold.new;', 1, 'a constructor torn off'),
  ('scaffold', _screen, 'Scaffold? s;', 1, 'as a variable type'),
  ('scaffold', _screen, 'class S extends Scaffold {}', 1, 'as a supertype'),
  ('scaffold', _screen, 'void f(BuildContext c) => Scaffold.of(c).openDrawer();', 1, 'through a static member'),
  ('scaffold', _screen, "// Scaffold(body: b)\nconst s = 'Scaffold(body: b)';", 0, 'in a comment and a string'),
  ('scaffold', _screen, "/// Hosted in the shell's [Scaffold].\nclass A {}", 0, 'in a doc comment'),
  ('scaffold', _screen, 'Widget f() => ScaffoldMessenger(child: c);', 0, 'a longer name'),
  ('scaffold', 'lib/app/router/routes.dart', 'Widget f() => Scaffold(body: b);', 0, 'anywhere under lib/app'),
  ('scaffold', 'lib/application/a.dart', 'Widget f() => Scaffold(body: b);', 1, 'a folder whose name only starts the same'),
  ('scaffold', 'packages/sky_core/lib/app/a.dart', 'Widget f() => Scaffold(body: b);', 1, "a member's lib/app is not the app's"),
  ('hero', 'lib/app/shell/app_shell.dart', "Widget f() => Hero(tag: 't', child: c);", 1, "lib/app is exempt from Esc's rules only"),
  ('scaffold', '${_player}presentation/screen/player_screen.dart', 'Widget f() => Scaffold(body: b);', 0, "the player's screen"),
  ('scaffold', '${_player}presentation/screen/player_startup.dart', 'Widget f() => Scaffold(body: b);', 1, 'its neighbour in the folder'),
  ('dropdown-menu', _screen, 'Widget f() => m.DropdownMenu<int>(dropdownMenuEntries: e);', 1, 'behind an import prefix'),
  ('dropdown-menu', _screen, 'final f = DropdownMenu<int>.new;', 1, 'a constructor torn off'),
  ('dropdown-menu', _kit, 'DropdownMenu<int>? menu;', 1, 'as a variable type, in the kit'),
  ('dropdown-menu', _screen, "// DropdownMenu\nconst s = 'DropdownMenu';", 0, 'in a comment and a string'),
  ('dropdown-menu', _screen, 'final e = DropdownMenuEntry<int>(value: 1, label: l);', 0, 'a longer name'),
  ('dropdown-menu', _screen, 'Widget f() => NfPickerPill(label: l, onTap: t);', 0, "the kit's picker"),
  ('dropdown-menu', _app, 'Widget f() => DropdownMenu<int>(dropdownMenuEntries: e);', 0, 'lib/app'),
  ('dropdown-menu', 'lib/application/a.dart', 'Widget f() => DropdownMenu<int>(dropdownMenuEntries: e);', 1, 'a folder whose name only starts the same'),
  ('dropdown-menu', 'packages/sky_core/lib/app/a.dart', 'Widget f() => DropdownMenu<int>(dropdownMenuEntries: e);', 1, "a member's lib/app is not the app's"),
  for (final route in ['MaterialPageRoute', 'CupertinoPageRoute', 'PageRouteBuilder']) ...[
    ('raw-page-route', _screen, 'void f(NavigatorState n) => n.push($route<void>(builder: b));', 1, '$route pushed by hand'),
    ('raw-page-route', _screen, 'Route<void> r() => w.$route<void>(builder: b);', 1, '$route behind an import prefix'),
    ('raw-page-route', _screen, 'final f = $route<void>.new;', 1, '$route torn off'),
    ('raw-page-route', _kit, 'class R extends $route<void> {}', 1, '$route as a type, in the kit'),
    ('raw-page-route', 'lib/app/bootstrap/startup_failure_app.dart', 'Route<void> r() => $route<void>(builder: b);', 0, '$route before the app is there'),
    ('raw-page-route', 'lib/app/router/routes.dart', 'Route<void> r() => $route<void>(builder: b);', 1, '$route elsewhere under lib/app'),
  ],
  ('raw-page-route', _screen, "// MaterialPageRoute\nconst s = 'PageRouteBuilder';", 0, 'in a comment and a string'),
  ('raw-page-route', _screen, 'final b = PageRouteBuilderX();', 0, 'a longer name'),
  ('raw-page-route', 'lib/application/a.dart', 'Route<void> r() => MaterialPageRoute<void>(builder: b);', 1, 'a folder whose name only starts the same'),
  ('raw-page-route', 'packages/sky_core/lib/app/a.dart', 'final r = PageRouteBuilder<void>(pageBuilder: b);', 1, "a member's lib/app is not the app's"),
  // raw-page: a page that a back gesture closes under a dialog.
  for (final page in ['MaterialPage', 'CupertinoPage']) ...[
    ('raw-page', 'lib/app/router/routes.dart', 'Page<void> p() => $page<void>(child: c);', 1, '$page in the route table'),
    ('raw-page', _screen, 'Page<void> p() => m.$page<void>(child: c);', 1, '$page behind an import prefix'),
    ('raw-page', _app, 'class P extends $page<void> {}', 1, '$page as a type'),
    ('raw-page', 'lib/app/router/app_page.dart', 'class P extends $page<void> {}', 0, "the app's own page"),
  ],
  ('raw-page', _kit, 'class R extends PageRoute<void> with MaterialRouteTransitionMixin<void> {}', 1, 'a route with such a transition, in the kit'),
  ('raw-page', _app, 'Page<void> p() => AppPage(child: c);', 0, "the app's page"),
  ('raw-page', _app, "// MaterialPage\nconst s = 'MaterialPage';", 0, 'in a comment and a string'),
];

// dart format on

Iterable<Violation> _hits(String rule, String path, String code) =>
    bannedApiViolations(parseSource(path, code)).where((v) => v.rule == rule);

void main() {
  for (final (rule, path, code, hits) in _cases) {
    test(
      '$rule: $hits in $path',
      () => expect(_hits(rule, path, code), hasLength(hits)),
    );
  }
  group('more forms', () {
    for (final (rule, path, code, hits, form) in _moreCases) {
      test(
        '$rule: $hits, $form',
        () => expect(_hits(rule, path, code), hasLength(hits)),
      );
    }
  });
  test('comments and strings that name every banned API match none of them', () {
    const names =
        'BackdropFilter ImageFilter.blur( ShaderMask AnimatedOpacity '
        'SliverAnimatedOpacity Opacity(opacity: x) Image.network( NetworkImage '
        'CachedNetworkImage CachedNetworkImageProvider FadeInImage '
        'MediaQuery.of( MediaQuery.maybeOf( showDialog showModalBottomSheet '
        'showGeneralDialog showBottomSheet showMenu showAdaptiveDialog '
        'showCupertinoDialog showCupertinoModalPopup showSearch .showSnackBar( '
        'showDatePicker showDateRangePicker showTimePicker showAboutDialog '
        '.showMaterialBanner( showCupertinoSheet DialogRoute CupertinoDialogRoute '
        'RawDialogRoute ModalBottomSheetRoute '
        'Timer.periodic( Clearance.instance Hero( InkSparkle '
        'BouncingScrollPhysics StretchingOverscrollIndicator precacheImage( '
        'precacheArtwork( Scaffold( DropdownMenu MaterialPageRoute '
        'CupertinoPageRoute PageRouteBuilder '
        '@riverpod';
    final file = parseSource(
      'lib/features/home/presentation/a.dart',
      '// $names\n/* $names */\n/// $names\nclass W extends State<X> {\n'
          "  final a = '$names';\n  final b = r'$names';\n"
          '  final c = """$names""";\n}\n'
          "// import 'package:flutter_hooks/flutter_hooks.dart';\n",
    );
    expect(bannedApiViolations(file), isEmpty);
  });
  test('a violation names its rule, file, line and what to do', () {
    final file = parseSource(
      'lib/app/a.dart',
      'final a = 1;\n'
          'void f(BuildContext c) {\n'
          '  ScaffoldMessenger.of(c)\n'
          '      .showSnackBar(s);\n'
          '}\n',
    );
    final violation = bannedApiViolations(file).single;
    expect(violation.rule, 'raw-overlay');
    expect(violation.path, 'lib/app/a.dart');
    expect(
      violation.line,
      4,
      reason: 'the line of the call, not of the statement',
    );
    expect(violation.detail, allOf(contains('showSnackBar'), contains('spec')));
    expect(violation.toString(), startsWith('raw-overlay lib/app/a.dart:4  '));
  });
  test('a dot shorthand violation tells the developer to write the type out', () {
    final blur = bannedApiViolations(
      parseSource(_app, 'final f = .blur(sigmaX: 2);'),
    ).single;
    expect(
      blur.detail,
      allOf(
        contains('dot shorthand .blur'),
        contains('ImageFilter.blur'),
        contains('write MaskFilter.blur out in full'),
      ),
    );
    final timer = bannedApiViolations(
      parseSource(
        _screen,
        'class _S extends State<W> { late final Timer t = .periodic(d, cb); }',
      ),
    ).single;
    expect(
      timer.detail,
      allOf(contains('State class _S'), contains('write Stream.periodic out')),
    );
  });
  test("Esc's three rules say what to do instead, in Ruling 3B-18's words", () {
    const routeAdvice =
        'a page the router does not make has no BackOnDismiss; navigate '
        'through AppNavigator';
    for (final (rule, code, name, advice) in [
      (
        'scaffold',
        'Widget f() => Scaffold(body: b);',
        'Scaffold',
        "a screen is hosted in the shell's Scaffold and brings none: Esc "
            "stops at an inner Scaffold's drawer action (W2 concern 5)",
      ),
      (
        'dropdown-menu',
        'Widget f() => DropdownMenu<int>(dropdownMenuEntries: e);',
        'DropdownMenu',
        'it takes Esc and passes nothing on; use NfPickerPill and showNfMenu',
      ),
      for (final route in [
        'MaterialPageRoute',
        'CupertinoPageRoute',
        'PageRouteBuilder',
      ])
        (
          'raw-page-route',
          'final r = $route<void>(builder: b);',
          route,
          routeAdvice,
        ),
    ]) {
      final violation = bannedApiViolations(parseSource(_screen, code)).single;
      expect(violation.rule, rule, reason: name);
      expect(violation.detail, 'uses $name; $advice', reason: name);
    }
  });
  test(
    'violations come back in source order, providers and imports included',
    () {
      final file = parseSource(
        'lib/features/home/presentation/a.dart',
        "import 'package:flutter/widgets.dart';\n"
            "import 'package:dpad/dpad.dart';\n"
            'final countProvider = Provider<int>(f);\n'
            'class W extends StatelessWidget {\n'
            '  Widget build(BuildContext c) =>\n'
            '      Hero(tag: t, child: BackdropFilter(filter: x));\n'
            '}\n'
            '@riverpod\n'
            'int n(Ref ref) => 1;\n',
      );
      final found = bannedApiViolations(file);
      expect(
        [for (final v in found) '${v.line} ${v.rule}'],
        [
          '2 removed-package',
          '3 provider-in-widget-file',
          '6 backdrop-filter',
          '6 hero',
          '8 provider-in-widget-file',
        ],
      );
      expect(
        found[1].detail,
        allOf(contains('countProvider'), contains('widget class W')),
      );
      expect(found[4].detail, contains('@riverpod'));
    },
  );
  test('new code uses no banned API', () {
    final files = loadSources(CodeScope(Directory.current).newAppCodeFiles());
    expect(files, isNotEmpty, reason: 'the scan found no app files at all');
    final v = [for (final f in files) ...bannedApiViolations(f)];
    expect(v, isEmpty, reason: v.join('\n'));
  });
}
