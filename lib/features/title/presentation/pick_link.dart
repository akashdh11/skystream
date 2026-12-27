/// One link of a provider for one purpose, a download or another player
/// (plan 4E, Task 4E-5; Download-dialogs, DET-11): the provider is asked under
/// "Resolving…", and with several links that will do a person picks one.
library;

import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfAlert,
        NfAlertAction,
        NfAlertRole,
        NfContext,
        NfMenuRow,
        kNoListCount,
        showNfAlert;
import 'package:sky_core/sky_core.dart' show StreamQualityTier;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/device/screen_quality.dart'
    show DeviceQuality, deviceQualityProvider;
import 'package:skystream/common/downloads/download_text.dart'
    show DownloadText;
import 'package:skystream/common/downloads/link_looks.dart' show LinkLooks;
import 'package:skystream/common/downloads/link_problem.dart' show isMagnet;
import 'package:skystream/common/extensions/failure_reason.dart'
    show ExtensionProblem, extensionProblemOf;
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;
import 'package:skystream/common/l10n/extension_failure_text.dart'
    show extensionProblemText;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show qualityPreferenceInForce;
import 'package:skystream/features/settings/settings.dart'
    show QualityPreference, playerSettingsProvider;
import 'package:skystream/features/title/application/provider_links.dart';
import 'package:skystream/features/title/presentation/overlay_opener.dart';
import 'package:skystream/features/title/presentation/title_panel.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How long the choice of a quality may hold the links back.
const Duration _kPreferenceWait = Duration(seconds: 2);

/// The list's group: its rows' stops are `pick-link.<index>`.
const String _kGroup = 'pick-link';

/// Asks the provider of [request]'s title for its links, and completes with the
/// one a person wants for [purpose], or with null when nothing more happens.
///
/// - While the provider is asked an alert says "Resolving…" with Cancel. It
///   says what went wrong, with Retry, when the provider fails or has no link,
///   and [LinkPurpose.noneWillDo] when none of them will do.
/// - One link that will do is the answer, without a list, and so is the
///   [LinkPurpose.usual] one; of more a person picks one ([pickAnother]).
/// - Cancel, Back and Esc end the asking at once, and so does the page under
///   the alert when it goes. A plugin whose own screen took Play ends it too,
///   silently.
/// - Only what is on top asks: a second press in the same frame, or while
///   anything lies over [context], gives null.
///
/// Focus is on the control that opened it again before this completes, so
/// whatever the caller opens next gives it back there too.
Future<PickedLink?> askForLink(
  BuildContext context,
  SourcesRequest request,
  LinkPurpose purpose,
) async {
  final origin = request.title.origin;
  if (origin is! ProviderOrigin) {
    throw ArgumentError.value(request, 'request', 'no provider has the title');
  }
  if (!isOnTop(context)) return null;
  final opener = Opener();
  final links = await showNfAlert<ProviderLinks>(
    context,
    dismissible: false,
    builder: (_) =>
        _AskProvider(origin: origin, url: request.videoUrl, purpose: purpose),
  );
  opener.focus();
  if (links == null || !context.mounted) return null;
  final one = _oneOf(_thatWillDo(links, purpose), purpose);
  return one == null
      ? pickAnother(context, links, purpose)
      : _pickedOf(AppLocalizations.of(context)!, one, links, isChosen: false);
}

/// Those among [links] that will do for [purpose], in their order.
List<ProviderLink> _thatWillDo(ProviderLinks links, LinkPurpose purpose) => [
  for (final (:link, :problem) in links.arrangedFor(purpose))
    if (problem == null) link,
];

/// The one of [willDo] that is taken without the list, or null when a person has to
/// pick.
ProviderLink? _oneOf(List<ProviderLink> willDo, LinkPurpose purpose) =>
    willDo.singleOrNull ?? purpose.usual?.call(willDo);

/// What comes of [askQuietly].
@immutable
sealed class QuietAnswer {
  const QuietAnswer();
}

final class QuietlyPicked extends QuietAnswer {
  const QuietlyPicked(this.picked);

  final PickedLink picked;
}

/// The person went back from the list.
final class NobodyPicked extends QuietAnswer {
  const NobodyPicked();
}

/// There is no link, or nobody asks for one any more. [why] is what nobody has
/// been told, as the page has gone; else null.
final class NoLinkFound extends QuietAnswer {
  const NoLinkFound([this.why]);

  final String? why;
}

/// Asks the provider as [askForLink] does, but with nothing over the page, which
/// shows by itself that it is under way: so whatever else is on it can be pressed
/// meanwhile.
///
/// - What there is to pick or to say comes once the page is on top
///   ([comesOnTop]).
/// - When the page has gone nobody can pick: the first link that will do is taken,
///   but no torrent, which is never saved without a question.
/// - It ends with [scope], silently. [onHeard] is called as the asking is over.
/// - [purpose] is asked for anew each time: how many episodes the link is for can
///   change meanwhile.
Future<QuietAnswer> askQuietly(
  BuildContext context,
  SourcesRequest request,
  LinkPurpose Function() purpose, {
  required ReadProvider read,
  required CallScope scope,
  required VoidCallback onHeard,
  required AppLocalizations l10n,
}) async {
  final origin = request.title.origin;
  if (origin is! ProviderOrigin) {
    throw ArgumentError.value(request, 'request', 'no provider has the title');
  }
  const _Heard nothing = (links: null, said: null);
  var (:links, :said) = await Future.any([
    _hear(read, origin, request.videoUrl, purpose(), scope),
    scope.whenCancelled.then((_) => nothing),
  ]);
  onHeard();
  if (scope.isCancelled) return const NoLinkFound();
  if (said != null) {
    if (!context.mounted || !await comesOnTop(context) || !context.mounted) {
      return NoLinkFound(_wordsOf(said, purpose(), l10n));
    }
    final opener = Opener();
    links = await showNfAlert<ProviderLinks>(
      context,
      dismissible: false,
      builder: (_) => _AskProvider(
        origin: origin,
        url: request.videoUrl,
        purpose: purpose(),
        said: said,
      ),
    );
    opener.focus();
  }
  if (links == null) return const NoLinkFound();
  final willDo = _thatWillDo(links, purpose());
  if (_oneOf(willDo, purpose()) case final one?) {
    return QuietlyPicked(_pickedOf(l10n, one, links, isChosen: false));
  }
  if (!context.mounted || !await comesOnTop(context) || !context.mounted) {
    final first = willDo.where((link) => !isMagnet(link.stream)).firstOrNull;
    return first == null
        ? NoLinkFound(purpose().noneWillDo)
        : QuietlyPicked(_pickedOf(l10n, first, links, isChosen: false));
  }
  final picked = await pickAnother(context, links, purpose());
  return picked == null ? const NobodyPicked() : QuietlyPicked(picked);
}

/// Shows [links] for a person to pick one for [purpose], and asks nobody.
/// Completes with null when the list is dismissed, by Back, Esc or a tap
/// outside.
///
/// It stands where every list of the page does ([showTitlePanel]): from below no
/// higher than its rows nor than half of the screen. The links that won't do stand last, each with its reason: the arrows pass
/// over them, and scroll on to them at the end.
///
/// Where the purpose [LinkPurpose.looks], each row says what its site does as soon
/// as that is known. No row moves for it: one that won't do is off in its place,
/// and stands last the next time.
Future<PickedLink?> pickAnother(
  BuildContext context,
  ProviderLinks links,
  LinkPurpose purpose,
) async {
  if (!isOnTop(context)) return null;
  final opener = Opener();
  final picked = await showTitlePanel<ProviderLink>(
    context,
    title: purpose.title,
    builder: (place) => _LinkList(links: links, purpose: purpose, place: place),
  );
  opener.focus();
  if (picked == null || !context.mounted) return null;
  return _pickedOf(
    AppLocalizations.of(context)!,
    picked,
    links,
    isChosen: true,
  );
}

PickedLink _pickedOf(
  AppLocalizations l10n,
  ProviderLink link,
  ProviderLinks all, {
  required bool isChosen,
}) => (
  link: link.stream,
  label: link.labelIn(l10n),
  all: all,
  isChosen: isChosen,
);

/// What the alert of [askForLink] says.
@immutable
sealed class _Said {
  const _Said();
}

final class _Resolving extends _Said {
  const _Resolving();
}

final class _Failed extends _Said {
  const _Failed(this.problem);

  final ExtensionProblem problem;
}

final class _NoLinks extends _Said {
  const _NoLinks();
}

final class _NoneWillDo extends _Said {
  const _NoneWillDo();
}

/// The sentence that says it, null while the provider is asked.
String? _wordsOf(_Said said, LinkPurpose purpose, AppLocalizations l10n) =>
    switch (said) {
      _Resolving() => null,
      _Failed(:final problem) => extensionProblemText(l10n, problem),
      _NoLinks() => l10n.noStreamsFound,
      _NoneWillDo() => purpose.noneWillDo,
    };

/// `Ref.read`, or a widget's.
typedef ReadProvider = T Function<T>(ProviderListenable<T> provider);

/// What a provider has for a purpose: links of which one will do, or what is said
/// instead. Neither when a plugin's own screen has taken the play.
typedef _Heard = ({ProviderLinks? links, _Said? said});

/// Asks [origin] for the links at [url]. It never fails: that is said too.
Future<_Heard> _hear(
  ReadProvider read,
  ProviderOrigin origin,
  String url,
  LinkPurpose purpose,
  CallScope scope,
) async {
  // Asked for at once, so that the links don't wait for it.
  final order = _order(read);
  try {
    final (:streams, :screenTookPlay) = await read(sourcesCallsProvider)
        .providerStreams(origin, url, scope: scope);
    if (screenTookPlay) return (links: null, said: null);
    if (streams.isEmpty) return (links: null, said: const _NoLinks());
    final (preference, device) = await order;
    final links = ProviderLinks(
      streams,
      preference: preference,
      covering: device.covering,
      highest: device.highest,
    );
    await purpose.ready?.call(streams);
    return _thatWillDo(links, purpose).isEmpty
        ? (links: null, said: const _NoneWillDo())
        : (links: links, said: null);
  } on Object catch (error) {
    return (links: null, said: _Failed(extensionProblemOf(error)));
  }
}

/// The quality the player would look for first, or null when the settings can't
/// be read or take too long, and what suits this device.
Future<(QualityPreference?, DeviceQuality)> _order(ReadProvider read) async {
  QualityPreference? preference;
  try {
    final settings = await read(playerSettingsProvider.future)
        .timeout(_kPreferenceWait);
    final device = read(deviceQualityProvider);
    preference = await qualityPreferenceInForce(settings)
        .timeout(_kPreferenceWait);
    if (preference == QualityPreference.automatic) {
      return (preference, await device().timeout(_kPreferenceWait));
    }
  } on Object {
    // What is known by now counts.
  }
  return (preference, (covering: StreamQualityTier.q1080, highest: null));
}

/// What [askForLink]'s alert holds. It pops with the links as soon as one of
/// them will do.
class _AskProvider extends ConsumerStatefulWidget {
  const _AskProvider({
    required this.origin,
    required this.url,
    required this.purpose,
    this.said,
  });

  /// What it says from the start, when the provider has been asked already.
  final _Said? said;

  final ProviderOrigin origin;

  /// The episode's address, or the film's.
  final String url;

  final LinkPurpose purpose;

  @override
  ConsumerState<_AskProvider> createState() => _AskProviderState();
}

class _AskProviderState extends ConsumerState<_AskProvider> {
  _Said _said = const _Resolving();

  /// The call that runs, or null when none does.
  CallScope? _scope;

  /// What to do with an answer that came while something lay over the alert, a
  /// site's check or a plugin's own page: it waits until that has gone.
  VoidCallback? _held;

  /// Runs while the buttons take no press ([kUnpressed]).
  Timer? _unpressed;

  @override
  void initState() {
    super.initState();
    widget.said == null ? _ask() : _say(widget.said!);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((ModalRoute.isCurrentOf(context) ?? true) && _held != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _deliver(_held);
      });
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  /// Ends the asking: what still comes is dropped.
  void _stop() {
    _scope?.cancel();
    _scope = null;
    _held = null;
    _unpressed?.cancel();
  }

  void _ask() {
    _say(const _Resolving());
    unawaited(_answer(_scope = CallScope()));
  }

  void _say(_Said said) {
    _said = said;
    _unpressed?.cancel();
    _unpressed = Timer(kUnpressed, () {});
  }

  Future<void> _answer(CallScope scope) async {
    final (:links, :said) = await _hear(
      ref.read,
      widget.origin,
      widget.url,
      widget.purpose,
      scope,
    );
    if (!mounted || scope != _scope) return;
    _scope = null;
    _deliver(
      said == null ? () => _close(links) : () => setState(() => _say(said)),
    );
  }

  /// Does what an answer says, or keeps it while something lies over the alert:
  /// a pop would close that instead.
  void _deliver(VoidCallback? answer) {
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    _held = onTop ? null : answer;
    if (onTop) answer?.call();
  }

  void _close(ProviderLinks? links) => NfAlert.close(context, links);

  /// [press], but for the time in which a button takes none.
  VoidCallback _pressed(VoidCallback press) => () {
    if (_unpressed?.isActive ?? false) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) press();
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final close = NfAlertAction(
      id: 'close',
      label: l10n.close,
      onPressed: _pressed(() => _close(null)),
    );
    final retry = NfAlertAction(
      id: 'retry',
      label: l10n.retry,
      role: NfAlertRole.main,
      onPressed: _pressed(() => setState(_ask)),
    );
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _stop();
      },
      child: switch (_said) {
        _Resolving() => NfAlert.waiting(
          text: l10n.resolving,
          action: NfAlertAction(
            id: 'cancel',
            label: l10n.cancel,
            onPressed: _pressed(() => _close(null)),
          ),
        ),
        final said => NfAlert(
          title: widget.purpose.about,
          body: _wordsOf(said, widget.purpose, l10n),
          actions: [close, if (said is! _NoneWillDo) retry],
        ),
      },
    );
  }
}

/// What the list of links holds.
class _LinkList extends StatefulWidget {
  const _LinkList({
    required this.links,
    required this.purpose,
    required this.place,
  });

  final ProviderLinks links;
  final LinkPurpose purpose;

  /// From below the panel is no higher than it has to be.
  final TitlePanelPlace place;

  @override
  State<_LinkList> createState() => _LinkListState();
}

class _LinkListState extends State<_LinkList> {
  /// As they stood when the list opened.
  late final List<ProviderLink> _rows = [
    for (final (:link, problem: _) in widget.links.arrangedFor(widget.purpose))
      link,
  ];

  late final LinkLooks? _looks = widget.purpose.looks?..addListener(_heard);

  void _heard() => setState(() {});

  /// How high each row is, once it was asked for, in a list [_width] wide.
  final Map<int, double> _heights = {};
  double _width = 0;

  /// How many lines a name may take: it ends in the marks a person picks by.
  int _nameLines = 3;

  /// Runs while the list takes no pick ([kUnpressed]).
  final Timer _unpressed = Timer(kUnpressed, () {});

  /// Whether a row has been picked: the list then ignores every pick.
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another size of text, or another language.
    _heights.clear();
    final scaler = MediaQuery.textScalerOf(context);
    _nameLines = context.nf.typography.isLarge(scaler) ? 5 : 3;
  }

  @override
  void dispose() {
    _unpressed.cancel();
    _looks?.removeListener(_heard);
    super.dispose();
  }

  /// Closes the list with [link], once, and only while it is on top: a second
  /// pick in the same frame would close what is under it. Not at once: the
  /// second OK of a double press on Play isn't a pick.
  void _pick(ProviderLink link) {
    if (_done || _unpressed.isActive) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _done = true;
    Navigator.of(context).pop(link);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final screen = MediaQuery.sizeOf(context).height;
    final place = widget.place;
    final foot = place.footIn(context);
    // A row's sign stands under the title.
    final side = math.max(
      0.0,
      place.paddingOf(context.nf.sizes).start - NfMenuRow.insetOf(context),
    );
    return LayoutBuilder(
      builder: (_, box) {
        final width = box.maxWidth - 2 * side;
        if (_width != width) {
          _width = width;
          _heights.clear();
        }
        final room = box.maxHeight - foot;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight:
                foot +
                _heightWithin(
                  // The sheet could be nine tenths of the screen; four less make
                  // it half, with its title. Three rows always have room.
                  place == TitlePanelPlace.sheet
                      ? math.max(
                          room - screen * 0.4,
                          _heightWithin(double.infinity, rows: 3),
                        )
                      : room,
                ),
          ),
          child: FocusGroup(
            id: _kGroup,
            kind: FocusGroupKind.list,
            child: ListView.builder(
              primary: false,
              padding: EdgeInsets.fromLTRB(side, 0, side, foot),
              itemExtentBuilder: (index, _) =>
                  index < _rows.length ? _heightOf(index) : null,
              itemCount: _rows.length,
              semanticChildCount: kNoListCount,
              itemBuilder: (context, index) => _row(index, l10n),
            ),
          ),
        );
      },
    );
  }

  /// How high the first [rows] are together, all of them without it, and no more
  /// than [most]: past that no row is measured.
  double _heightWithin(double most, {int? rows}) {
    final count = math.min(rows ?? _rows.length, _rows.length);
    var height = 0.0;
    for (var i = 0; i < count && height < most; i++) {
      height += _heightOf(i);
    }
    return math.min(height, most);
  }

  /// A row's height goes by its name alone. What is said under it is one line, and
  /// has its place before it comes.
  double _heightOf(int index) => _heights[index] ??= NfMenuRow(
    label: _rows[index].labelIn(AppLocalizations.of(context)!),
    caption: '',
    icon: widget.purpose.icon,
    labelLines: _nameLines,
    onPressed: null,
  ).heightIn(context, _width);

  Widget _row(int index, AppLocalizations l10n) {
    final link = _rows[index];
    final problem = widget.purpose.problem?.call(link.stream);
    // A list on its way out asks nobody any more.
    if (problem == null && (ModalRoute.isCurrentOf(context) ?? true)) {
      _looks?.want(link.stream);
    }
    final known = _looks?.of(link.stream);
    final size = switch (known?.bytes) {
      final bytes? when bytes > 0 => l10n.downloadSize(
        bytes,
        isGuess: known!.isSizeGuess,
      ),
      _ => null,
    };
    final said = [
      if (problem != null) ...[
        problem,
        ?size,
      ] else ...[
        if (known != null)
          known.wantsCheck
              ? l10n.extensionFailedCheck
              : size ?? l10n.titleDownloadSizeUnknown,
        ?link.detailIn(l10n),
      ],
    ];
    final row = NfMenuRow(
      label: link.labelIn(l10n),
      caption: said.isEmpty ? null : said.join(' · '),
      icon: widget.purpose.icon,
      labelLines: _nameLines,
      stopId: '$_kGroup.$index',
      order: index,
      onPressed: problem == null ? () => _pick(link) : null,
      // It says why it won't do, which a remote has to get to.
      focusableWhenOff: true,
    );
    // A row without a caption is lower than its slot.
    final slot = row.caption == null ? Center(child: row) : row;
    final looks = _looks;
    return looks == null
        ? slot
        : _WhileShown(onGone: () => looks.leave(link.stream), child: slot);
  }
}

/// Calls [onGone] once the list has let go of its row, far out of sight.
class _WhileShown extends StatefulWidget {
  const _WhileShown({required this.onGone, required this.child});

  final VoidCallback onGone;
  final Widget child;

  @override
  State<_WhileShown> createState() => _WhileShownState();
}

class _WhileShownState extends State<_WhileShown> {
  @override
  void dispose() {
    widget.onGone();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
