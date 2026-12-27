import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/common/accounts/subtitle_service_checks.dart';
import 'package:skystream/features/settings/presentation/service_form.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the app signs in to OpenSubtitles with. Each may be empty: without a
/// key it uses the one of its own, if this build has one, and without a name
/// and a password it searches as nobody in particular.
@immutable
final class OpenSubtitlesAccount {
  /// The person's [key], [username] and [password].
  const OpenSubtitlesAccount({
    this.key = '',
    this.username = '',
    this.password = '',
  });

  /// The person's own key.
  final String key;

  /// Their name there.
  final String username;

  /// Their password there.
  final String password;

  /// What is there and what isn't, never what it is.
  @override
  String toString() =>
      'OpenSubtitlesAccount('
      '${key.isEmpty ? 'no key' : 'a key'}, '
      '${username.isEmpty ? 'no name' : 'a name'}, '
      '${password.isEmpty ? 'no password' : 'a password'})';
}

const String _keyField = 'key';
const String _nameField = 'name';
const String _passwordField = 'password';

/// The form for OpenSubtitles. The name and the password come first where the
/// app has a key of its own, as every official build has: who opens it there
/// comes to sign in.
///
/// All of it empty goes back to that key, and asks nobody.
ServiceForm<OpenSubtitlesAccount> openSubtitlesForm(
  SubtitleServiceChecks checks, {
  required OpenSubtitlesAccount now,
}) {
  final builtIn = checks.openSubtitlesBuiltIn;
  final key = ServiceField(
    _keyField,
    ServiceFieldKind.key,
    label: (l10n) => builtIn ? l10n.accountKeyOptional : l10n.apiKey,
    value: now.key,
    refusal: ServiceRefusal.key,
  );
  return ServiceForm(
    service: 'OpenSubtitles',
    help: (l10n) => l10n.openSubtitlesAuthSubtitle,
    fields: [
      if (!builtIn) key,
      ServiceField(
        _nameField,
        ServiceFieldKind.name,
        label: (l10n) => l10n.username,
        value: now.username,
      ),
      ServiceField(
        _passwordField,
        ServiceFieldKind.password,
        label: (l10n) => l10n.password,
        value: now.password,
        refusal: ServiceRefusal.signIn,
      ),
      if (builtIn) key,
    ],
    link: Uri.parse('https://www.opensubtitles.com/users/sign_up'),
    linkLabel: (l10n) => l10n.accountCreate,
    faultIn: (typed) {
      if (typed.values.every((text) => text.isEmpty)) return null;
      if (!builtIn && typed[_keyField]!.isEmpty) {
        return (field: _keyField, text: (l10n) => l10n.accountKeyNeeded);
      }
      return _halfSignIn(typed);
    },
    ask: (typed, stopped) async {
      final account = OpenSubtitlesAccount(
        key: typed[_keyField]!,
        username: typed[_nameField]!,
        password: typed[_passwordField]!,
      );
      return (
        keep: account,
        check: typed.values.every((text) => text.isEmpty)
            ? null
            : await checks.openSubtitles(
                key: account.key,
                username: account.username,
                password: account.password,
                stopped: stopped,
              ),
      );
    },
  );
}

/// The form for SubDL, which gives nothing without a key. Whoever has none at
/// hand signs in here instead, and the key is fetched: the password is for that
/// alone, and is not kept.
ServiceForm<String> subDlForm(
  SubtitleServiceChecks checks, {
  required String now,
}) => ServiceForm(
  service: 'SubDL',
  help: (l10n) => l10n.subDlAuthSubtitle,
  fields: [
    ServiceField(
      _keyField,
      ServiceFieldKind.key,
      label: (l10n) => l10n.apiKey,
      value: now,
      refusal: ServiceRefusal.key,
    ),
    ServiceField(
      _nameField,
      ServiceFieldKind.email,
      label: (l10n) => l10n.email,
      over: (l10n) => l10n.accountSubDlFetch,
    ),
    ServiceField(
      _passwordField,
      ServiceFieldKind.password,
      label: (l10n) => l10n.password,
      refusal: ServiceRefusal.signIn,
    ),
  ],
  link: Uri.parse('https://subdl.com/panel/api'),
  linkLabel: (l10n) => l10n.accountGetKey,
  faultIn: _halfSignIn,
  ask: (typed, stopped) async {
    // Both of these start empty: who has filled them in wants the key that is
    // there now, whatever the field above holds.
    if (typed[_nameField]!.isNotEmpty) {
      final (:key, :check) = await checks.fetchSubDlKey(
        email: typed[_nameField]!,
        password: typed[_passwordField]!,
        stopped: stopped,
      );
      return (keep: key, check: check);
    }
    final key = typed[_keyField]!;
    return (
      keep: key,
      check: key.isEmpty ? null : await checks.subDl(key, stopped: stopped),
    );
  },
);

/// The form for SubSource, which works without a key, and better with one.
ServiceForm<String> subSourceForm(
  SubtitleServiceChecks checks, {
  required String now,
}) => ServiceForm(
  service: 'SubSource',
  help: (l10n) => l10n.subSourceAuthSubtitle,
  fields: [
    ServiceField(
      _keyField,
      ServiceFieldKind.key,
      label: (l10n) => l10n.accountKeyOptional,
      value: now,
      refusal: ServiceRefusal.key,
    ),
  ],
  link: Uri.parse('https://subsource.net/dashboard/profile'),
  linkLabel: (l10n) => l10n.accountGetKey,
  ask: (typed, stopped) async {
    final key = typed[_keyField]!;
    return (
      keep: key,
      check: key.isEmpty ? null : await checks.subSource(key, stopped: stopped),
    );
  },
);

/// A name without a password, or the other way round: said under the empty one.
ServiceFault? _halfSignIn(ServiceEntries typed) {
  final noName = typed[_nameField]!.isEmpty;
  if (noName == typed[_passwordField]!.isEmpty) return null;
  return (
    field: noName ? _nameField : _passwordField,
    text: (AppLocalizations l10n) => l10n.accountBothOrNeither,
  );
}
