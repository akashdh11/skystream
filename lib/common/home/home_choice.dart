/// Home's choice (plan 3D, Ruling 3D-8; R3-20): the provider a person chose
/// for Home, kept in `activeProviderId` in the Home-providers view's form, or
/// none. Its first read moves v2's forms into the view's, and retires v2's
/// CloudStream note.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show redactAddresses;
import 'package:sky_data/sky_data.dart'
    show PrefKeys, Preferences, ProfilePreferences;
import 'package:sky_extensions/sky_extensions.dart' show CloudStreamProviderId;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, homeProviderOriginOf;

part 'home_choice.g.dart';

/// What Home's choice holds (Ruling 3D-8): the chosen id alone, so that what
/// watches it is built again only when the choice changes.
///
/// Hand-written values (Ruling 2J-11): equal by kind and id.
@immutable
sealed class HomeChoiceState {
  const HomeChoiceState();
}

/// Nothing is chosen: no choice was stored, or the one stored named no
/// provider.
final class HomeUnchosen extends HomeChoiceState {
  const HomeUnchosen();

  @override
  bool operator ==(Object other) => other is HomeUnchosen;

  @override
  int get hashCode => (HomeUnchosen).hashCode;

  @override
  String toString() => 'HomeUnchosen()';
}

/// Home shows no provider: `activeProviderId` holds `'__NONE__'`
/// ([PrefKeys.noActiveProvider]).
///
/// v2 wrote `'__NONE__'` for a person's "none", and also when it cleared a
/// provider a full sync missed, so it is not always a person's choice (M16(a)).
final class HomeShowsNothing extends HomeChoiceState {
  const HomeShowsNothing();

  @override
  bool operator ==(Object other) => other is HomeShowsNothing;

  @override
  int get hashCode => (HomeShowsNothing).hashCode;

  @override
  String toString() => 'HomeShowsNothing()';
}

/// The provider [providerId] is chosen.
///
/// Its [toString] holds its id, any address in it cut to its host: a
/// CloudStream id carries its provider's own name, which is the plugin's
/// text.
final class HomeChosen extends HomeChoiceState {
  const HomeChosen(this.providerId);

  /// The Home-providers view's id: `skystream:<pkg>`,
  /// `skystream:<pkg>::<sub>` or `cs3:<plugin id>/<name>`.
  final String providerId;

  @override
  bool operator ==(Object other) =>
      other is HomeChosen && other.providerId == providerId;

  @override
  int get hashCode => Object.hash(HomeChosen, providerId);

  @override
  String toString() => 'HomeChosen(${redactAddresses(providerId)})';
}

/// The Home-providers view's id that the stored choice [stored] names, or
/// null (Ruling 3D-8): pure.
/// - `cs3:…` that [CloudStreamProviderId.parse] reads is itself;
/// - `skystream:<rest>` is itself when `<rest>` is a stamp;
/// - anything else that is a stamp is v2's, and gives `skystream:` + it;
/// - else null.
///
/// A stamp is `<pkg>` or `<pkg>::<sub>`, split at the first `::`, with
/// `<pkg>` not empty and holding no `:`, and `<sub>` not empty. v2's "none",
/// `'__NONE__'` ([PrefKeys.noActiveProvider]), names no provider, though it
/// has a stamp's shape.
String? homeChoiceIdOf(String stored) {
  if (stored == PrefKeys.noActiveProvider) return null;
  if (homeProviderOriginOf(stored) != null) return stored;
  // v2 stored a SkyStream plugin's package name, and a sub-provider after it.
  final moved = '$_skyStreamPrefix$stored';
  return homeProviderOriginOf(moved) != null ? moved : null;
}

/// What the Home-providers view's SkyStream ids start with.
const String _skyStreamPrefix = 'skystream:';

/// Home's choice (Ruling 3D-8), over `activeProviderId`: the app's, for the
/// session (keep-alive). 3E's picker sets it; the feed watches it.
@Riverpod(keepAlive: true)
class HomeChoice extends _$HomeChoice {
  /// Reads `activeProviderId` and v2's CloudStream note
  /// (`cloudStreamHomeProvider`) once:
  /// 1. a value [homeChoiceIdOf] reads is chosen, its id written when it
  ///    differs from what is stored (v2's `pkg` and `pkg::sub`);
  /// 2. else, when no value is stored, or `'__NONE__'`, and the note reads as
  ///    a CloudStream provider's id, the note is chosen, and written: v2 wrote
  ///    `'__NONE__'` when it cleared the provider CloudStream left with;
  /// 3. else `'__NONE__'` shows nothing, and anything else is no choice, a
  ///    stored value that names nothing removed.
  ///
  /// The note is removed in every case, after the choice it makes is written.
  /// Nothing is awaited: a write that fails stops those after it, and the next
  /// launch's read makes them again.
  ///
  /// Then it follows `activeProviderId`, which the sync and a restored backup
  /// change too, as [homeChoiceIdOf] reads it. **It writes nothing of what it hears
  /// then:** that would go back into the sync as a choice of this device.
  @override
  HomeChoiceState build() {
    final prefs = ref.read(preferencesProvider);
    final changes = prefs
        .changesOf(const [PrefKeys.activeProviderId])
        .listen(
          (_) => state = _choiceIn(prefs.peek(PrefKeys.activeProviderId)),
        );
    ref.onDispose(changes.cancel);
    final stored = prefs.peek(PrefKeys.activeProviderId);
    final note = prefs.peek(PrefKeys.cloudStreamHomeProvider);
    final choice = _choiceIn(stored);
    if (choice case HomeChosen(providerId: final id)) {
      _settle(prefs, choose: id == stored ? null : id);
      return choice;
    }
    if ((stored == null || choice is HomeShowsNothing) &&
        note != null &&
        CloudStreamProviderId.parse(note) != null) {
      _settle(prefs, choose: note);
      return HomeChosen(note);
    }
    _settle(
      prefs,
      remove:
          choice is HomeUnchosen &&
          prefs.containsRaw(PrefKeys.activeProviderId.name),
    );
    return choice;
  }

  static HomeChoiceState _choiceIn(String? stored) {
    if (stored == PrefKeys.noActiveProvider) return const HomeShowsNothing();
    final id = stored == null ? null : homeChoiceIdOf(stored);
    return id == null ? const HomeUnchosen() : HomeChosen(id);
  }

  /// Chooses [provider], a ready entry of the Home-providers view: the state
  /// first, then its id and its name written.
  ///
  /// A picker offers ready entries alone (Ruling 3D-42(a)), and shows a
  /// pending or failed one as a row that can't be chosen: such an entry may
  /// never show. CloudStream's plugin-wide `cloudstream:<plugin id>` never
  /// does, since no entry is ever ready by that id and the next launch's read
  /// drops it; a SkyStream plugin's `skystream:<pkg>` does only if the plugin
  /// turns out to have a base provider. So an entry that isn't
  /// [SearchableState.ready] throws an [ArgumentError] at the call, the state
  /// and both stored keys left as they were.
  Future<void> choose(HomeProvider provider) {
    if (provider.state != SearchableState.ready) {
      throw ArgumentError.value(
        provider,
        'provider',
        'not ready (${provider.state.name}): a picker offers ready entries '
            'alone',
      );
    }
    return _choose(provider);
  }

  /// [choose]'s, once [provider] is known to be ready: the state set before
  /// [choose] returns, then the writes.
  Future<void> _choose(HomeProvider provider) async {
    final prefs = ref.read(preferencesProvider);
    state = HomeChosen(provider.id);
    await Future.wait<void>([
      prefs.set(PrefKeys.activeProviderId, provider.id),
      prefs.set(PrefKeys.activeProviderName, provider.name),
    ]);
  }

  /// Chooses no provider: the state first, then `'__NONE__'` written and the
  /// stored name removed.
  Future<void> chooseNothing() async {
    final prefs = ref.read(preferencesProvider);
    state = const HomeShowsNothing();
    await Future.wait<void>([
      prefs.set(PrefKeys.activeProviderId, PrefKeys.noActiveProvider),
      prefs.set(PrefKeys.activeProviderName, null),
    ]);
  }
}

/// Writes what [HomeChoice]'s first read settled, without waiting for it:
/// [choose] to `activeProviderId`, or the value removed when [remove], and
/// then v2's note removed, when one is stored. A write that fails stops the
/// rest.
void _settle(Preferences prefs, {String? choose, bool remove = false}) {
  Future<void> settle() async {
    if (choose != null) {
      await prefs.set(PrefKeys.activeProviderId, choose);
    } else if (remove) {
      await prefs.set(PrefKeys.activeProviderId, null);
    }
    if (prefs.containsRaw(PrefKeys.cloudStreamHomeProvider.name)) {
      await prefs.set(PrefKeys.cloudStreamHomeProvider, null);
    }
  }

  settle().ignore();
}
