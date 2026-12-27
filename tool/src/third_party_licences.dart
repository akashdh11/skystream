import 'dart:io';

import 'package:path/path.dart' as p;

/// Writes `licenses/third_party.txt`: the licences of all that the app ships and
/// that is no package of Dart's (plan 6F, ruling R5).
///
/// Flutter gathers the `LICENSE` file of every Dart package. It sees none of
/// what a package brings along: TorrServer with its Go modules, the libraries
/// and the Java of CloudStream's engine, the engine of the plugins, the Android
/// libraries. Their texts stand here, in one file that `pubspec.yaml` names
/// under `licenses:`, in the form Flutter splits: entries parted by a line of 80
/// hyphens, each with its names on top and an empty line below them.
///
/// The Go modules are read from the vendored sources, so a new one is in as soon
/// as `dart run tool/third_party_licences.dart` has run. A library of the
/// engine needs a line in [engineLibraries]. `test/tooling` has the test that
/// says so when either was forgotten.
class ThirdPartyLicences {
  ThirdPartyLicences(this.root);

  /// The repository root.
  final Directory root;

  static const String path = 'licenses/third_party.txt';

  static const String _engine = 'packages/cs3_engine/assets/engine';
  static const String _vendor = 'packages/flutter_torrent_server/go_src/vendor';

  static const String _apache = 'apache-2.0';
  static const String _mpl = 'mpl-2.0';

  /// Where the source of a part under the MPL is, which that licence asks to say.
  /// A Go module's name is its address.
  static const Map<String, String> _sources = {
    'Rhino': 'https://github.com/mozilla/rhino',
  };

  /// The parts under the GPL that ship changed: what of SkyStream's own source
  /// has them as they ship.
  static const Map<String, String> _changed = {
    'CloudStream': 'packages/cs3_engine/tool/patches has the change',
    'SkyStream Dev': 'server/src has it',
    'Streamlah': 'packages/cs3_engine has it',
    'TorrServer':
        'packages/flutter_torrent_server/go_src has the source as it ships',
  };

  /// The libraries that the Android builds of the app and of its own packages
  /// name, by the start of their coordinates, and what people know each by.
  static const Map<String, String> androidLibraries = {
    'androidx.': 'AndroidX',
    'com.android.tools:desugar_jdk_libs': 'desugar_jdk_libs',
    'com.fasterxml.jackson.': 'Jackson',
    'com.github.Blatzar:NiceHttp': 'NiceHttp',
    'com.github.teamnewpipe:NewPipeExtractor': 'NewPipeExtractor',
    'com.google.android.material:': 'Material Components for Android',
    'com.google.code.gson:': 'Gson',
    'com.lagradost.api:library': 'CloudStream',
    'com.local:torrentserver': 'TorrServer',
    'com.squareup.okhttp3:': 'OkHttp',
    'org.jetbrains.kotlin:': 'Kotlin',
    'org.jetbrains.kotlinx:kotlinx-coroutines': 'kotlinx.coroutines',
  };

  /// The libraries of CloudStream's engine, by the start of their file's name:
  /// what people know each by, and which file of `licenses/texts` is its
  /// licence, or the address of the source of one under the GPL.
  static const Map<String, (String, String)> engineLibraries = {
    'NewPipeExtractor': (
      'NewPipeExtractor',
      'https://github.com/TeamNewPipe/NewPipeExtractor',
    ),
    'NiceHttp': ('NiceHttp', 'https://github.com/Blatzar/NiceHttp'),
    'library-jvm': (
      'CloudStream',
      'https://github.com/recloudstream/cloudstream',
    ),
    'android-json': ('Android JSON', _apache),
    'annotation-jvm': ('AndroidX', _apache),
    'annotations': ('JetBrains annotations', _apache),
    'asm': ('ASM', 'asm'),
    'atomicfu-jvm': ('kotlinx.atomicfu', _apache),
    'charset-jvm': ('charset (Fleek Soft)', _apache),
    'collection-jvm': ('AndroidX', _apache),
    'cryptography': ('cryptography-kotlin', _apache),
    'd2j': ('dex2jar', _apache),
    'dex': ('dex2jar', _apache),
    'error_prone_annotations': ('Error Prone annotations', _apache),
    'gson': ('Gson', _apache),
    'io-core-jvm': ('fleeksoft-io', _apache),
    'jackson': ('Jackson', _apache),
    'jsoup': ('jsoup', 'jsoup'),
    'jsr305': ('JSR 305 annotations', _apache),
    'kotlin': ('Kotlin', _apache),
    'kotlinx-coroutines': ('kotlinx.coroutines', _apache),
    'kotlinx-datetime': ('kotlinx-datetime', _apache),
    'kotlinx-io': ('kotlinx-io', _apache),
    'kotlinx-serialization': ('kotlinx.serialization', _apache),
    'ksoup-jvm': ('Ksoup', 'ksoup'),
    'ktor': ('Ktor', _apache),
    'nanojson': ('nanojson', _apache),
    'okhttp': ('OkHttp', _apache),
    'okio-jvm': ('Okio', _apache),
    'protobuf-javalite': ('Protocol Buffers', 'protobuf'),
    'rhino': ('Rhino', 'rhino'),
    'runtime': ('Jetpack Compose', _apache),
    'slf4j-api': ('SLF4J', 'slf4j'),
    'stately': ('Stately', _apache),
    'ui': ('Compose Multiplatform', _apache),
  };

  /// The parts of the engine that are the app's own.
  static const Set<String> ownParts = {
    'android-stubs',
    'app-shims',
    'compose-screens',
    'engine-core',
    'engine-jvm',
    'framework-gen',
    'ui-core',
  };

  /// A vendored module whose sources came without the text its repository has.
  static const Map<String, String> _modulesWithoutText = {
    'github.com/anacrolix/publicip': _mpl,
  };

  /// The line of [engineLibraries] for the file [jar], the longest that fits, or
  /// null when it is one of [ownParts]. Throws for one that has no line.
  static (String, String)? libraryOf(String jar) {
    final name = p.basenameWithoutExtension(jar);
    if (ownParts.contains(name)) return null;
    String? found;
    for (final start in engineLibraries.keys) {
      final fits = name == start || name.startsWith('$start-');
      if (fits && start.length > (found?.length ?? 0)) found = start;
    }
    if (found == null) {
      throw StateError('$jar has no line in ThirdPartyLicences');
    }
    return engineLibraries[found];
  }

  /// The files of the engine's libraries, those of Compose in their own folder
  /// too, sorted.
  List<String> engineJars() => [
    for (final entry in _in(_engine).listSync(recursive: true))
      if (entry is File && entry.path.endsWith('.jar')) p.basename(entry.path),
  ]..sort();

  /// What the Android builds of the app and of its own packages name, sorted.
  /// The players' packages are left out: each has a THIRD_PARTY_NOTICES.md, and
  /// the texts for it in the LICENSE that Flutter gathers.
  List<String> androidCoordinates() {
    final own = [
      _in('android/app'),
      for (final entry in _in('packages').listSync())
        if (entry is Directory &&
            !File(p.join(entry.path, 'THIRD_PARTY_NOTICES.md')).existsSync())
          Directory(p.join(entry.path, 'android')),
    ];
    final builds = [
      for (final folder in own)
        for (final name in ['build.gradle', 'build.gradle.kts'])
          File(p.join(folder.path, name)),
    ];
    return {
      for (final build in builds)
        if (build.existsSync())
          for (final line in build.readAsLinesSync())
            ?_dependency.firstMatch(line)?[1],
    }.toList()..sort();
  }

  static final RegExp _dependency = RegExp(
    r'''^\s*(?:implementation|api|runtimeOnly|coreLibraryDesugaring)\b[ (]+["']([^"':]+:[^"':]+)''',
  );

  /// What stands in for a Go module, and its version, where the build replaces
  /// one.
  Map<String, String> goReplacements() => {
    for (final line in _file('$_vendor/modules.txt').readAsLinesSync())
      if (line.startsWith('# ') && line.contains(' => '))
        line.split(' ')[1]: line.split(' => ')[1],
  };

  /// The vendored Go modules that a package comes from, sorted.
  List<String> goModules() {
    final used = <String>{};
    var module = '';
    for (final line in _file('$_vendor/modules.txt').readAsLinesSync()) {
      if (line.startsWith('# ')) {
        module = line.split(' ')[1];
      } else if (!line.startsWith('#') && line.isNotEmpty) {
        used.add(module);
      }
    }
    return used.toList()..sort();
  }

  /// What the file has to hold.
  String text() {
    final entries = <String, Set<String>>{};
    final sources = <String, String>{..._sources};
    void add(String name, String text) =>
        (entries[text.trim()] ??= {}).add(name);

    for (final jar in engineJars()) {
      if (libraryOf(jar) case (final name, final licence)) {
        add(
          name,
          licence.startsWith('https://') ? _gpl(name, licence) : _text(licence),
        );
      }
    }
    add('Jackson', _text('jackson-notice'));
    add('Jackson', _text('jackson-kotlin-notice'));
    final replaced = goReplacements();
    for (final module in goModules()) {
      for (final text in _textsOf(module)) {
        add(module, text);
        if (!text.contains(_mplTitle)) continue;
        sources[module] = switch (replaced[module]?.split(' ')) {
          [final other, final version] =>
            'https://$other, version $version, which stands in for it',
          _ => 'https://${module.replaceFirst(RegExp(r'/v[0-9]+$'), '')}',
        };
      }
    }
    // Go's own library has the text of golang.org/x: the Go authors'. So has the
    // part that ties the server to a phone's app, which isn't vendored.
    for (final name in ['Go', 'golang.org/x/mobile']) {
      add(name, _textsOf('golang.org/x/net').first);
    }
    add(
      'TorrServer',
      _gpl('TorrServer', 'https://github.com/YouROK/TorrServer'),
    );
    // The watch party's rooms: on the server, whose source is here as well.
    add(
      'SkyStream Dev',
      'The server of the watch party, by Latrixz.\n\n'
          '${_gpl('SkyStream Dev', 'https://github.com/Latrixz/skystream-dev')}',
    );
    // What the engine of CloudStream's extensions has from Streamlah's, which
    // began as this app's own.
    add(
      'Streamlah',
      'Parts of the engine for CloudStream extensions, by Latrixz.\n\n'
          '${_gpl('Streamlah', 'https://github.com/Latrixz/streamlah')}',
    );
    add('QuickJS', _text('quickjs'));
    add(
      'Public Suffix List',
      'https://publicsuffix.org/list/public_suffix_list.dat\n\n${_text(_mpl)}',
    );
    add(
      "Mozilla's root certificates",
      'In the app for Windows. https://curl.se/ca/cacert.pem, made from '
          "Mozilla's own list: https://raw.githubusercontent.com/"
          'mozilla-firefox/firefox/refs/heads/release/security/nss/lib/ckfw/'
          'builtins/certdata.txt\n\n${_text(_mpl)}',
    );
    // What Android's builds take in beside the jars, and dx, which lies in one
    // of dex2jar's.
    for (final name in [
      'AndroidX',
      'Android dx',
      'Guava ListenableFuture',
      'JSpecify',
      'Material Components for Android',
      'Tink',
    ]) {
      add(name, _text(_apache));
    }
    add(
      'desugar_jdk_libs',
      'Classes of Java for older versions of Android. Their source: '
          'https://github.com/google/desugar_jdk_libs\n\n${_text('openjdk')}',
    );
    add('desugar_jdk_libs_configuration', _text('r8'));
    add('Microsoft Edge WebView2 SDK', _text('webview2'));
    add('Microsoft Edge WebView2 SDK', _text('webview2-notice'));
    add('OpenJDK', '$_javaSources\n\n${_text('openjdk')}');
    final java = [
      for (final entry in _in('licenses/texts/openjdk').listSync())
        if (entry is File && entry.path.endsWith('.md')) entry.path,
    ]..sort();
    for (final file in java) {
      add('OpenJDK', File(file).readAsStringSync());
    }
    add('libffi', 'In the app for iPhone and iPad.\n\n${_text('libffi')}');
    add(
      'ios-tools (OpenJDK Mobile)',
      'One file of it, symbol_keeper.cpp, is in the app for iPhone and iPad. '
          'Its source is at https://github.com/openjdk-mobile/ios-tools, commit '
          "f8524c91c012040e40e7f8af34e7a0f11af0da83, and the app's own at the "
          "address over the list of licences.\n\n${_text('agpl-3.0')}",
    );

    final written = [
      for (final MapEntry(key: text, value: names) in entries.entries)
        '${(names.toList()..sort()).join('\n')}\n\n'
            '${text.contains(_mplTitle) ? _sourcesOf(names, sources) : ''}'
            '$text\n',
    ]..sort();
    return written.join('\n${'-' * 80}\n');
  }

  static const String _mplTitle = 'Mozilla Public License';

  /// Where the source of each of [names] is. Throws for one nobody has named.
  String _sourcesOf(Set<String> names, Map<String, String> sources) {
    final lines = [
      for (final name in names.toList()..sort())
        // The two lists are their own source and say so above their licence,
        // and OpenJDK's text about its copy of the first does as well.
        if (!const {
          "Mozilla's root certificates",
          'OpenJDK',
          'Public Suffix List',
        }.contains(name))
          if (sources[name] case final source?)
            '$name: $source'
          else
            throw StateError('where is the source of $name, under the MPL?'),
    ];
    return lines.isEmpty
        ? ''
        : 'Where the source is:\n\n${lines.join('\n\n')}\n\n';
  }

  /// Whether the file is as it has to be.
  bool get isCurrent {
    final file = _file(path);
    return file.existsSync() && file.readAsStringSync() == text();
  }

  void write() => _file(path).writeAsStringSync(text());

  /// Where the source of the Java that the app brings is, as its licence asks.
  static const String _javaSources =
      'The Java of CloudStream extensions on computers and on iPhone and iPad. '
      'Its source: https://github.com/adoptium/jdk21u for computers; for iPhone '
      'and iPad https://github.com/openjdk/mobile, commit '
      'fc10224720ee1c109b1207daeba8878822bb5363, with three patches from '
      'https://github.com/1Selxo/Mangatan, commit '
      '8b516608909295b9f9fddc667a88a96c2ebf146c, which is under the GNU General '
      'Public License, version 3.';

  /// What a part under the GPL says: the licence itself is the app's own too,
  /// and stands there in full.
  String _gpl(String name, String source) {
    final changed = _changed[name];
    return '$name is free software under the GNU General Public License, '
        'version 3, as SkyStream is: its text stands under that name. It comes '
        'without any warranty.\n\nIts source: $source'
        '${changed == null ? '' : '\n\nSkyStream ships it changed. In '
                  "SkyStream's own source, at the address over the list of "
                  'licences, $changed.'}';
  }

  List<String> _textsOf(String module) {
    final folder = _in('$_vendor/$module');
    final files = [
      for (final entry in folder.listSync())
        if (entry is File && _licenceFile.hasMatch(p.basename(entry.path)))
          entry,
    ]..sort((a, b) => a.path.compareTo(b.path));
    if (files.isNotEmpty) {
      return [for (final file in files) file.readAsStringSync()];
    }
    final known = _modulesWithoutText[module];
    if (known == null) throw StateError('$module came without a licence');
    return [_text(known)];
  }

  static final RegExp _licenceFile = RegExp(
    r'^(?:licen[cs]e|copying|notice|patents)\b',
    caseSensitive: false,
  );

  String _text(String name) =>
      _file('licenses/texts/$name.txt').readAsStringSync().trim();

  File _file(String path) => File(p.join(root.path, path));
  Directory _in(String path) => Directory(p.join(root.path, path));
}
