import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Profile;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show ProfileOpened, profilesProvider;
import 'package:skystream/common/settings/settings.dart'
    show storedPrefProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/party/domain/party_room.dart'
    show PartyPerson;

part 'party_me.g.dart';

/// Who the viewer is to the others in a party, or null while no name is known. Every
/// way into one shows it in a field, and they can type another there.
///
/// The name typed for a party comes first, then the one of the profile that is open.
/// The face is the profile's.
@riverpod
class PartyMe extends _$PartyMe {
  String? _face;

  @override
  PartyPerson? build() {
    final profile = ref.watch(
      profilesProvider.select<Profile?>(
        (state) => switch (state.value) {
          ProfileOpened(:final profile) => profile,
          _ => null,
        },
      ),
    );
    _face = profile?.picture;
    final typed = ref.watch(storedPrefProvider(PrefKeys.partyName));
    final name = typed.isEmpty ? profile?.name ?? '' : typed;
    return name.isEmpty ? null : PartyPerson(name, face: _face);
  }

  /// Takes what was typed: a name is kept for the next party, and none is a guest,
  /// who is asked again.
  PartyPerson take(String typed) {
    final name = typed.trim();
    if (name.isEmpty) return PartyPerson('', face: _face);
    final me = PartyPerson(name, face: _face);
    if (me != state) {
      state = me;
      ref
          .read(preferencesProvider)
          .set(PrefKeys.partyName, name)
          .onError<Object>(
            (error, trace) => talker.handle(
              error,
              trace,
              'Watch party: the name was not kept',
            ),
          );
    }
    return me;
  }
}
