import 'dart:async' show Timer;
import 'dart:ui' show FlutterView, SemanticsFlags, Tristate;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfLive;

/// What is said, and whether that still holds as it is due (`NfLive.sayIn`).
typedef _Words = ({String words, bool Function()? holds});

/// Has a desktop's screen reader say what Android and iOS say by themselves:
/// live text as it comes and as its words change, and the name of a page or of a
/// dialog as it opens.
///
/// Flutter's engines on macOS, Windows and Linux drop both marks, `liveRegion`
/// and `namesRoute` (plan 7C, R1). So this reads them off the app's own semantics
/// tree and announces them. No widget has to know: one with the mark is heard
/// everywhere.
///
/// macOS has the tree while a screen reader asks for it. Windows keeps it once
/// anything has asked, and Linux has it from the start, reader or not. There
/// every change of the tree, each frame of a scroll among them, is read here: so
/// a look at a node costs its flags, and only one with a mark is asked for words.
///
/// What is covered is not in that tree, so it says nothing. Words that changed
/// meanwhile are said once their page shows again. What lies outside the view
/// says nothing either, until it is scrolled into it. A tab that is come back to
/// is built anew, so what stands live on it is said once more.
///
/// Words that go on changing, as a volume while its key is held, would each be
/// read to the end. So text that has just spoken speaks again only once its words
/// have stood still, and says the last ones.
///
/// On Windows and Linux a message waits for the one before (`NfLive.sayIn`), and
/// this has the messages of the whole app do so for as long as it stands over it.
/// What has waited is looked at again as it is due. Words that others have
/// followed, that have gone or that are covered by then are not said, nor is the
/// name of a page that has gone or is covered.
///
/// On a Mac it says a text field's name too, as the field takes the focus: the
/// engine there gives a screen reader the field without one.
///
/// It stands over the whole app, once in a window.
class SpokenMarks extends StatefulWidget {
  const SpokenMarks({super.key, required this.child});

  final Widget child;

  @override
  State<SpokenMarks> createState() => _SpokenMarksState();
}

class _SpokenMarksState extends State<SpokenMarks> {
  /// The tree that is listened to, or null while nobody asks for one.
  SemanticsOwner? _owner;

  /// Kept, for the tree changes once more as this goes, when nothing above it can
  /// be looked up any more.
  FlutterView? _view;

  /// Ends that the messages in [_view] take turns.
  VoidCallback? _endTurns;

  /// What each live node said last, or has waiting to be said. One that is
  /// covered leaves the tree, and comes back as the same node.
  final _said = Expando<String>('what a live node said');

  /// What a reader was really told of it last.
  final _told = Expando<String>('what a reader was told of a live node');

  /// The live nodes that spoke a moment ago, each with what it has to say since.
  final _resting = <SemanticsNode, ({Timer timer, String? words})>{};

  /// How long words have to stand still to be said after others of their node.
  static const Duration _rest = Duration(milliseconds: 500);

  /// The pages and dialogs whose name was said, or waits to be. One is said once:
  /// not when what lay over it goes, nor when it takes another name.
  final _named = Expando<bool>('the routes named');

  /// The text field that has the focus.
  SemanticsNode? _field;

  /// The name of the page that was named last, and when. Its field can have the
  /// same one, and takes the focus a frame later.
  ({String name, Duration at})? _page;

  @override
  void initState() {
    super.initState();
    SemanticsBinding.instance.addSemanticsEnabledListener(_follow);
    _follow();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final view = View.of(context);
    if (identical(view, _view)) return;
    _endTurns?.call();
    _endTurns = NfLive.takeTurnsIn(view);
    _view = view;
  }

  /// Flutter makes the tree with the next frame after a reader asked for it, and
  /// a new one each time.
  void _follow() => SchedulerBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final owner = context.findRenderObject()?.owner?.semanticsOwner;
    if (identical(owner, _owner)) return;
    _owner?.removeListener(_read);
    _forgetResting();
    _field = null;
    _owner = owner?..addListener(_read);
    _read();
  });

  void _read() {
    final root = _owner?.rootSemanticsNode;
    if (root == null || !mounted) return;
    final names = <_Words>[], news = <_Words>[];
    SemanticsNode? field;
    void read(SemanticsNode node, SemanticsNode? route) {
      final (:flags, :words) = _marksOf(node);
      final scope = flags.scopesRoute ? node : route;
      if (flags.namesRoute &&
          words.isNotEmpty &&
          scope != null &&
          !(_named[scope] ?? false)) {
        _named[scope] = true;
        names.add((words: words, holds: () => _isNamedNow(scope)));
      }
      if (flags.isTextField && flags.isFocused == Tristate.isTrue) field = node;
      if (!flags.isLiveRegion) {
        if (_said[node] != null) {
          _said[node] = _told[node] = null;
          _resting.remove(node)?.timer.cancel();
        }
      } else if (!flags.isHidden && _speaks(node, words)) {
        news.add(_newsOf(node, words));
      }
      if (node.mergeAllDescendantsIntoThisNode) return;
      node.visitChildren((child) {
        read(child, scope);
        return true;
      });
    }

    read(root, null);
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    if (names.lastOrNull case final name?) _page = (name: name.words, at: now);
    final isNewField = field != null && !identical(field, _field);
    _field = field;
    _say([
      ...names,
      if (isNewField && defaultTargetPlatform == TargetPlatform.macOS)
        if (field!.label case final name when !_isPage(name, now))
          (words: name, holds: null),
      ...news,
    ]);
  }

  /// Whether [name] was just said as that of a page.
  bool _isPage(String name, Duration now) => switch (_page) {
    (name: final said, :final at) => said == name && now - at < _rest,
    null => false,
  };

  /// Whether [node], which is live and in view, says [words] now. If it has just
  /// spoken, they wait until they have stood still.
  bool _speaks(SemanticsNode node, String words) {
    final resting = _resting[node];
    if (words == (resting?.words ?? _said[node] ?? '')) return false;
    if (resting != null) {
      resting.timer.cancel();
      _restNow(node, words);
      return false;
    }
    _said[node] = words;
    _restNow(node, null);
    return true;
  }

  void _restNow(SemanticsNode node, String? words) =>
      _resting[node] = (timer: Timer(_rest, () => _rested(node)), words: words);

  /// [node] has rested, or its words have stood still. One that is covered, out
  /// of view or gone says nothing: if it comes back, it is read anew.
  void _rested(SemanticsNode node) {
    final words = _resting.remove(node)?.words;
    if (words == null || !node.attached || words == _said[node]) return;
    if (node.flagsCollection.isHidden) return;
    _said[node] = words;
    _restNow(node, null);
    _say([_newsOf(node, words)]);
  }

  void _say(List<_Words> all) {
    final direction = _owner?.rootSemanticsNode?.textDirection;
    for (final (:words, :holds) in all) {
      NfLive.sayIn(_view!, words, direction ?? TextDirection.ltr, holds: holds);
    }
  }

  _Words _newsOf(SemanticsNode node, String words) =>
      (words: words, holds: () => _isNewsNow(node, words));

  /// Whether [words], which are due, are news of [node]: it is live, in view and
  /// still has them. If not, it counts as having said only what was really told,
  /// so they are said when it shows them again.
  bool _isNewsNow(SemanticsNode node, String words) {
    final told = _told[node];
    if (words != told && _isInTree(node)) {
      final now = _marksOf(node);
      if (now.words == words && now.flags.isLiveRegion && !now.flags.isHidden) {
        _said[node] = _told[node] = words;
        return true;
      }
    }
    if (_said[node] == words) _said[node] = told;
    return false;
  }

  /// Whether the page or the dialog of [scope] is on show as its name is due. If
  /// not, its name is said once it shows again.
  bool _isNamedNow(SemanticsNode scope) {
    final isOnShow = _isInTree(scope);
    if (!isOnShow) _named[scope] = null;
    return isOnShow;
  }

  bool _isInTree(SemanticsNode node) =>
      mounted && node.attached && identical(node.owner, _owner);

  void _forgetResting() {
    for (final (:timer, words: _) in _resting.values) {
      timer.cancel();
    }
    _resting.clear();
  }

  /// The marks of [node] and its words. One that takes all below it into itself
  /// has theirs.
  static ({SemanticsFlags flags, String words}) _marksOf(SemanticsNode node) {
    if (node.mergeAllDescendantsIntoThisNode && _isMarked(node)) {
      final data = node.getSemanticsData();
      return (flags: data.flagsCollection, words: data.label);
    }
    return (flags: node.flagsCollection, words: node.label);
  }

  /// Whether [node] or anything below it is live, or names a page.
  static bool _isMarked(SemanticsNode node) {
    final flags = node.flagsCollection;
    if (flags.isLiveRegion || flags.namesRoute) return true;
    var isMarked = false;
    node.visitChildren((child) => !(isMarked = _isMarked(child)));
    return isMarked;
  }

  @override
  void dispose() {
    SemanticsBinding.instance.removeSemanticsEnabledListener(_follow);
    _owner?.removeListener(_read);
    _forgetResting();
    _endTurns?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
