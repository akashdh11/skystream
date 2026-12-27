/// The person's debrid setup: which service, with what code, and what the app
/// says of it (plan 6G, R14 to R16).
///
/// - **Its three entries** are the ones v2 wrote to the secure store
///   ([SecureKeys.debridProvider], [SecureKeys.debridApiKey],
///   [SecureKeys.debridUsername]), so a person who set debrid up in v2 keeps it
///   (Ruling 2I-7).
/// - **A plain mark beside them** ([DebridMark]) says whether there is a setup,
///   and holds none of it. So whoever has none is never asked for the password
///   of a locked key ring, by a play or by a page.
/// - **[debridSettingsProvider]** is the setup, for a play. Its first read asks
///   the store, so nobody watches it to draw something:
/// - **[debridStandingProvider]** is what a page shows. It asks nobody, and
///   [debridLook] has the store asked for it.
/// - **[DebridKeeper]** has the setup, and is the only one that changes it.
///
/// **The code is nowhere else.** No log, error, `toString`, mark or standing
/// holds it: what is logged is a failure's type.
library;

import 'dart:async' show Completer, Timer;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show
        PrefKeys,
        Preferences,
        SecureKeys,
        SecureStore,
        SecureStorePress,
        V2Importer;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/debrid_answer.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show debridServiceProvider;
import 'package:skystream/common/profiles/last_restore.dart' show LastRestore;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/common/riverpod/provider_failure.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'debrid_settings.g.dart';

/// The person's debrid setup, v2's: the service, the code and the account's
/// name.
class DebridConfig {
  final DebridProvider provider;
  final String apiKey;
  final String? username;

  /// Which setup of this launch it is: the number goes up with each one that is
  /// read, saved or switched off. A refusal names its setup by it, since it may
  /// come after a new code was saved ([DebridKeeper.refused]).
  final int setup;

  const DebridConfig({
    this.provider = DebridProvider.none,
    this.apiKey = '',
    this.username,
    this.setup = 0,
  });

  /// Whether debrid is set up: a service, and a code that isn't blank.
  bool get isConfigured =>
      provider != DebridProvider.none && apiKey.trim().isNotEmpty;
}

/// Debrid that is off.
const _off = DebridConfig();

/// [code] as a header can hold it, and as it is kept: without spaces, line ends
/// and invisible characters, which come along when it is copied from a page.
/// Dart's own error over such a header quotes the whole code.
String debridCodeOf(String code) => code.replaceAll(_notInACode, '');

final RegExp _notInACode = RegExp(r'[^\x21-\x7E]');

// -- What came of a check, and of a save ---------------------------------------

/// Why a service didn't take a code, or why it wasn't kept.
enum DebridFault {
  /// The service's own word for a wrong code: the one clear no.
  refused,

  /// It has locked or banned the account.
  locked,

  /// It refuses this network: a VPN's, or a provider's.
  blocked,

  /// It got too many requests.
  tooMany,

  /// It has trouble of its own.
  service,

  /// It gave no answer in time, or none at all.
  noAnswer,

  /// The device has no connection.
  offline,

  /// Its answer can't be read: a web page, or something of another shape.
  unreadable,

  /// It says something else, in words of its own ([DebridRefusal.message]).
  said,

  /// The device couldn't keep the code: the secure store refused it, and so did
  /// the app's settings. A full disk, for instance.
  unwritable,

  /// No code was given, and the store won't say right now which one is kept.
  keptUnread,

  /// No code was given, and none is kept for this service.
  noCode,
}

/// What a service answers when it is asked about a code.
@immutable
sealed class DebridChecked {
  const DebridChecked();
}

/// The code is good: its account came back.
final class DebridAccount extends DebridChecked {
  const DebridAccount({this.name, this.premium});

  /// The account's name, or null when it has none.
  final String? name;

  /// Whether the account is paid, or null when the service doesn't say.
  final bool? premium;
}

/// The code isn't known to be good.
final class DebridRefusal extends DebridChecked {
  const DebridRefusal(this.fault, {this.message});

  final DebridFault fault;

  /// The service's own words, for [DebridFault.said] alone: one line of 200
  /// characters at most, with the code cut out.
  final String? message;
}

/// What came of [DebridSettings.save] and [DebridSettings.clear].
@immutable
sealed class DebridSaved {
  const DebridSaved();
}

/// It is done, and [debridStandingProvider] says what there is now.
final class DebridKept extends DebridSaved {
  const DebridKept();
}

/// Nothing has changed, for [why].
///
/// After [DebridFault.unwritable] debrid may be off instead: the old setup
/// couldn't be put back either.
final class DebridNotKept extends DebridSaved {
  const DebridNotKept(this.why);

  final DebridRefusal why;
}

/// Whoever asked went away before anything was written.
final class DebridSaveStopped extends DebridSaved {
  const DebridSaveStopped();
}

// -- What the app says of it ---------------------------------------------------

/// How debrid stands, as far as the app knows without asking anybody.
@immutable
sealed class DebridStanding {
  const DebridStanding();

  /// What tells two of a kind apart, for `==`.
  List<Object?> get _facts => const [];

  @override
  bool operator ==(Object other) {
    if (other is! DebridStanding || other.runtimeType != runtimeType) {
      return false;
    }
    final (mine, theirs) = (_facts, other._facts);
    return mine.indexed.every((fact) => theirs[fact.$1] == fact.$2);
  }

  @override
  int get hashCode => Object.hashAll([runtimeType, ..._facts]);
}

/// It isn't set up.
final class DebridOff extends DebridStanding {
  const DebridOff();
}

/// Nobody knows yet: there is no mark, and the store hasn't been asked. So it
/// is on a fresh install, and at the first start after v2.
final class DebridNotKnown extends DebridStanding {
  const DebridNotKnown();
}

/// It is set up, says the mark. The store hasn't been asked in this launch.
final class DebridOn extends DebridStanding {
  const DebridOn({this.premium});

  /// Whether the account is paid, or null when nobody has said.
  final bool? premium;

  @override
  List<Object?> get _facts => [premium];
}

/// It is set up, and the store has given the code.
final class DebridConnected extends DebridStanding {
  const DebridConnected(this.service, {this.name, this.premium});

  final DebridProvider service;

  /// The account's name, or null when it isn't known.
  final String? name;

  /// Whether the account is paid, or null when nobody has said.
  final bool? premium;

  @override
  List<Object?> get _facts => [service, name, premium];
}

/// [service] says that the code is wrong, as a play found out (R16). It lives
/// for the launch, until the next save or a play that the service accepts.
final class DebridRefused extends DebridStanding {
  const DebridRefused(this.service);

  final DebridProvider service;

  @override
  List<Object?> get _facts => [service];
}

/// The store was asked and didn't say. Debrid is off until it does.
final class DebridUnreadable extends DebridStanding {
  const DebridUnreadable({required this.wasSetUp});

  /// Whether there is a code that can't be read, by the mark. False when nobody
  /// knows whether there is one: a Linux without a key ring never says.
  final bool wasSetUp;

  @override
  List<Object?> get _facts => [wasSetUp];
}

/// How debrid stands. Watching it asks nobody: it begins with what the mark
/// says, and [DebridKeeper] tells it the rest. It has turned to
/// [DebridRefused] by the time a play that found that out has its answer.
@Riverpod(keepAlive: true)
class DebridStandingNotifier extends _$DebridStandingNotifier {
  @override
  DebridStanding build() =>
      switch (DebridMark.of(ref.read(preferencesProvider))) {
        null => const DebridNotKnown(),
        DebridMark(setUp: false) => const DebridOff(),
        DebridMark(:final premium) => DebridOn(premium: premium),
      };

  void _say(DebridStanding standing) => state = standing;
}

/// Whether the service doesn't take the code any more, which waits for the person
/// in Settings: the dot on its item, and the line of Accounts.
final debridWaits = debridStandingProvider.select(
  (standing) => standing is DebridRefused,
);

/// Has the store say how debrid stands, for whoever shows it and watches this:
/// once each time they come, and only where there may be a code to read (6G-R14).
/// On Linux that can open the window for the password of a locked key ring. What
/// the store answered it keeps, also that it can't be read: the form asks anew, and
/// so does [DebridKeeper] once a locked key ring was opened for something else.
@riverpod
void debridLook(Ref ref) {
  switch (ref.read(debridStandingProvider)) {
    case DebridOn() || DebridNotKnown() || DebridUnreadable():
      ref.read(debridSettingsProvider.future).ignore();
    case DebridOff() || DebridConnected() || DebridRefused():
  }
}

// -- The mark ------------------------------------------------------------------

/// What [PrefKeys.debridMark] says: whether debrid is set up, the kind of
/// account, and when that was checked. No code is in it, no name and no service.
@immutable
final class DebridMark {
  const DebridMark.setUp({this.premium, this.checked})
    : setUp = true,
      isCleared = false;

  /// Debrid is off. It is [isCleared] when somebody has taken it out, and not when
  /// the app has only found none: an import from version 2 that is tried again
  /// brings a setup back there alone.
  const DebridMark.off({this.isCleared = false})
    : setUp = false,
      premium = null,
      checked = null;

  final bool setUp;
  final bool isCleared;

  /// Whether the account is paid, or null when nobody has said.
  final bool? premium;

  /// When the service last took the code, or null when it was kept unchecked.
  final DateTime? checked;

  /// The mark in [prefs], or null when there is none, or none that can be read:
  /// not known yet, so the store is asked.
  static DebridMark? of(Preferences prefs) =>
      switch (prefs.peek(PrefKeys.debridMark)?.split(':')) {
        ['off'] => const DebridMark.off(),
        ['off', 'cleared'] => const DebridMark.off(isCleared: true),
        ['on', final kind, final checked] => DebridMark.setUp(
          premium: switch (kind) {
            'premium' => true,
            'free' => false,
            _ => null,
          },
          checked: switch (int.tryParse(checked)) {
            final at? => DateTime.fromMillisecondsSinceEpoch(at),
            null => null,
          },
        ),
        _ => null,
      };

  /// As it is stored.
  String get text {
    if (!setUp) return isCleared ? 'off:cleared' : 'off';
    final kind = switch (premium) {
      true => 'premium',
      false => 'free',
      null => '',
    };
    return 'on:$kind:${checked?.millisecondsSinceEpoch ?? ''}';
  }
}

// -- The settings, as a play reads them ----------------------------------------

/// The debrid setup, for a play (Ruling 2I-20): `.future` waits for the store's
/// answer, asked once in a launch, and not at all when the mark says that there
/// is no setup.
///
/// **A store that won't say** gives debrid off, at once and without a retry
/// (Ruling 2I-23, I5). That isn't kept while the mark says that there is a
/// setup: whoever reads it next has the store asked again. Those who read it at
/// once, or one after the other in one play, share the ask. Without a mark there
/// may be nothing to ask for, and on a Linux each ask can open the window for
/// the password of a locked keyring: no play asks again in that launch. A form
/// does, by invalidating this provider before it reads it.
///
/// Don't watch it to show something. A page watches [debridStandingProvider], and
/// [debridLook] while somebody looks at it.
@Riverpod(keepAlive: true, retry: neverRetry)
class DebridSettings extends _$DebridSettings {
  @override
  Future<DebridConfig> build() async {
    final keeper = ref.read(debridKeeperProvider);
    final config = await keeper.read();
    if (config == null && keeper._asksAgain) _askAgainNext();
    // Newer than what was read, if a save has ended meanwhile.
    return keeper._held ?? _off;
  }

  /// Keeps [code] for [service], once the service has taken it (R14).
  ///
  /// The check is under [scope], the form's: once that is cancelled, nothing is
  /// written (R15). [unchecked] is "Save anyway": the service isn't asked.
  /// Without a [code], null or blank, the one that is kept for [service] is
  /// checked again, and stays where it lies. [DebridProvider.none] is [clear].
  Future<DebridSaved> save(
    DebridProvider service,
    String? code, {
    bool unchecked = false,
    required CallScope scope,
  }) => ref
      .read(debridKeeperProvider)
      .save(service, code, unchecked: unchecked, scope: scope);

  /// Switches debrid off, and deletes the code and the name.
  Future<DebridSaved> clear() => ref.read(debridKeeperProvider).clear();

  void _show(DebridConfig? config) {
    state = AsyncData(config ?? _off);
    if (config == null) _askAgainNext();
  }

  /// Has whoever comes next ask the store, which wouldn't say.
  ///
  /// A turn of the event loop later, so that those who wait for this answer go
  /// on with it first: one play may read the settings twice. And not while
  /// somebody watches, who would have a locked store asked without end.
  void _askAgainNext() {
    Timer? next;
    void later() {
      next?.cancel();
      next = Timer(Duration.zero, () {
        if (ref.mounted && ref.isPaused) ref.invalidateSelf();
      });
    }

    ref
      ..onDispose(() => next?.cancel())
      // It is read, or watched, no more.
      ..onCancel(later);
    later();
  }
}

// -- The keeper ----------------------------------------------------------------

/// The app's [DebridKeeper], one for the launch: [DebridSettings] is made anew
/// each time the store has to be asked again.
@Riverpod(keepAlive: true)
DebridKeeper debridKeeper(Ref ref) => DebridKeeper(ref);

/// Keeps the debrid setup: reads it, and changes it, one change at a time.
///
/// **The order of a change** makes sure that a stop anywhere leaves debrid off
/// or as it was, never one service with the other's code, which the next play
/// would send to the wrong company: the mark goes first, so that the store is
/// asked after a stop; then the service; the code and the name are written; the
/// service comes, and last the mark. A write that fails has the old setup put
/// back, in the same order.
///
/// **A play in the middle of a change** gets the setup as it was, or none when
/// that isn't known.
final class DebridKeeper {
  DebridKeeper(this._ref);

  final Ref _ref;

  /// The setup, or null while it isn't known.
  DebridConfig? _held;

  /// The ask of the store that is out.
  Future<DebridConfig?>? _reading;

  /// Whether the next play asks a store that didn't say: by the mark, there is a
  /// setup.
  bool _asksAgain = false;

  /// Whether the three entries are being changed. Nobody reads them then.
  bool _writing = false;

  /// The last change that took its turn, or null when none has it.
  Future<void>? _turn;

  int _setups = 0;

  /// The setup. The store is asked for it once in a launch, and not at all when
  /// the mark says that there is none. Null when it didn't say, or when
  /// it can't be asked right now.
  Future<DebridConfig?> read() {
    if (_held != null || _writing) return Future.value(_held);
    // Not at once: whoever asks may be a provider that is being built, which
    // may tell the standing nothing.
    return _reading ??= Future.microtask(_read)
        .whenComplete(() => _reading = null);
  }

  Future<DebridConfig?> _read() async {
    DebridMark? mark;
    try {
      final prefs = _ref.read(preferencesProvider);
      mark = DebridMark.of(prefs);
      if (mark case DebridMark(setUp: false)) return _hold(_off, mark);
      final store = _ref.read(secureStoreProvider);
      final service = DebridProvider.fromId(
        await store.read(SecureKeys.debridProvider),
      );
      final code = await store.read(SecureKeys.debridApiKey) ?? '';
      final name = await store.read(SecureKeys.debridUsername);
      final config = DebridConfig(
        provider: service,
        apiKey: code,
        username: name,
      );
      // The mark never says "not set up" over a code: one without its service
      // was left by a change that was stopped. And a store may say "nothing"
      // where it couldn't read, as Windows' does over a file that is held:
      // against a mark that says "set up" one such answer isn't enough, and the
      // next launch asks again. Nor does it say so before v2's data is here: a
      // setup of v2's still lies in its box then, and the import takes a mark
      // for a person's word.
      final v2IsHere =
          prefs.peek(PrefKeys.v2ImportVersion) >= V2Importer.version;
      final now = config.isConfigured
          ? mark ?? const DebridMark.setUp()
          : code.isEmpty && mark == null && v2IsHere
          ? const DebridMark.off()
          : null;
      if (now?.text != mark?.text) await _setMark(prefs, now?.text);
      return _hold(config, now);
    } on Object catch (error) {
      final type = providerFailureCause(error).runtimeType;
      talker.warning('Debrid: its settings could not be read ($type)');
      _asksAgain = mark != null;
      _say(DebridUnreadable(wasSetUp: mark != null));
      _waitForKeyRing();
      return null;
    }
  }

  /// Whether [_keyRingOpened] will be called.
  bool _waits = false;

  void _waitForKeyRing() {
    if (_waits || !_ref.mounted) return;
    _waits = true;
    _ref.onDispose(_ref.read(secureStoreProvider).whenOpened(_keyRingOpened));
  }

  /// Somebody has unlocked the key ring for something else. It is asked now without
  /// a question, so what stands of debrid is right again by itself.
  void _keyRingOpened() {
    // An ask that is out has its answer soon, and a change says itself how it went.
    if (_reading != null || _writing) return;
    if (_ref.read(debridStandingProvider) is! DebridUnreadable) return;
    _ref
      ..invalidate(debridSettingsProvider)
      ..read(debridSettingsProvider.future).ignore();
  }

  /// See [DebridSettings.save].
  Future<DebridSaved> save(
    DebridProvider service,
    String? code, {
    required bool unchecked,
    required CallScope scope,
  }) {
    if (service == DebridProvider.none) return clear();
    return _inTurn(() async {
      // Closed, or gone, while it waited for its turn.
      if (_isOver(scope)) return const DebridSaveStopped();
      final asks = _asksTheStore;
      if (asks) _ref.read(secureStoreProvider).askAgain();
      // What is there now, to put back; and an ask that is out would otherwise
      // read half of what is written here.
      await Future.any<void>([read(), scope.whenCancelled]);
      if (_isOver(scope)) return const DebridSaveStopped();
      final held = _held;
      final kept = held != null && held.isConfigured && held.provider == service
          ? debridCodeOf(held.apiKey)
          : '';
      final typed = debridCodeOf(code ?? '');
      final wanted = typed.isEmpty ? kept : typed;
      if (wanted.isEmpty) {
        return DebridNotKept(
          DebridRefusal(
            held == null ? DebridFault.keptUnread : DebridFault.noCode,
          ),
        );
      }
      final asBefore = wanted == kept;
      if (unchecked && asBefore) return const DebridKept();

      DebridAccount? account;
      if (!unchecked) {
        final checked = await _ref
            .read(debridServiceProvider)
            .verify(provider: service, apiKey: wanted, scope: scope);
        if (_isOver(scope)) return const DebridSaveStopped();
        switch (checked) {
          case DebridAccount():
            account = checked;
          case DebridRefusal(:final fault):
            if (asBefore && fault == DebridFault.refused) refused(held!.setup);
            return DebridNotKept(checked);
        }
      }
      // A play may have asked the store anew meanwhile.
      while (_reading != null && !scope.isCancelled) {
        await Future.any<void>([read(), scope.whenCancelled]);
      }
      // From here to the first write nothing waits: a cancel is seen, or it
      // comes too late.
      if (_isOver(scope)) return const DebridSaveStopped();
      final mark = DebridMark.setUp(
        premium: account?.premium,
        checked: account == null ? null : DateTime.now(),
      );
      if (asBefore) return _confirm(held!, account?.name, mark);
      if (!asks) _ref.read(secureStoreProvider).askAgain();
      return _change(
        DebridConfig(
          provider: service,
          apiKey: wanted,
          username: account?.name,
        ),
        mark,
      );
    });
  }

  /// Whether nobody waits for a save any more: the form of [scope] is closed, or
  /// the app has torn down what held it.
  bool _isOver(CallScope scope) => scope.isCancelled || !_ref.mounted;

  /// Whether [read] goes to the store. A key ring that was left locked is asked
  /// again only right before a call that comes, and once for a press: a change
  /// that ends before it would leave the question to whatever the app wants next
  /// by itself.
  bool get _asksTheStore =>
      _held == null &&
      (DebridMark.of(_ref.read(preferencesProvider))?.setUp ?? true);

  /// See [DebridSettings.clear].
  Future<DebridSaved> clear() => _inTurn(() async {
    if (!_ref.mounted) return const DebridSaveStopped();
    final asks = _asksTheStore;
    if (asks) _ref.read(secureStoreProvider).askAgain();
    do {
      await read();
    } while (_reading != null);
    if (!_ref.mounted) return const DebridSaveStopped();
    final mark = DebridMark.of(_ref.read(preferencesProvider));
    // Nothing is there, so the store isn't asked to delete it.
    if (mark case DebridMark(setUp: false)) return const DebridKept();
    if (!asks) _ref.read(secureStoreProvider).askAgain();
    return _change(_off, const DebridMark.off(isCleared: true));
  });

  /// Notes what the service says of the code of [held], which it has taken again:
  /// that its account is called [name] now, and [mark].
  ///
  /// The service and the code stay as they lie. People save an unchanged form to
  /// see whether their code works, and nothing that ends half way may cost it.
  Future<DebridSaved> _confirm(
    DebridConfig held,
    String? name,
    DebridMark mark,
  ) async {
    if (name != held.username) {
      final store = _ref.read(secureStoreProvider)..askAgain();
      try {
        await _writeName(store, name);
      } on Object catch (error) {
        talker.warning(
          "Debrid: the account's name could not be kept (${error.runtimeType})",
        );
      }
      if (!_ref.mounted) return const DebridKept();
    }
    await _setMark(_ref.read(preferencesProvider), mark.text);
    _hold(
      DebridConfig(
        provider: held.provider,
        apiKey: held.apiKey,
        username: name,
      ),
      mark,
    );
    _show();
    return const DebridKept();
  }

  /// Makes [next] the setup, with [mark] beside it.
  Future<DebridSaved> _change(DebridConfig next, DebridMark mark) async {
    final prefs = _ref.read(preferencesProvider);
    final store = _ref.read(secureStoreProvider);
    final before = _held;
    final marked = prefs.peek(PrefKeys.debridMark);
    // Whether the old setup is no longer whole.
    var gone = false;
    _writing = true;
    try {
      await prefs.set(PrefKeys.debridMark, null);
      await store.delete(SecureKeys.debridProvider);
      gone = true;
      await _fill(store, next);
      _hold(next, mark);
    } on Object catch (error) {
      talker.warning(
        'Debrid: a setup could not be kept (${error.runtimeType})',
      );
      if (!gone || await _putBack(store, before)) {
        await _setMark(prefs, marked);
      } else {
        _held = null;
        _say(const DebridNotKnown());
      }
      _show();
      return const DebridNotKept(DebridRefusal(DebridFault.unwritable));
    } finally {
      _writing = false;
    }
    await _setMark(prefs, mark.text);
    next.isConfigured
        ? LastRestore.noteSignIn(SecureKeys.debridApiKey)
        : LastRestore.noteSignOut(SecureKeys.debridApiKey);
    _show();
    return const DebridKept();
  }

  /// Whether [before] is back in the store, after a change that failed half way.
  /// What wasn't known can't be put back.
  Future<bool> _putBack(SecureStore store, DebridConfig? before) async {
    try {
      // The write of the new one may have failed late.
      await store.delete(SecureKeys.debridProvider);
      await _fill(store, before ?? _off);
      return before != null;
    } on Object catch (error) {
      talker.warning(
        'Debrid: the old setup could not be put back (${error.runtimeType})',
      );
      return false;
    }
  }

  /// Writes [config] where no service is named: the service comes last.
  static Future<void> _fill(SecureStore store, DebridConfig config) async {
    if (!config.isConfigured) {
      await store.delete(SecureKeys.debridApiKey);
      await store.delete(SecureKeys.debridUsername);
      return;
    }
    await store.write(SecureKeys.debridApiKey, config.apiKey);
    await _writeName(store, config.username);
    await store.write(SecureKeys.debridProvider, config.provider.id);
  }

  /// Writes the account's [name], or deletes the old one.
  static Future<void> _writeName(SecureStore store, String? name) =>
      name == null
      ? store.delete(SecureKeys.debridUsername)
      : store.write(SecureKeys.debridUsername, name);

  /// Notes [mark], or takes it away. One that can't be noted is no failure: the
  /// store is asked then, at the next launch.
  Future<void> _setMark(Preferences prefs, String? mark) async {
    try {
      await prefs.set(PrefKeys.debridMark, mark);
    } on Object catch (error) {
      talker.warning('Debrid: its mark was not kept (${error.runtimeType})');
    }
  }

  /// [config] is the setup from now on, and [mark] what is known of it.
  DebridConfig _hold(DebridConfig config, DebridMark? mark) {
    final held = _held = DebridConfig(
      provider: config.provider,
      apiKey: config.apiKey,
      username: config.username,
      setup: ++_setups,
    );
    _say(_connected(held, mark));
    return held;
  }

  static DebridStanding _connected(DebridConfig config, DebridMark? mark) =>
      config.isConfigured
      ? DebridConnected(
          config.provider,
          name: config.username,
          premium: mark?.premium,
        )
      : const DebridOff();

  /// The service has said that the code of [setup] is wrong. An answer about a
  /// setup that is no longer there says nothing of the one that is.
  void refused(int setup) {
    final held = _held;
    if (held == null || held.setup != setup || !held.isConfigured) return;
    _say(DebridRefused(held.provider));
  }

  /// The service has accepted the code of [setup].
  void accepted(int setup) {
    final held = _held;
    if (held == null || held.setup != setup || !_ref.mounted) return;
    if (_ref.read(debridStandingProvider) is! DebridRefused) return;
    _say(_connected(held, DebridMark.of(_ref.read(preferencesProvider))));
  }

  void _say(DebridStanding standing) {
    if (!_ref.mounted) return;
    _ref.read(debridStandingProvider.notifier)._say(standing);
  }

  /// Has [debridSettingsProvider] give what is held now.
  void _show() {
    if (!_ref.mounted) return;
    _ref.read(debridSettingsProvider.notifier)._show(_held);
  }

  /// Runs [action] once every one before it has ended.
  Future<T> _inTurn<T>(Future<T> Function() action) async {
    final before = _turn;
    final ended = Completer<void>();
    final turn = _turn = ended.future;
    if (before != null) await before;
    try {
      return await action();
    } finally {
      if (identical(_turn, turn)) _turn = null;
      ended.complete();
    }
  }
}
