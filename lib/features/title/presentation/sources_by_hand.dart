import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfAlertAction,
        NfAlertRole,
        NfArtwork,
        NfContext,
        NfForm,
        NfMediaRow,
        NfTextField,
        showNfForm;
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/title/application/sources_by_hand.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the form of the search by hand was closed with: the title to ask for,
/// or null in it to go back to the page's own.
typedef ByHandChoice = ({NuvioAim? aim});

/// Asks which title Nuvio's scrapers are to be asked for (plan 4D, 4D-R14),
/// over the panel that [request] opened. Completes with the choice, or with null
/// when the person leaves it as it was. [aim] is what they are asked for now, if
/// that was said by hand.
///
/// The field starts with that title's name, all of it selected, and TMDB's
/// matches for what it says stand under it: a press takes one. An id works at
/// once, and is all that works without a TMDB key. Search, and Enter in the
/// field, take the first.
///
/// A sheet over the keyboard on a phone, a dialog on a tablet and a desktop, and
/// in the panel's own place on a TV, where the keyboard waits for OK. Its stops
/// are `form.title`, `form.match.<id>`, `form.cancel`, `form.reset` and
/// `form.search`.
Future<ByHandChoice?> showSourcesByHand(
  BuildContext context, {
  required SourcesRequest request,
  NuvioAim? aim,
}) => showNfForm<ByHandChoice>(
  context,
  title: AppLocalizations.of(context)!.sourcesByHand,
  builder: (_) => _SourcesByHandForm(request: request, aim: aim),
);

/// What [aim] is called where a person reads it: "Low Orbit, 2019", or the id
/// it was given by.
String nameOfAim(AppLocalizations l10n, NuvioAim aim) => switch (aim) {
  NuvioAim(:final title?, :final year?) => partsInARow(l10n, [title, '$year']),
  NuvioAim(:final title?) => title,
  NuvioAim(:final id) => id.startsWith('tt') ? id : l10n.sourcesByHandId(id),
};

class _SourcesByHandForm extends ConsumerStatefulWidget {
  const _SourcesByHandForm({required this.request, required this.aim});

  final SourcesRequest request;
  final NuvioAim? aim;

  @override
  ConsumerState<_SourcesByHandForm> createState() => _SourcesByHandFormState();
}

class _SourcesByHandFormState extends ConsumerState<_SourcesByHandForm> {
  late final _found = sourcesByHandProvider(widget.request);
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    final aim = widget.aim;
    final text = aim == null
        ? widget.request.title.item.title
        : aim.title ?? _typedFor(aim);
    _text = TextEditingController.fromValue(
      TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      ),
    );
    // Its state may not change while the form is built.
    Future.microtask(() {
      if (mounted) ref.read(_found.notifier).read(_text.text, atOnce: true);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// What a person types for [aim], known by its id alone.
  static String _typedFor(NuvioAim aim) => switch (aim) {
    NuvioAim(:final id) when id.startsWith('tt') => id,
    NuvioAim(:final id, kind: final kind?) =>
      'themoviedb.org/${kind == TmdbKind.tv ? 'tv' : 'movie'}/$id',
    NuvioAim(:final id) => 'tmdb:$id',
  };

  void _take(NuvioAim? aim) => NfForm.close(context, (aim: aim));

  /// Search, or Enter: the first title. While the text is still looked up, that
  /// goes at once and nothing is taken: nobody has seen what it finds.
  void _search() {
    final first = ref.read(_found).first;
    if (first != null) return _take(first);
    ref.read(_found.notifier).read(_text.text, atOnce: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final view = ref.watch(_found);
    final kinds = kindsByHand(widget.request);
    return NfForm(
      help: l10n.sourcesByHandHelp,
      fields: [
        NfTextField(
          controller: _text,
          label: l10n.sourcesByHandField,
          hint: 'themoviedb.org/movie/603',
          autofocus: true,
          clearLabel: l10n.searchClearQuery,
          textInputAction: TextInputAction.search,
          helper: view.note == ByHandNote.needsKey
              ? l10n.sourcesByHandNeedsKey
              : null,
          error: switch (view.note) {
            ByHandNote.imdbNeedsKey => l10n.sourcesByHandImdbNeedsKey,
            ByHandNote.otherKind =>
              kinds.contains(TmdbKind.tv)
                  ? l10n.sourcesByHandIsFilm
                  : l10n.sourcesByHandIsSeries,
            _ => null,
          },
          onChanged: ref.read(_found.notifier).read,
          onSubmitted: (_) => _search(),
          stopId: 'form.title',
        ),
        if (view.matches.isNotEmpty ||
            view.note == ByHandNote.noMatch ||
            view.note == ByHandNote.failed)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Beside an id that was found in the text, too.
              if (view.note == ByHandNote.noMatch ||
                  view.note == ByHandNote.failed)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    view.note == ByHandNote.failed
                        ? l10n.sourcesByHandFailed
                        : l10n.noResultsFound,
                    style: context.nf.typography.body.copyWith(
                      color: context.nf.colors.text2,
                    ),
                  ),
                ),
              for (final (at, match) in view.matches.indexed)
                _Match(
                  key: ValueKey((match.id, match.kind)),
                  match: match,
                  isFilm: (match.kind ?? kinds.first) == TmdbKind.movie,
                  // A film and a series can have one number.
                  stopId: match.kind == TmdbKind.movie
                      ? 'form.match.film.${match.id}'
                      : 'form.match.${match.id}',
                  order: at,
                  onTap: () => _take(match),
                ),
            ],
          ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        if (widget.aim != null)
          NfAlertAction(
            id: 'reset',
            label: l10n.sourcesByHandReset,
            onPressed: () => _take(null),
          ),
        NfAlertAction(
          id: 'search',
          label: l10n.search,
          role: NfAlertRole.main,
          busy: view.isAsking,
          onPressed: _search,
        ),
      ],
    );
  }
}

/// A title to choose: its poster, its name, its year and its kind. One that is
/// known by its id alone has that for a name.
class _Match extends StatelessWidget {
  const _Match({
    super.key,
    required this.match,
    required this.isFilm,
    required this.stopId,
    required this.order,
    required this.onTap,
  });

  final NuvioAim match;
  final bool isFilm;
  final String stopId;
  final int order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final title = match.title;
    return NfMediaRow(
      art: NfArtwork.expand(url: match.posterUrl, kind: ArtworkKind.poster),
      title: title == null
          ? nameOfAim(l10n, match)
          : inOwnDirection(context, title),
      subtitle: [
        if (match.year case final year?) '$year',
        isFilm ? l10n.movie : l10n.series,
      ].join(' · '),
      onTap: onTap,
      stopId: stopId,
      order: order,
    );
  }
}
