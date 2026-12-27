import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';

import 'dart_sources.dart';
import 'layering_rules.dart' show Violation;

/// The path prefixes whose files a rule skips: a folder of nightfall's own
/// implementation of what the rule bans everywhere else, `lib/app/` for Esc's
/// rules, or a single file that has to. A rule not listed here has no exemption.
///
/// A file's path is a prefix of itself, and no other file starts with one of
/// these. Why each has to:
/// - `DesktopTitleBar` hands the app below it a `MediaQuery` rebuilt whole, with
///   as much more at its top as the strip with the window's buttons is high on
///   Windows and Linux. Rebuilding the media takes all of it, which
///   `MediaQuery.of` alone gives; `sizeOf` and its siblings read one value each.
/// - `SystemAccessScope` does the same over the whole app, with what a computer
///   says of a screen reader and of less motion (plan 7C, R2). Its child is the
///   same widget each time, so nothing below is built again for it.
/// - The hero precaches its next slide's backdrop and logo, the one precache
///   of a large image spec §5.8 allows, through one call in a loop (plan 3C,
///   Ruling 3C-24). `test/architecture/precache_artwork_caller_test.dart`
///   counts that call: one, in that file.
/// - The player's `TvLookScale` draws a TV's layout larger on a desktop, and
///   rebuilds the media whole for a window that many times smaller.
/// - The player's screen is a route over the shell, with no `Scaffold` above it
///   to be hosted in, and takes Esc by its own keys before any `Scaffold` could.
/// - `stream_resolver.dart` says what a link is asked with, in functions that
///   its callers reach without a `ref`.
///
/// `scaffold`, `dropdown-menu` and `raw-page-route` close Esc's dead ends (W2
/// concern 5; plan 3B, Ruling 3B-18). They skip `lib/app/`, the composition's
/// folder, which keeps the shell's `Scaffold` and the start-up's failure app. A
/// feature cannot reach `BackOnDismiss` to wrap a `Scaffold` of its own, so outside
/// `lib/app/` each is a ban. Of `lib/app/` only `bootstrap/` may make a page route:
/// no router is there yet.
///
/// `raw-page` has the pages of the route table be `AppPage`, the one that a back
/// gesture leaves alone while a dialog or another page lies over it.
const _exemptPaths = {
  'network-image': ['packages/nightfall/lib/src/artwork/'],
  'precache-image': ['packages/nightfall/lib/src/artwork/'],
  'raw-overlay': ['packages/nightfall/lib/src/overlays/'],
  'media-query-of': [
    'lib/app/shell/desktop_title_bar.dart',
    'lib/app/desktop/system_access_scope.dart',
    'lib/app/keyboard_inset_guard.dart',
    'lib/features/player/presentation/screen/tv_look_scale.dart',
    'lib/features/player/presentation/screen/kept_insets.dart',
    'lib/features/player/presentation/screen/party/party_room.dart',
  ],
  'precache-artwork': ['packages/nightfall/lib/src/kit/hero/nf_hero.dart'],
  'scaffold': [
    'lib/app/',
    'lib/features/player/presentation/screen/player_screen.dart',
  ],
  'dropdown-menu': ['lib/app/'],
  'raw-page-route': ['lib/app/bootstrap/'],
  'raw-page': ['lib/app/router/app_page.dart'],
  'feature-singleton': ['lib/features/player/domain/stream_resolver.dart'],
};

/// The folder where one banned class may be named although its rule still
/// stands there. `NfScrollBehavior` alone picks the scroll physics, so the
/// theme folder may name `BouncingScrollPhysics`; nothing stretches anywhere
/// (spec §6), so `StretchingOverscrollIndicator` has no folder.
const _exemptNames = {
  'BouncingScrollPhysics': 'packages/nightfall/lib/src/theme/',
};

/// What to do instead, per rule. The sentence ends a violation's detail.
const _advice = {
  'backdrop-filter': 'there is no blur; use a solid surface (spec §5.6, §6)',
  'image-filter-blur': 'there is no blur; use a solid surface (spec §5.6, §6)',
  'shader-mask':
      'it paints through an offscreen layer; use the kit instead (spec §5.6)',
  'animated-opacity': 'fade with FadeTransition (spec §5.6)',
  'opacity-not-literal':
      'an animated opacity redraws an offscreen layer every frame; fade with '
      'FadeTransition, or pass a number literal (spec §5.6)',
  'network-image':
      'show images through NfArtwork, the only image widget (spec §5.6, §5.8)',
  'media-query-of':
      'read one value with MediaQuery.sizeOf and its siblings (spec §5.6)',
  'raw-overlay':
      'open overlays through the kit: showNfSheet, showNfDialog, showNfMenu '
      'and NfToasts (spec §5.7)',
  'provider-in-widget-file':
      'move the provider to its feature\'s application/ folder (spec §5.2, '
      '§5.3)',
  'timer-periodic-in-state':
      'run periodic work in a controller that ref.onDispose cancels '
      '(spec §5.3, §5.6)',
  'feature-singleton': 'read dependencies through providers (spec §5.3)',
  'hero': 'there are no shared-element flights (spec §6)',
  'ink-sparkle': 'ripples are touch-only and shader-free (spec §5.6, §6)',
  'stretch-overscroll':
      'NfScrollBehavior alone picks scroll physics, and nothing stretches '
      '(spec §5.6, §6)',
  'precache-image':
      'NfArtwork alone precaches, and only the next hero slide (spec §5.8)',
  'precache-artwork':
      'only the hero precaches, and only its next slide (spec §5.8; plan 3C)',
  'scaffold':
      "a screen is hosted in the shell's Scaffold and brings none: Esc stops "
      "at an inner Scaffold's drawer action (W2 concern 5)",
  'dropdown-menu':
      'it takes Esc and passes nothing on; use NfPickerPill and showNfMenu',
  'raw-page-route':
      'a page the router does not make has no BackOnDismiss; navigate '
      'through AppNavigator',
  'raw-page':
      'it goes with a back gesture under a dialog; the pages of routes.dart '
      'are AppPage',
  'removed-package': 'spec §8 removes this package',
};

/// Classes banned wherever the code names them: as a type, as a constructor
/// call, or through a static member. The dialog and sheet routes are what the
/// overlay functions push, so pushing one by hand is a raw overlay too. A page
/// route made by hand is a page the router does not make, and a `Scaffold` or
/// a `DropdownMenu` keeps Esc from the page's `BackOnDismiss` (Ruling 3B-18).
const _bannedTypes = {
  'BackdropFilter': 'backdrop-filter',
  'ShaderMask': 'shader-mask',
  'AnimatedOpacity': 'animated-opacity',
  'SliverAnimatedOpacity': 'animated-opacity',
  'NetworkImage': 'network-image',
  'CachedNetworkImage': 'network-image',
  'CachedNetworkImageProvider': 'network-image',
  'FadeInImage': 'network-image',
  'DialogRoute': 'raw-overlay',
  'CupertinoDialogRoute': 'raw-overlay',
  'RawDialogRoute': 'raw-overlay',
  'ModalBottomSheetRoute': 'raw-overlay',
  'Hero': 'hero',
  'InkSparkle': 'ink-sparkle',
  'BouncingScrollPhysics': 'stretch-overscroll',
  'StretchingOverscrollIndicator': 'stretch-overscroll',
  'Scaffold': 'scaffold',
  'DropdownMenu': 'dropdown-menu',
  'MaterialPageRoute': 'raw-page-route',
  'CupertinoPageRoute': 'raw-page-route',
  'PageRouteBuilder': 'raw-page-route',
  'MaterialPage': 'raw-page',
  'CupertinoPage': 'raw-page',
  'MaterialRouteTransitionMixin': 'raw-page',
  'CupertinoRouteTransitionMixin': 'raw-page',
};

/// `Type.member`, called or torn off, behind any import prefix.
const _bannedMembers = {
  'ImageFilter.blur': 'image-filter-blur',
  'Image.network': 'network-image',
  'MediaQuery.of': 'media-query-of',
  'MediaQuery.maybeOf': 'media-query-of',
};

/// Functions and methods banned as calls, by name alone: a top-level function
/// such as `showDialog`, or a method such as `ScaffoldState.showBottomSheet`,
/// `ScaffoldMessengerState.showSnackBar` or `.showMaterialBanner`. A bare name
/// that is no call is a variable or a parameter, such as a `showMenu` flag, and
/// stays free.
const _bannedCalls = {
  'showDialog': 'raw-overlay',
  'showModalBottomSheet': 'raw-overlay',
  'showGeneralDialog': 'raw-overlay',
  'showBottomSheet': 'raw-overlay',
  'showMenu': 'raw-overlay',
  'showAdaptiveDialog': 'raw-overlay',
  'showCupertinoDialog': 'raw-overlay',
  'showCupertinoModalPopup': 'raw-overlay',
  'showCupertinoSheet': 'raw-overlay',
  'showSearch': 'raw-overlay',
  'showDatePicker': 'raw-overlay',
  'showDateRangePicker': 'raw-overlay',
  'showTimePicker': 'raw-overlay',
  'showAboutDialog': 'raw-overlay',
  'showSnackBar': 'raw-overlay',
  'showMaterialBanner': 'raw-overlay',
  'precacheImage': 'precache-image',
  'precacheArtwork': 'precache-artwork',
};

/// The widgets whose `opacity:` argument has to be a number literal.
const _opacityWidgets = {'Opacity', 'SliverOpacity'};

/// A class that extends one of these is a widget file's widget.
const _widgetBases = {
  'StatelessWidget',
  'StatefulWidget',
  'ConsumerWidget',
  'ConsumerStatefulWidget',
  'State',
  'ConsumerState',
};

/// The widget bases whose subclasses hold a widget's live state.
const _stateBases = {'State', 'ConsumerState'};

/// The classes a top-level provider variable is built from, with or without a
/// `.family` or `.autoDispose` in the chain.
const _providerClasses = {
  'Provider',
  'FutureProvider',
  'StreamProvider',
  'NotifierProvider',
  'AsyncNotifierProvider',
  'StreamNotifierProvider',
  'StateProvider',
  'StateNotifierProvider',
  'ChangeNotifierProvider',
};

/// Flutter's own `X.instance` objects, which `lib/features/` may read.
const _flutterSingletons = {
  'WidgetsBinding',
  'SchedulerBinding',
  'ServicesBinding',
  'RendererBinding',
  'PaintingBinding',
  'GestureBinding',
  'SemanticsBinding',
  'FocusManager',
  'HardwareKeyboard',
  'PlatformDispatcher',
};

/// The seven packages spec §8 removes.
const _removedPackages = [
  'flutter_hooks',
  'hooks_riverpod',
  'shimmer',
  'dpad',
  'visibility_detector',
  'expressive_loading_indicator',
  'dynamic_color',
];

/// A class name, with or without the underscore of a private class.
final _upperCamel = RegExp(r'^_?[A-Z]');

/// The `backdrop-filter`, `image-filter-blur`, `shader-mask`,
/// `animated-opacity`, `opacity-not-literal`, `network-image`,
/// `media-query-of`, `raw-overlay`, `provider-in-widget-file`,
/// `timer-periodic-in-state`, `feature-singleton`, `hero`, `ink-sparkle`,
/// `stretch-overscroll`, `precache-image`, `precache-artwork`, `scaffold`,
/// `dropdown-menu`, `raw-page-route`, `raw-page` and `removed-package` violations
/// in [file], in source order.
///
/// A rule that skips a folder (`network-image`, `precache-image`,
/// `raw-overlay`, `scaffold` and `dropdown-menu`, which skip `lib/app/`, and
/// `raw-page-route`) skips it by the file's path, and so does a rule that skips
/// single files ([_exemptPaths]). In the theme folder only
/// `BouncingScrollPhysics` is allowed: `StretchingOverscrollIndicator` is banned
/// everywhere. `feature-singleton` reads only the files under `lib/features/`.
///
/// The rules read the syntax tree, so a comment, a doc comment, a string or an
/// import's `show` or `hide` list never matches. The tree is not resolved, so
/// a rule works on names: it cannot tell Flutter's `Hero` from a class of the
/// same name. A dot shorthand leaves the type to the context, which the tree
/// does not give, so `.blur(`, `.network(`, `.periodic(` in a `State` and
/// `.instance` under `lib/features/` are read by their member name alone. A
/// class that only the context names is out of sight: in `Slot(hero: .new(...))`
/// the `Hero` is the type of `Slot`'s parameter, which is declared elsewhere.
List<Violation> bannedApiViolations(SourceFile file) => _Scan(file).run();

/// One pass over a file's syntax tree. [run] returns what the pass found.
class _Scan extends RecursiveAstVisitor<void> {
  _Scan(this.file)
    : _exempt = {
        for (final MapEntry(:key, :value) in _exemptPaths.entries)
          if (value.any(file.path.startsWith)) key,
      },
      _allowed = {
        for (final MapEntry(:key, :value) in _exemptNames.entries)
          if (file.path.startsWith(value)) key,
      },
      _inFeatures = file.path.startsWith('lib/features/');

  final SourceFile file;

  /// The rules this file is exempt from.
  final Set<String> _exempt;

  /// The banned classes this file may name.
  final Set<String> _allowed;

  /// Whether `feature-singleton` applies to this file.
  final bool _inFeatures;

  final _found = <Violation>[];

  /// The first class in the file that extends a widget base, or `null`.
  String? _widgetClass;

  /// The class being visited, when it extends `State` or `ConsumerState`.
  String? _stateClass;

  /// The providers the file declares, each with the node to point at and its
  /// name. They are reported only when the file also holds a widget class,
  /// which the whole file has to be read to know.
  final _providers = <(AstNode node, String name)>[];

  List<Violation> run() {
    file.unit.accept(this);
    final widget = _widgetClass;
    if (widget != null) {
      for (final (node, name) in _providers) {
        _report(
          'provider-in-widget-file',
          node,
          'declares provider $name in the file of widget class $widget',
        );
      }
    }
    for (final d in directivesOf(file)) {
      for (final package in _removedPackages) {
        if (d.uri.startsWith('package:$package/')) {
          _add(
            'removed-package',
            d.line,
            '${d.isExport ? 'exports' : 'imports'} ${d.uri}',
          );
        }
      }
    }
    return _found..sort(_bySource);
  }

  void _add(String rule, int line, String what) {
    if (_exempt.contains(rule)) return;
    _found.add(
      Violation(
        rule: rule,
        path: file.path,
        line: line,
        detail: '$what; ${_advice[rule]!}',
      ),
    );
  }

  void _report(String rule, AstNode at, String what) =>
      _add(rule, file.lineOf(at.offset), what);

  // A comment, a doc comment's `[Hero]` included, names APIs without using
  // them. So does a `show` or `hide` list.
  @override
  void visitComment(Comment node) {}

  @override
  void visitShowCombinator(ShowCombinator node) {}

  @override
  void visitHideCombinator(HideCombinator node) {}

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    _type(node.name, node);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitNamedType(NamedType node) {
    // Unresolved, `new ImageFilter.blur()` is a type `blur` behind a prefix
    // `ImageFilter`, so the prefix names a type as often as it names a library.
    _type(node.name.lexeme, node);
    _type(node.importPrefix?.name.lexeme, node);
    super.visitNamedType(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    final path = callPath(node);
    if (path != null) {
      _qualified(path, node.methodName);
      _opacity(path, node.argumentList);
    }
    final rule = _bannedCalls[name];
    if (rule != null) _report(rule, node.methodName, 'calls $name');
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final path = creationPath(node);
    _qualified(path, node);
    _opacity(path, node.argumentList);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _qualified([node.prefix.name, node.identifier.name], node);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    final head = identifierChain(node.target);
    if (head != null) _qualified([...head, node.propertyName.name], node);
    super.visitPropertyAccess(node);
  }

  // A dot shorthand, `.blur(...)` or `.instance`, leaves the type to the
  // context, which an unresolved tree cannot see.
  @override
  void visitDotShorthandInvocation(DotShorthandInvocation node) {
    _dotShorthand(node.memberName, call: true);
    super.visitDotShorthandInvocation(node);
  }

  @override
  void visitDotShorthandConstructorInvocation(
    DotShorthandConstructorInvocation node,
  ) {
    _dotShorthand(node.constructorName, call: true);
    super.visitDotShorthandConstructorInvocation(node);
  }

  // With no call, a dot shorthand reads a static getter or an enum value, so
  // `.network`, `.blur` and `.periodic` there are other names, as in
  // `Mode m = .network`. Only `.instance` is read.
  @override
  void visitDotShorthandPropertyAccess(DotShorthandPropertyAccess node) {
    _dotShorthand(node.propertyName, call: false);
    super.visitDotShorthandPropertyAccess(node);
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final name = node.namePart.typeName.lexeme;
    final base = node.extendsClause?.superclass.name.lexeme;
    if (_widgetBases.contains(base)) _widgetClass ??= name;
    _stateClass = _stateBases.contains(base) ? name : null;
    super.visitClassDeclaration(node);
    _stateClass = null;
  }

  @override
  void visitAnnotation(Annotation node) {
    final name = node.name;
    final last = name is PrefixedIdentifier ? name.identifier.name : name.name;
    if (last == 'riverpod' || last == 'Riverpod') {
      _providers.add((node, '@$last'));
    }
    super.visitAnnotation(node);
  }

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    for (final variable in node.variables.variables) {
      final path = switch (variable.initializer) {
        final MethodInvocation call => callPath(call),
        final InstanceCreationExpression creation => creationPath(creation),
        _ => null,
      };
      if (path != null && path.any(_providerClasses.contains)) {
        _providers.add((variable, variable.name.lexeme));
      }
    }
    super.visitTopLevelVariableDeclaration(node);
  }

  void _type(String? name, AstNode at) {
    final rule = _bannedTypes[name];
    if (rule != null && !_allowed.contains(name)) {
      _report(rule, at, 'uses $name');
    }
  }

  /// The `Type.member` rules for a dot shorthand, which writes no type: they
  /// read the member name alone. Called, `.blur(` and `.network(` are
  /// `ImageFilter.blur` and `Image.network` where the context type is
  /// `ImageFilter` or `Image`, and `.periodic(` is `Timer.periodic` inside a
  /// `State`. `.instance`, called or not ([call]), is a singleton under
  /// `lib/features/`. A `MaskFilter.blur` or a `Stream.periodic` written this
  /// way is flagged as well, and the message says to write the type out.
  /// `MediaQuery.of` has no shorthand: it returns a `MediaQueryData`, so the
  /// context type is never `MediaQuery`.
  void _dotShorthand(SimpleIdentifier member, {required bool call}) {
    final name = member.name;
    final found = switch (name) {
      'blur' when call => (
        'image-filter-blur',
        'uses the dot shorthand .blur, which hides its type; it is read as '
            'ImageFilter.blur, so write MaskFilter.blur out in full if that is '
            'what it is',
      ),
      'network' when call => (
        'network-image',
        'uses the dot shorthand .network, which hides its type; it is read as '
            'Image.network, so write the type out if it is another',
      ),
      'periodic' when call && _stateClass != null => (
        'timer-periodic-in-state',
        'calls the dot shorthand .periodic in State class $_stateClass, which '
            'hides its type; it is read as Timer.periodic, so write '
            'Stream.periodic out in full if that is what it is',
      ),
      'instance' when _inFeatures => (
        'feature-singleton',
        'reads the dot shorthand .instance, which hides its type; it is read '
            'as a singleton, so write the type out: a Flutter binding such as '
            'WidgetsBinding.instance is allowed',
      ),
      _ => null,
    };
    if (found != null) _report(found.$1, member, found.$2);
  }

  /// The rules that read `Type.member`, given the names [path] spells out.
  void _qualified(List<String> path, AstNode at) {
    if (path.length < 2) return;
    final type = path[path.length - 2];
    final member = path.last;
    final named = '$type.$member';
    if (named == 'Timer.periodic') {
      final state = _stateClass;
      if (state != null) {
        _report(
          'timer-periodic-in-state',
          at,
          'calls $named in State class $state',
        );
      }
    } else if (_bannedMembers[named] case final rule?) {
      _report(rule, at, 'uses $named');
    } else if (member == 'instance' &&
        _inFeatures &&
        _upperCamel.hasMatch(type) &&
        !_flutterSingletons.contains(type)) {
      _report('feature-singleton', at, 'reads $named');
    }
  }

  /// `opacity-not-literal`, for a call or a creation whose names are [path].
  void _opacity(List<String> path, ArgumentList arguments) {
    // `Opacity.new(...)` is the constructor too.
    final widget = path.last == 'new' && path.length > 1
        ? path[path.length - 2]
        : path.last;
    if (!_opacityWidgets.contains(widget)) return;
    for (final argument in arguments.arguments) {
      if (argument is NamedArgument &&
          argument.name.lexeme == 'opacity' &&
          argument.argumentExpression is! IntegerLiteral &&
          argument.argumentExpression is! DoubleLiteral) {
        _report(
          'opacity-not-literal',
          argument,
          '$widget takes an opacity that is not a number literal',
        );
      }
    }
  }
}

/// Source order: by line, then by rule so that the order is the same every run.
int _bySource(Violation a, Violation b) {
  final byLine = a.line.compareTo(b.line);
  if (byLine != 0) return byLine;
  final byRule = a.rule.compareTo(b.rule);
  return byRule != 0 ? byRule : a.detail.compareTo(b.detail);
}
