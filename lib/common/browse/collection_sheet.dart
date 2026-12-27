/// Sorting a title into the person's collections (batch 1, part 12): the sheet with
/// a tick for each, and the small form for a collection's name.
library;

import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfAlertAction,
        NfAlertRole,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfForm,
        NfTextField,
        NfToast,
        NfToastKind,
        NfToasts,
        OverlayIntent,
        kNoListCount,
        showNfAdaptive,
        showNfForm;
import 'package:sky_data/sky_data.dart'
    show Bookmark, CollectionStore, TitleCollection;
import 'package:skystream/common/browse/collection_parts.dart';
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider, collectionStoreProvider;
import 'package:skystream/common/data/try_write.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The list's group: its rows' stops are `collections.<place>`.
const String _group = 'collections';

/// "Add to a collection" for the title that [title] is the bookmark of, whether it
/// is kept yet or not: the first collection that is ticked bookmarks it.
Future<void> showAddToCollection(BuildContext context, Bookmark title) async {
  final store = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(bookmarkStoreProvider);
  String? url;
  if (await store.contains(title.url)) {
    url = title.url;
  } else if (title.madeFrom case final from?) {
    // The same title may be kept under another address, made from the same card.
    url = (await store.watchMadeFrom(from).first)?.url;
  }
  if (!context.mounted) return;
  await showCollections(
    context,
    name: title.title,
    url: url,
    bookmark: () async {
      await store.addOrKeep(title);
      return title.url;
    },
  );
}

/// Opens the person's collections, to tick those that the title called [name] is to
/// be in. [url] is what its bookmark is kept under, or null while it has none: then
/// [bookmark] makes one, before the first tick, and gives its address, or null when
/// it couldn't, which it has said itself.
///
/// Each tick is written at once, and taken back when it is refused, which a message
/// says. With no collection yet, the form for the first one's name opens instead.
Future<void> showCollections(
  BuildContext context, {
  required String name,
  required String? url,
  required Future<String?> Function() bookmark,
}) async {
  final store = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(collectionStoreProvider);
  final toasts = NfToasts.of(context);
  final page = Directionality.of(context);
  final l10n = AppLocalizations.of(context)!;
  final all = await store.watchAll().first;
  if (!context.mounted) return;
  if (all.isEmpty) {
    final called = await showCollectionNameForm(context);
    if (called == null) return;
    final added = await tryWrite(toasts, () async {
      final kept = url ?? await bookmark();
      if (kept == null) return false;
      await store.make(called, url: kept);
      return true;
    }, refused: l10n.settingsNotSavedUndone);
    if (added ?? false) {
      toasts.show(
        NfToast(
          l10n.collectionAdded(keptInOwnDirection(called, page: page)),
          kind: NfToastKind.success,
        ),
      );
    }
    return;
  }
  final having = url == null ? const <String>{} : await store.having(url);
  if (!context.mounted) return;
  await showNfAdaptive<void>(
    context,
    intent: OverlayIntent.picker,
    title: l10n.collectionAdd,
    subtitle: inOwnDirection(context, name),
    scrollable: false,
    builder: (_) => _Collections(
      store: store,
      all: all,
      having: having,
      url: url,
      bookmark: bookmark,
    ),
  );
}

/// Asks for a collection's name, starting from [name], the one it has. Completes
/// with the new one, or with null when the person leaves it.
Future<String?> showCollectionNameForm(BuildContext context, {String? name}) {
  final l10n = AppLocalizations.of(context)!;
  return showNfForm<String>(
    context,
    title: name == null ? l10n.collectionNew : l10n.collectionRename,
    builder: (_) => _NameForm(name: name ?? ''),
  );
}

class _Collections extends StatefulWidget {
  const _Collections({
    required this.store,
    required this.all,
    required this.having,
    required this.url,
    required this.bookmark,
  });

  final CollectionStore store;

  /// The collections there were as it opened.
  final List<TitleCollection> all;

  /// Those of them that had the title.
  final Set<String> having;

  final String? url;

  final Future<String?> Function() bookmark;

  @override
  State<_Collections> createState() => _CollectionsState();
}

class _CollectionsState extends State<_Collections> {
  late final Stream<List<TitleCollection>> _all = widget.store.watchAll();
  late final Set<String> _ticked = {...widget.having};

  /// Those whose tick somebody has changed here.
  final Set<String> _pressed = {};

  /// The address the title is kept under, once it is.
  late String? _url = widget.url;

  /// The last tick being written: the next one waits for it.
  Future<Object?> _turn = Future.value();

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(String id, {required bool isTicked}) {
    if (!mounted) return;
    setState(() => isTicked ? _ticked.add(id) : _ticked.remove(id));
  }

  void _toggle(String id) {
    final isTicked = !_ticked.contains(id);
    _pressed.add(id);
    _show(id, isTicked: isTicked);
    unawaited(
      _write(
        (url) => widget.store.put(
          url,
          into: {if (isTicked) id},
          outOf: {if (!isTicked) id},
        ),
      ).then((done) {
        if (!done) _show(id, isTicked: !isTicked);
      }),
    );
  }

  /// Has the title bookmarked, if it isn't yet, and then does [change] with its
  /// address. Says whether that has been written.
  Future<bool> _write(Future<void> Function(String url) change) {
    final toasts = NfToasts.of(context);
    final refused = AppLocalizations.of(context)!.settingsNotSavedUndone;
    final done = _turn.then(
      (_) => tryWrite(toasts, () async {
        final url = _url ?? await _bookmark();
        if (url == null) return false;
        await change(url);
        return true;
      }, refused: refused).then((done) => done ?? false),
    );
    _turn = done;
    return done;
  }

  /// Makes the bookmark. One that somebody takes back is in its former collections
  /// again.
  Future<String?> _bookmark() async {
    final url = _url = await widget.bookmark();
    if (url == null) return null;
    final back = await widget.store.having(url);
    if (mounted) setState(() => _ticked.addAll(back.difference(_pressed)));
    return url;
  }

  Future<void> _make() async {
    final name = await showCollectionNameForm(context);
    if (name == null || !mounted) return;
    await _write(
      (url) async =>
          _show(await widget.store.make(name, url: url), isTicked: true),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final extent = CollectionRow.heightOf(context);
    return StreamBuilder<List<TitleCollection>>(
      stream: _all,
      initialData: widget.all,
      builder: (context, snapshot) {
        final all = snapshot.data ?? widget.all;
        final places = {for (final (at, one) in all.indexed) one.id: at};
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: (all.length + 1) * extent,
                ),
                child: FocusGroup(
                  id: _group,
                  kind: FocusGroupKind.list,
                  child: ListView.builder(
                    controller: _scroll,
                    padding: EdgeInsets.zero,
                    itemExtent: extent,
                    itemCount: all.length + 1,
                    semanticChildCount: kNoListCount,
                    findChildIndexCallback: (key) => switch (key) {
                      ValueKey<String>(value: '') => all.length,
                      ValueKey<String>(:final value) => places[value],
                      _ => null,
                    },
                    itemBuilder: (context, at) {
                      final one = at < all.length ? all[at] : null;
                      return KeyedSubtree(
                        key: ValueKey<String>(one?.id ?? ''),
                        child: one == null
                            ? CollectionRow(
                                picture: const CollectionArt.add(),
                                name: l10n.collectionNew,
                                onTap: () => unawaited(_make()),
                                stopId: '$_group.new',
                                order: at,
                              )
                            : CollectionRow(
                                picture: CollectionArt(first: one.first),
                                name: one.name,
                                line: l10n.collectionTitles(one.count),
                                check: _ticked.contains(one.id),
                                autofocus: at == 0,
                                onTap: () => _toggle(one.id),
                                stopId: '$_group.$at',
                                order: at,
                              ),
                      );
                    },
                  ),
                ),
              ),
            ),
            SizedBox(height: context.nf.spacing.s16),
            NfButton(
              label: l10n.librarySelectDone,
              style: NfButtonStyle.filled,
              stopId: 'collections-done',
              onPressed: () => unawaited(Navigator.of(context).maybePop()),
            ),
          ],
        );
      },
    );
  }
}

class _NameForm extends StatefulWidget {
  const _NameForm({required this.name});

  final String name;

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  late final _text = TextEditingController(text: widget.name);
  bool _isFaulty = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final name = _text.text.trim();
    if (!TitleCollection.isName(name)) return setState(() => _isFaulty = true);
    NfForm.close(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NfForm(
      fields: [
        NfTextField(
          controller: _text,
          label: l10n.collectionName,
          error: _isFaulty
              ? l10n.collectionNameFault(TitleCollection.longestName)
              : null,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (_isFaulty) setState(() => _isFaulty = false);
          },
          onSubmitted: (_) => _save(),
          stopId: 'form.name',
        ),
      ],
      actions: [
        NfAlertAction(
          id: 'cancel',
          label: l10n.cancel,
          onPressed: () => NfForm.close(context),
        ),
        NfAlertAction(
          id: 'save',
          label: l10n.save,
          role: NfAlertRole.main,
          onPressed: _save,
        ),
      ],
    );
  }
}
