import 'package:flutter/widgets.dart';
import 'package:skystream/common/settings/settings_row.dart'
    show SettingsPageSpec;

/// Where a page that draws itself stands in Settings (contract 1, "A page that
/// draws itself"; plan 6C, R7). Such a page asks for it with [of], and follows
/// it; a page that doesn't ask isn't built again when it changes.
class SettingsBodyPlace extends InheritedWidget {
  const SettingsBodyPlace({
    super.key,
    required this.chosen,
    this.page,
    this.isBeside = false,
    this.partName,
    this.partStorage,
    this.link,
    required this.choose,
    required this.open,
    this.close,
    required super.child,
  });

  /// Whether the page is the place, and not only shown. Beside the list of the
  /// sections a page is drawn too when the keys merely rest on its section, and
  /// as Settings opens. A page that is only shown fetches nothing by itself.
  final bool chosen;

  /// The page of its own that is open in it, the last part of the place
  /// (`SettingsPageSpec.hasPage`); null for the page itself.
  final String? page;

  /// Whether a page of its own stands in this one, beside what else is on it, and
  /// not in its place ([SettingsPageSpec.beside]). It is so also while none is
  /// open. The page keeps its state then as [page] changes.
  ///
  /// Its focus group is a band then: the parts beside each other are groups in
  /// it, with an order. The group of a page of its own has that page's name,
  /// `settings-<place with hyphens>`, for whoever opens it with a key goes there.
  /// It stands in a [SettingsBodyPart].
  ///
  /// When the window grows or shrinks over that width, the page is another one,
  /// with a new State. What is typed in it, and what else is to last, it keeps in
  /// its `PageStorage`, where its lists keep what they are scrolled to.
  final bool isBeside;

  /// What a screen reader calls the page of its own that stands in this one, as
  /// it opens, or null for nothing ([SettingsBodyPart]).
  final String? partName;

  /// What that page keeps of itself, or null while none stands in this one: the
  /// same as when it takes the page's place ([SettingsBodyPart]).
  final PageStorageBucket? partStorage;

  /// How the header's buttons reach the page, or null in a frame that has none.
  final SettingsBodyLink? link;

  /// Makes the page the place, as a press inside it does anyhow. It does nothing
  /// when it is.
  final VoidCallback choose;

  /// Opens a page of its own, by the part it adds to the place. The stop that
  /// opened it is `<group>.<part>.open`: closing the page goes back to it.
  final ValueChanged<String> open;

  /// Closes the page of its own that is open; null while [page] is.
  final VoidCallback? close;

  /// The place [context] stands in, followed.
  static SettingsBodyPlace of(BuildContext context) {
    final place = context
        .dependOnInheritedWidgetOfExactType<SettingsBodyPlace>();
    assert(place != null, 'a page that draws itself stands in Settings');
    return place!;
  }

  @override
  bool updateShouldNotify(SettingsBodyPlace oldWidget) =>
      chosen != oldWidget.chosen ||
      page != oldWidget.page ||
      isBeside != oldWidget.isBeside ||
      partName != oldWidget.partName ||
      partStorage != oldWidget.partStorage;
}

/// The half of a page in which a page of its own stands, beside what else is on
/// it ([SettingsBodyPlace.isBeside]). What is in it is another one for each page.
///
/// Its lists stay where they are scrolled to when the window grows or shrinks and
/// the page takes the other's place, or comes back beside it; one that is opened
/// again starts at its top. A screen reader hears which page has opened. In a page
/// that nothing stands beside, it is [child] alone.
class SettingsBodyPart extends StatelessWidget {
  const SettingsBodyPart({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final SettingsBodyPlace(:page, :partName, :partStorage) =
        SettingsBodyPlace.of(context);
    if (partStorage == null) {
      return KeyedSubtree(key: ValueKey(page), child: child);
    }
    return Semantics(
      key: ValueKey(page),
      container: true,
      explicitChildNodes: true,
      scopesRoute: partName != null,
      namesRoute: partName != null,
      label: partName,
      child: PageStorage(bucket: partStorage, child: child),
    );
  }
}

/// Leads from the header of a page to the page. The page's State puts itself in
/// with [attach] and takes itself out with [detach] as it goes, and a button in
/// the header asks for [page] as it is pressed (`SettingsPageHead`).
class SettingsBodyLink {
  State? _page;

  /// The page's State. It is null while there is none, and a button does nothing
  /// then: the body may show something else for the moment.
  State? get page => _page;

  void attach(State page) => _page = page;

  /// Takes [page] out, unless another one has come since: a new State puts itself
  /// in before the one it replaces has gone.
  void detach(State page) {
    if (identical(_page, page)) _page = null;
  }
}
