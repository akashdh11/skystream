import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/accounts/service_check.dart'
    show ServiceRefusal;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/tmdb_key.dart'
    show TmdbKeyCheck, keepTmdbKey, tmdbKeyCheckProvider;
import 'package:skystream/common/settings/settings.dart' show SettingLoss;
import 'package:skystream/features/settings/presentation/service_form.dart';
import 'package:skystream/features/settings/presentation/service_setup.dart';

const String _field = 'key';

/// The form for a TMDB key of the person's own. An empty field goes back to the
/// next key in line, and asks nobody.
ServiceForm<String> tmdbKeyForm(TmdbKeyCheck check, {required String now}) =>
    ServiceForm(
      service: 'TMDB',
      help: (l10n) => l10n.accountTmdbHelp,
      fields: [
        ServiceField(
          _field,
          ServiceFieldKind.key,
          label: (l10n) => l10n.apiKey,
          value: now,
          refusal: ServiceRefusal.key,
        ),
      ],
      link: Uri.parse('https://www.themoviedb.org/settings/api'),
      linkLabel: (l10n) => l10n.accountGetKey,
      // TMDB's page shows two things to copy. The longer one, a token in three
      // parts with dots between, is for another way of asking.
      faultIn: (typed) => '.'.allMatches(typed[_field]!).length == 2
          ? (field: _field, text: (l10n) => l10n.accountTmdbLongToken)
          : null,
      ask: (typed, stopped) async {
        final key = typed[_field]!;
        return (
          keep: key,
          check: key.isEmpty ? null : await check(key, stopped: stopped),
        );
      },
    );

/// Asks for a TMDB key, tries it, and puts it in force at once: for Settings'
/// row, and for a page that has nothing to show without one (contract 3). It
/// completes with whether something was saved.
Future<bool> showTmdbKeyForm(BuildContext context, WidgetRef ref) =>
    setUpService(
      context,
      rowId: 'integrations.tmdb',
      form: tmdbKeyForm(
        ref.read(tmdbKeyCheckProvider),
        now: ref.read(preferencesProvider).peek(PrefKeys.tmdbApiKey) ?? '',
      ),
      keep: keepTmdbKey,
      loss: SettingLoss.untilClosed,
    );
