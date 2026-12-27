import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/presentation/title_sources_section.dart'
    show TitleSourcesSection;

/// How long the search waits for the page to come to rest. What still moves
/// then moves on by itself, as a picture that keeps loading.
const Duration _longestWait = Duration(seconds: 1);

/// When the search behind a title page's Available Sources runs
/// (`TitleSources`; plan 4D, 4D-R6): from the first moment the page shows and
/// nothing on it moves, and never while something covers the page. That is
/// another page, the player or another tab, which all turn the page's tickers
/// off, or the panel of links, which doesn't, and so says so
/// ([coverSources]). Nor while the title stands in as it was saved
/// ([restSources]).
mixin TitleSourcesSearch<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// The page.
  TitlePageKey get page;

  /// Whether the page's tickers run.
  ValueListenable<TickerModeData>? _shows;

  bool _isUnderPanel = false;

  /// Whether the page has come to rest once, and whether the search was started.
  bool _hasRested = false, _hasStarted = false;

  /// What the search was told last.
  bool _isCovered = false;

  /// Whether the title stands in as it was saved.
  bool _isResting = false;

  /// When the wait for the page's rest began, on the frames' clock.
  Duration? _waitsSince;

  @override
  void initState() {
    super.initState();
    if (TitleSourcesSection.isOn(page.target)) {
      SchedulerBinding.instance.addPostFrameCallback(_waitForRest);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TitleSourcesSection.isOn(page.target)) return;
    final shows = TickerMode.getValuesNotifier(context);
    if (identical(shows, _shows)) return;
    _shows?.removeListener(_tell);
    _shows = shows..addListener(_tell);
    _tell();
  }

  @override
  void dispose() {
    _shows?.removeListener(_tell);
    super.dispose();
  }

  void _waitForRest(Duration now) {
    if (!mounted) return;
    final since = _waitsSince ??= now;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.transientCallbackCount > 0 && now - since < _longestWait) {
      // What moves asks for the next frame.
      scheduler.addPostFrameCallback(_waitForRest);
      return;
    }
    _hasRested = true;
    _tell();
  }

  /// The panel of links opens over the page, or has closed.
  void coverSources({required bool isCovered}) {
    _isUnderPanel = isCovered;
    _tell();
  }

  /// The title stands in as it was saved, or no longer does. Nobody is asked for it
  /// meanwhile: a search that ran has ended, since the page doesn't watch it then. The
  /// title itself has another, which starts once the page watches it again.
  void restSources({required bool isResting}) {
    if (isResting == _isResting) return;
    _isResting = isResting;
    _hasStarted = _isCovered = false;
    if (!isResting) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _tell());
    }
  }

  /// Tells the search where the page stands, when that has changed.
  void _tell() {
    final shows = _shows;
    if (!mounted || !_hasRested || _isResting || shows == null) return;
    final isCovered = _isUnderPanel || !shows.value.enabled;
    if (!_hasStarted) {
      // A page that is covered before it has come to rest starts once it shows.
      if (isCovered) return;
      _hasStarted = true;
      ref.read(page.sources.notifier).start();
    } else if (isCovered != _isCovered) {
      _isCovered = isCovered;
      final search = ref.read(page.sources.notifier);
      isCovered ? search.cover() : search.uncover();
    }
  }
}
