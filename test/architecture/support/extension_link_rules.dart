/// The rules that keep third-party extensions out of the repository (owner
/// rule, DMCA risk): no extension, no repository list, and no link to either.
///
/// The exceptions are SkyStream's own template and test extensions, the two
/// built-in Stremio add-ons (Cinemeta and OpenSubtitles v3), Stremio's public
/// add-on list that the Discover tab reads at run time, and the spec §11
/// compatibility repositories in test-side files.
///
/// There are three rules, all pure functions over a path and its text:
/// - `extension-link` ([extensionLinkViolations]) reads one file's text for URLs
///   shaped like an extension or a repository;
/// - `site-list` ([siteListViolations]) reads a device test's text for a list of
///   real sites;
/// - `extension-bundle` ([bundleViolations]) flags extension files and manifests
///   by name and content.
library;

import 'dart:convert';
import 'dart:io';

import 'layering_rules.dart' show Violation;

/// Stremio's own hosts: its two built-in add-ons, and the public add-on list the
/// Discover tab reads at run time (coordinator decision, 2026-10-21). Every
/// other `*.strem.io` host serves someone's add-on.
const _stremioHosts = {
  'v3-cinemeta.strem.io',
  'opensubtitles-v3.strem.io',
  'api.strem.io',
};

/// Hosts that point nowhere, so a link to one is a link to nothing. A dotless
/// host or an interpolated one counts too, and so does a host that starts with
/// `example.`.
///
/// Two are a test machine's host alias, which serves only what a test run
/// serves it: `10.0.2.2`, the Mac as an Android emulator reaches it, and
/// `10.211.55.2`, the Parallels host alias the VM rounds serve the in-repo
/// fixture from (`tool/qoe/vm/`), the same kind as `10.0.2.2` (Ruling 2F-88).
const _syntheticHosts = {
  'localhost',
  '127.0.0.1',
  '10.0.2.2',
  '10.211.55.2',
  '0.0.0.0',
};
const _syntheticSuffixes = ['.test', '.example', '.invalid', '.localhost'];

/// Repositories a link may name. Lower case, because a repository's owner and
/// name are not case-sensitive: `Owner/Repo` is `owner/repo`.
const _placeholderRepos = {'u/r', 'a/b', 'owner/repo', 'user/repo'};
const _ownRepos = {'akashdh11/skystream', 'akashdh11/skystream-tools'};

/// The spec §11 compatibility repositories: the real lists the engines are
/// tested against. A test-side file may name them; no other file may.
const _compatibilityRepos = {
  'recloudstream/extensions',
  'yoruix/nuvio-providers',
};

/// The hosts where a `.json` or `.js` file is likely an extension's, because
/// extension authors publish there.
const _codeHosts = {
  'raw.githubusercontent.com',
  'cdn.jsdelivr.net',
  'gitlab.com',
  'codeberg.org',
};

/// The hosts whose path starts with `owner/repo`, or `gh/owner/repo@version`
/// on jsDelivr, so a link on one can name a placeholder or compatibility
/// repository.
const _repositoryHosts = {..._codeHosts, 'github.com'};

/// The folders of SkyStream's own extensions: the template the app ships, the
/// engine's test extension, and the fixture built from it
/// (`packages/cs3_engine/tool/build_test_extension.sh`).
const _ownExtensionFolders = [
  'assets/plugins/',
  'packages/cs3_engine/test_extension/',
  'packages/cs3_engine/engine/test-fixtures/',
];

/// A test-side file: where a compatibility repository may be named.
final _testSide = RegExp(
  r'^(?:test|integration_test|tool|\.github)/|^packages/[^/]+/test/',
);

/// A URL, up to the first character that cannot be in one. The two install-link
/// schemes count: `stremio://` opens a Stremio add-on, `cloudstreamrepo://` a
/// CloudStream repository. A `${...}` interpolation is part of the URL, so
/// `https://host/${a}/repo.json` is read to its end.
final _url = RegExp(
  r'''(?:https?|stremio|cloudstreamrepo)://(?:\$\{[^}'"\s]{0,64}\}|[^\s'"<>)\]}\\`|])+''',
  caseSensitive: false,
);

/// What prose and markup put after a link: it is not part of the link.
final _trailingPunctuation = RegExp(r'[.,;:!?*]+$');

final _hasScheme = RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false);

/// The last path segment of a repository list or a manifest, in lower case.
final _repositoryFile = RegExp(
  r'^(?:(?:repo|plugins|providers|repository|repositories)(?:\.json)?|manifest\.json)$',
);

/// What to do about a link the rule flags. A violation's detail ends with it.
const _linkAdvice =
    'Third-party extensions, repository lists and links to them stay out of the '
    'repository (DMCA risk). Use a synthetic host such as addon.test or '
    'repo.test, or a placeholder repository such as owner/repo.';

/// One URL, split the way the rules read it.
class _Link {
  _Link._(this.host, this.segments, this.query);

  /// Splits [url], which has a scheme.
  factory _Link.parse(String url) {
    final afterScheme = url.substring(url.indexOf('://') + 3);
    final authorityEnd = afterScheme.indexOf(RegExp('[/?#]'));
    final authority = authorityEnd < 0
        ? afterScheme
        : afterScheme.substring(0, authorityEnd);
    var rest = authorityEnd < 0 ? '' : afterScheme.substring(authorityEnd);
    final fragment = rest.indexOf('#');
    if (fragment >= 0) rest = rest.substring(0, fragment);
    final question = rest.indexOf('?');
    final path = question < 0 ? rest : rest.substring(0, question);
    return _Link._(
      authority
          .substring(authority.lastIndexOf('@') + 1) // user:password@
          .split(':') // :port
          .first
          .toLowerCase(),
      [
        for (final segment in path.split('/'))
          if (segment.isNotEmpty) segment,
      ],
      question < 0 ? '' : rest.substring(question + 1),
    );
  }

  /// The host, in lower case, with no user, password or port.
  final String host;

  /// The path's segments, without the empty ones a trailing slash leaves.
  final List<String> segments;

  /// Everything after the `?` and before any `#`.
  final String query;

  /// Whether the host points nowhere: see [extensionLinkViolations].
  bool get isSynthetic =>
      !host.contains('.') ||
      host.contains(r'$') ||
      host.contains('{') ||
      _syntheticHosts.contains(host) ||
      host.startsWith('example.') ||
      _syntheticSuffixes.any(host.endsWith);

  /// `owner/repo` in lower case for a link into a repository, or null when the
  /// link is not into one.
  String? get repository {
    if (host == 'cdn.jsdelivr.net') {
      return segments.length >= 3 && segments.first == 'gh'
          ? '${segments[1]}/${segments[2].split('@').first}'.toLowerCase()
          : null;
    }
    return _repositoryHosts.contains(host) && segments.length >= 2
        ? '${segments[0]}/${segments[1]}'.toLowerCase()
        : null;
  }
}

/// Why [url] is shaped like an extension or a repository, or null when it is
/// not, or when an allowance covers it. [testSide] says whether the file that
/// holds the link may name a compatibility repository.
String? _reasonToFlag(String url, {required bool testSide}) {
  final link = _Link.parse(url);
  if (link.host == 'cs.repo' && link.query.isNotEmpty) {
    // CloudStream opens `https://cs.repo/?<url>` as the repository <url>, with
    // or without its scheme, so that is the address to judge.
    final embedded = link.query;
    return _reasonToFlag(
      _hasScheme.hasMatch(embedded) ? embedded : 'https://$embedded',
      testSide: testSide,
    );
  }
  if (link.isSynthetic || _stremioHosts.contains(link.host)) return null;
  final repository = link.repository;
  if (repository != null &&
      (_placeholderRepos.contains(repository) ||
          _ownRepos.contains(repository) ||
          (testSide && _compatibilityRepos.contains(repository)))) {
    return null;
  }
  final last = link.segments.isEmpty ? '' : link.segments.last.toLowerCase();
  if (last.endsWith('.cs3') || last.endsWith('.sky')) {
    return 'an extension file';
  }
  if (_repositoryFile.hasMatch(last)) return 'a repository list or manifest';
  if (link.host.endsWith('.strem.fun') || link.host.endsWith('.strem.io')) {
    return "a Stremio add-on's host";
  }
  if (link.host.contains('beamup')) return "a BeamUp add-on's host";
  if (_codeHosts.contains(link.host) &&
      (last.endsWith('.json') || last.endsWith('.js'))) {
    return 'a JSON or JS file on a code host';
  }
  return null;
}

/// The links in [text], the text of the repo-relative [path], that are shaped
/// like an extension or a repository: one violation to a link, in source order.
///
/// A link is flagged when
/// - its last path segment is `*.cs3` or `*.sky`; `repo`, `plugins`,
///   `providers`, `repository` or `repositories`, with or without `.json`; or
///   `manifest.json`;
/// - its host is `*.strem.fun`, `*.strem.io` or a `beamup` host; or
/// - it is a `.json` or `.js` file on `raw.githubusercontent.com`,
///   `cdn.jsdelivr.net`, `gitlab.com` or `codeberg.org`.
///
/// Unless it is allowed: Stremio's own hosts; a synthetic host (`*.test`,
/// `*.example`, `*.invalid`, `*.localhost`, `example.*`, `localhost`,
/// `127.0.0.1`, `10.0.2.2`, `10.211.55.2`, `0.0.0.0`, a host with no dot, an
/// interpolated host); a placeholder repository (`u/r`, `a/b`, `owner/repo`, `user/repo`) or
/// SkyStream's own; or, in a test-side file, one of the compatibility
/// repositories. For `https://cs.repo/?<url>` the embedded `<url>` is judged.
///
/// The scan reads text, not syntax, so a link in a comment, a string, a YAML
/// flow or a README counts the same.
List<Violation> extensionLinkViolations(String path, String text) {
  // JSON written by some tools escapes every slash: `https:\/\/host\/x`.
  final source = text.contains(r'\/') ? text.replaceAll(r'\/', '/') : text;
  if (!source.contains('://')) return const [];
  final testSide = _testSide.hasMatch(path);
  final violations = <Violation>[];
  final lines = source.split('\n');
  for (var i = 0; i < lines.length; i++) {
    for (final match in _url.allMatches(lines[i])) {
      final url = match.group(0)!.replaceFirst(_trailingPunctuation, '');
      final reason = _reasonToFlag(url, testSide: testSide);
      if (reason != null) {
        violations.add(
          Violation(
            rule: 'extension-link',
            path: path,
            line: i + 1,
            detail: '$reason: $url. $_linkAdvice',
          ),
        );
      }
    }
  }
  return violations;
}

/// Where tests run on a device against whatever address they are given: the
/// app's and the packages' `integration_test` folders, and the packages'
/// examples. An example's own `test` folder runs on this computer and visits
/// nothing.
final _deviceTests = RegExp(
  r'^(?:packages/[^/]+/)?integration_test/|^packages/[^/]+/example/(?!test/)',
);

/// The files among those that people write addresses into. A runner's project
/// files and build scripts, `CMakeLists.txt` too, name their tools' own sites.
final _writtenByHand = RegExp(
  r'(?<!/CMakeLists)\.(?:dart|json|yaml|yml|csv|tsv|txt|env)$',
);

/// Hosts that a device test or an example may name side by side: public test
/// films, the pages made for trying a check's widget, where the compatibility
/// repositories lie (`extension-link` judges the bundles and the repository
/// lists there, and no other file), and what `flutter create` writes into a
/// pubspec's comments.
const _harmlessHosts = {
  'test-streams.mux.dev',
  'devstreaming-cdn.apple.com',
  'placehold.co',
  'raw.githubusercontent.com',
  'demo.turnstile.workers.dev',
  'seleniumbase.io',
  '2captcha.com',
  'dart.dev',
  'flutter.dev',
};

/// A list of real sites in [text], the text of the repo-relative [path]: one
/// violation, at the second site, when a device test or a package's example
/// names two or more. Which sites a device test visits is said on its command
/// line (`--dart-define=SITES=URL,URL`), and the lists stay outside the
/// repository.
///
/// A host that points nowhere doesn't count, nor one of [_harmlessHosts]. The
/// scan reads text, not syntax: a list, a map, one string with commas or
/// semicolons and a comment count the same. It sees addresses alone: a host
/// without `https://` before it looks like any other word with a dot.
List<Violation> siteListViolations(String path, String text) {
  if (!_deviceTests.hasMatch(path) || !_writtenByHand.hasMatch(path)) {
    return const [];
  }
  final sites = <String>{};
  final lines = text.replaceAll(r'\/', '/').split('\n');
  for (var i = 0; i < lines.length; i++) {
    for (final match in _url.allMatches(lines[i])) {
      // One string may hold several.
      for (final part in match.group(0)!.split(_nextUrl)) {
        final link = _Link.parse(part.replaceFirst(_trailingPunctuation, ''));
        if (link.isSynthetic || _harmlessHosts.contains(link.host)) continue;
        sites.add(link.host);
      }
      if (sites.length > 1) {
        return [
          Violation(
            rule: 'site-list',
            path: path,
            line: i + 1,
            detail:
                'a list of real sites: ${sites.join(', ')}. Take them from '
                '--dart-define=SITES and skip without it; the list itself '
                'stays outside the repository. A made-up site is '
                'films.example or site.test.',
          ),
        ];
      }
    }
  }
  return const [];
}

/// What stands before another address in the same string.
final _nextUrl = RegExp(r'(?:,|;|%2C|%3B)(?=https?://)', caseSensitive: false);

/// A script that defines `getStreams`, which is what a Nuvio provider exports
/// and the host calls. A definition is `function getStreams`, `getStreams = ...`,
/// `getStreams: ...` or a method `getStreams(...) {`; a call or a lookup, such
/// as `module.exports.getStreams`, is not one.
final _getStreamsDefinition = RegExp(
  r'\bfunction\s*\*?\s*getStreams\b'
  r'|\bgetStreams\s*=(?![=>])'
  r'|\bgetStreams\s*:'
  r'|(?:^|[\s,{;])(?:async\s+)?getStreams\s*\([^)]*\)\s*\{',
  multiLine: true,
);

const _scriptExtensions = ['.js', '.mjs', '.cjs'];

/// What kind of extension manifest the JSON [text] is, or null: a Nuvio
/// manifest (a top-level `scrapers` list), a CloudStream repository (a
/// `pluginLists` key), or a Stremio manifest (`id`, `resources` and `types`).
/// Text that is not a JSON object is not a manifest.
String? _manifestKind(String text) {
  final Object? json;
  try {
    json = jsonDecode(text.startsWith('\u{FEFF}') ? text.substring(1) : text);
  } on FormatException {
    return null;
  }
  if (json is! Map<String, dynamic>) return null;
  if (json['scrapers'] is List) return "a Nuvio manifest (a 'scrapers' list)";
  if (json.containsKey('pluginLists')) {
    return "a CloudStream repository (a 'pluginLists' key)";
  }
  if (json.containsKey('id') &&
      json.containsKey('resources') &&
      json.containsKey('types')) {
    return "a Stremio manifest ('id', 'resources' and 'types')";
  }
  return null;
}

/// The extension files and manifests among [paths], repo-relative, in the order
/// given: files named `*.cs3` or `*.sky`, JSON files that are a manifest, and
/// scripts that define `getStreams`. SkyStream's own extension folders are
/// skipped. [read] returns a file's text and is called only for a JSON or script
/// file outside them.
List<Violation> bundleViolations(
  Iterable<String> paths,
  String Function(String path) read,
) {
  const advice =
      'Third-party extensions stay out of the repository (DMCA risk); '
      "SkyStream's own live in assets/plugins/ and packages/cs3_engine/.";
  final violations = <Violation>[];
  for (final path in paths) {
    if (_ownExtensionFolders.any(path.startsWith)) continue;
    final name = path.substring(path.lastIndexOf('/') + 1).toLowerCase();
    String? reason;
    var line = 0;
    if (name.endsWith('.cs3') || name.endsWith('.sky')) {
      reason = 'an extension file';
    } else if (name.endsWith('.json')) {
      reason = _manifestKind(read(path));
    } else if (_scriptExtensions.any(name.endsWith)) {
      final text = read(path);
      final definition = _getStreamsDefinition.firstMatch(text);
      if (definition != null) {
        reason = "a script that defines 'getStreams', a provider's entry point";
        line = '\n'.allMatches(text.substring(0, definition.start)).length + 1;
      }
    }
    if (reason != null) {
      violations.add(
        Violation(
          rule: 'extension-bundle',
          path: path,
          line: line,
          detail: '$reason. $advice',
        ),
      );
    }
  }
  return violations;
}

/// Every file git tracks or would add, repo-relative, sorted: `git ls-files
/// --cached --others --exclude-standard`, which only reads and respects
/// `.gitignore`. Entries that are not regular files on disk are left out: a
/// file deleted from the working tree but not yet from the index, a symlink,
/// a submodule. Run this from the repository root, as `flutter test` does.
List<String> trackedOrNewFiles() {
  final result = Process.runSync('git', [
    'ls-files',
    '--cached',
    '--others',
    '--exclude-standard',
    '-z', // NUL-separated and never quoted, whatever the file's name
  ], stdoutEncoding: utf8);
  if (result.exitCode != 0) {
    throw StateError(
      'git ls-files failed (${result.exitCode}): ${result.stderr}',
    );
  }
  final paths = {
    for (final path in (result.stdout as String).split('\x00'))
      if (path.isNotEmpty) path,
  }.toList()..sort();
  return [
    for (final path in paths)
      if (FileSystemEntity.typeSync(path, followLinks: false) ==
          FileSystemEntityType.file)
        path,
  ];
}
