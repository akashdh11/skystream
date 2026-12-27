// The catalog's typed errors (plan 2H-2, Ruling 2H-12): a stable kind each,
// and a message safe to keep.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  const system = ExtensionSystem.skystream;
  const subject = 'skystream:r.test';

  /// What a check that waits for a person names: its host, never a label.
  const host = 'r.test';

  /// One error of each kind, with [cause].
  List<CatalogError> everyKind(Object? cause) => [
    CatalogNotARepository(system: system, subject: subject, cause: cause),
    CatalogUnreachable(system: system, subject: subject, cause: cause),
    CatalogNeedsPerson(system: system, subject: host, cause: cause),
    CatalogTooLarge(
      system: system,
      subject: subject,
      limitBytes: 4194304,
      cause: cause,
    ),
    CatalogBadArchive(system: system, subject: subject, cause: cause),
    CatalogIncompatible(system: system, subject: subject, cause: cause),
    CatalogAlreadyAdded(system: system, subject: subject, cause: cause),
    CatalogSystemOff(system: system, subject: subject, cause: cause),
    CatalogNotListed(system: system, subject: subject, cause: cause),
    CatalogNameClash(system: system, subject: subject, cause: cause),
    CatalogUnexpected(system: system, subject: subject, cause: cause),
  ];

  test('each kind has its stable name', () {
    expect(
      [for (final error in everyKind(null)) error.kind],
      [
        'notARepository',
        'unreachable',
        'needsPerson',
        'tooLarge',
        'badArchive',
        'incompatible',
        'alreadyAdded',
        'systemOff',
        'notListed',
        'nameClash',
        'unexpected',
      ],
    );
    for (final error in everyKind(null)) {
      expect(error.system, system);
      expect(error.subject, error is CatalogNeedsPerson ? host : subject);
    }
  });

  test('a message is cut, its addresses cut to their host, and it has no '
      'exception prefix', () {
    final long = Exception(
      'no repository at https://r.test/k3y5ecret/repo.json ${'x' * 1000}',
    );
    for (final error in everyKind(long)) {
      final message = error.message;
      expect(message.length, lessThanOrEqualTo(500), reason: error.kind);
      expect(message, isNot(contains('k3y5ecret')), reason: error.kind);
      expect('$error', isNot(contains('k3y5ecret')), reason: error.kind);
      expect(message, isNot(startsWith('Exception:')), reason: error.kind);
      expect(message, isNot(contains('Exception:')), reason: error.kind);
    }

    final unreachable = everyKind(long)[1];
    expect(unreachable.message, hasLength(500));
    expect(unreachable.message, startsWith('skystream:r.test'));
    expect(unreachable.message, contains('https://r.test/'));

    // An error's own words come without its prefix, whatever the cause.
    for (final cause in [
      Exception("That shortcode doesn't exist"),
      const FormatException("That shortcode doesn't exist", '<html>k3y'),
      StateError("That shortcode doesn't exist"),
      "That shortcode doesn't exist",
    ]) {
      final message = CatalogNotARepository(
        system: system,
        subject: subject,
        cause: cause,
      ).message;
      expect(
        message,
        "skystream:r.test is not a repository: That shortcode doesn't exist",
        reason: '${cause.runtimeType}',
      );
    }
  });

  test("a cause's type prefix goes, whatever the type", () {
    String said(Object cause) => CatalogUnreachable(
      system: system,
      subject: subject,
      cause: cause,
    ).message;

    expect(
      said(const SocketException('Connection refused')),
      'skystream:r.test could not be reached: Connection refused',
    );
    expect(
      said(
        HttpException(
          'Connection closed',
          uri: Uri.parse('https://r.test/k3y5ecret/repo.json'),
        ),
      ),
      'skystream:r.test could not be reached: Connection closed, '
      'uri = https://r.test/…',
    );
    expect(
      said(ArgumentError('no list')),
      'skystream:r.test could not be reached: no list',
    );
    // Only a type's prefix: a text of the catalog's own is kept whole, and
    // so is a cause whose text has no prefix.
    expect(
      said('Note: the list is empty'),
      'skystream:r.test could not be reached: Note: the list is empty',
    );
    expect(
      said(Uri.parse('https://r.test/repo.json')),
      'skystream:r.test could not be reached: https://r.test/…',
    );
  });

  test('a local path is replaced, wherever it is', () {
    String said(Object cause) => CatalogBadArchive(
      system: system,
      subject: subject,
      cause: cause,
    ).message;

    expect(
      said(
        const FileSystemException(
          'Cannot open file',
          '/Users/some one/Library/plugins/x.sky',
          OSError('No such file or directory', 2),
        ),
      ),
      'skystream:r.test is not a usable plugin archive: Cannot open file, '
      "path = '<path>' (OS Error: No such file or directory, errno = 2)",
    );
    expect(
      said(
        const FileSystemException(
          'Cannot delete',
          r'C:\Users\someone\AppData\plugins\x.cs3',
        ),
      ),
      'skystream:r.test is not a usable plugin archive: Cannot delete, '
      "path = '<path>'",
    );
    expect(
      said('no room at /Users/someone/plugins or C:/Users/someone/x'),
      'skystream:r.test is not a usable plugin archive: no room at <path> '
      'or <path>',
    );
    // An address is cut to its host, never taken for a path; a relative
    // path, and a word with a slash, are kept.
    expect(
      said('fetched https://r.test/k3y5ecret/x.sky into a/b, and/or c'),
      'skystream:r.test is not a usable plugin archive: fetched '
      'https://r.test/… into a/b, and/or c',
    );
  });

  test('a protocol-relative address is cut to its host, as any address is '
      '(Ruling 2H-28)', () {
    String said(Object cause) => CatalogUnreachable(
      system: system,
      subject: subject,
      cause: cause,
    ).message;

    expect(
      said('no list at //r.test/k3y5ecret/repo.json'),
      'skystream:r.test could not be reached: no list at //r.test/…',
    );
    // A query or a fragment ends its host, and goes with the rest of it
    // (Ruling 2H-31).
    for (final address in ['//r.test?token=s3cr3t', '//r.test#s3cr3t']) {
      final message = said('no list at $address');
      expect(
        message,
        'skystream:r.test could not be reached: no list at //r.test/…',
        reason: address,
      );
      expect(message, isNot(contains('s3cr3t')), reason: address);
    }
    // Its user and password go, and its port stays, as an address's do.
    expect(
      said("mirror '//user:pa55@cdn.test:8443/k3y5ecret/x' failed"),
      "skystream:r.test could not be reached: mirror '//cdn.test:8443/…' "
      'failed',
    );
    // A doubled slash with no host after it is a local path; one inside a
    // word is neither.
    expect(
      said('none at ///Users/someone/x, nor a//b'),
      'skystream:r.test could not be reached: none at <path>, nor a//b',
    );
  });

  test('an unexpected error says its cause type alone', () {
    final error = CatalogUnexpected(
      system: system,
      subject: subject,
      cause: StateError('k3y'),
    );
    expect(error.message, 'StateError');
    expect('$error', isNot(contains('k3y')));
  });

  // Plan 2J (Ruling 2J-18): a catalog stores a failed check as the error's
  // text, its kind first, so a screen reads the kind back and says it in the
  // person's language.
  test('catalogErrorKindOf reads each kind back from toString, and nothing '
      'from plain text', () {
    for (final cause in [
      null,
      'it went wrong',
      Exception('no answer at https://r.test/k3y5ecret/repo.json'),
    ]) {
      for (final error in everyKind(cause)) {
        expect(catalogErrorKindOf('$error'), error.kind, reason: '$error');
      }
    }
    // A check stored before plan 2J, or imported from v2, names no kind.
    for (final text in [
      null,
      '',
      'StateError',
      'skystream:r.test could not be reached',
      'unreachable',
      'unreachable:no space',
      'Unreachable: another case',
      'unknown: no kind of the eleven',
      ' unreachable: not at the start',
    ]) {
      expect(catalogErrorKindOf(text), isNull, reason: '$text');
    }
  });
}
