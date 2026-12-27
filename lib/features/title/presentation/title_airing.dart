import 'dart:async' show Timer;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfIcons, NfUpcoming;
import 'package:sky_core/sky_core.dart' show NextAiring;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/title/domain/next_airing.dart';
import 'package:skystream/features/title/presentation/scroll_place.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart'
    show TitleSizes;
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How wide the card is where the page is wider than a phone's.
const double _width = 420;

/// When the title's next episode airs, and how long that still is (plan 4B, Task
/// 4B-5; DET-06), [gap] under what stands over it. Nothing, and no gap, when
/// [sent] names no time that is still to come as the page opens.
///
/// It counts days and hours, then hours and minutes: so it is drawn again once
/// an hour, then once a minute, and nothing else with it. Once the time has come
/// it says "Airing now" for as long as the page is open.
///
/// Its timer rests while nobody can see the card: another page lies over this
/// one or its tab isn't shown, the card is scrolled away, or the app is in the
/// background. It says what is right in the first frame that shows it again. A
/// sheet over the page leaves the card in sight, and so does a desktop's window
/// that another one has the keyboard of: there it goes on.
class TitleAiring extends StatefulWidget {
  const TitleAiring({
    super.key,
    required this.sent,
    required this.sizes,
    required this.gap,
  });

  /// What the title's provider says of it, or null for nothing.
  final NextAiring? sent;

  final TitleSizes sizes;
  final double gap;

  @override
  State<TitleAiring> createState() => _TitleAiringState();
}

class _TitleAiringState extends State<TitleAiring>
    with WidgetsBindingObserver, ScrollPlace {
  NextEpisode? _next;

  /// Set while the card can be seen and its text will change.
  Timer? _timer;

  bool _isOnPage = true;
  bool _isInView = true;
  bool _isInFront = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isInFront = _showsIn(WidgetsBinding.instance.lifecycleState);
    _next = nextEpisodeOf(widget.sent, clock.now());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isOnPage = TickerMode.valuesOf(context).enabled;
    // The frame that is being built says what is right.
    _setTimer();
  }

  @override
  void didUpdateWidget(TitleAiring oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sent == oldWidget.sent) return;
    _next = nextEpisodeOf(widget.sent, clock.now());
    _setTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isInFront = _showsIn(state);
    if (isInFront == _isInFront) return;
    _isInFront = isInFront;
    _showAgain();
  }

  static bool _showsIn(AppLifecycleState? state) => switch (state) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
  };

  @override
  void readPlace(ScrollPosition position) {
    final box = context.findRenderObject();
    final top = scrollOffsetOf(box);
    final foot = scrollOffsetOf(box, (size) => size.height);
    if (top == null || foot == null) return;
    final isInView =
        foot > position.pixels &&
        top < position.pixels + position.viewportDimension;
    if (isInView == _isInView) return;
    _isInView = isInView;
    _showAgain();
  }

  /// The card has come into sight or gone out of it, or its text holds no
  /// longer.
  void _showAgain() {
    _setTimer();
    if (_isSeen && _next != null) setState(() {});
  }

  bool get _isSeen => _isOnPage && _isInView && _isInFront;

  void _setTimer() {
    _timer?.cancel();
    _timer = null;
    final next = _next;
    if (next == null || !_isSeen) return;
    final holds = timeLeftHolds(next.at, clock.now());
    if (holds != null) _timer = Timer(holds, _showAgain);
  }

  @override
  Widget build(BuildContext context) {
    final next = _next;
    if (next == null) return const SizedBox.shrink();
    final (:label, :time, :date) = airingTextOf(
      next,
      AppLocalizations.of(context)!,
      now: clock.now(),
      use24Hours: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return Padding(
      padding: EdgeInsetsDirectional.only(top: widget.gap),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: widget.sizes.isWide ? _width : double.infinity,
          ),
          child: NfUpcoming(
            icon: NfIcons.timer,
            label: inOwnDirection(context, label),
            time: inOwnDirection(context, time),
            date: inOwnDirection(context, date),
            oneLine:
                widget.sizes == TitleSizes.low || widget.sizes == TitleSizes.tv,
          ),
        ),
      ),
    );
  }
}
