import '../client/mpv_event.dart';
import 'structs.dart';

/// Knows when a batch of mpv's events is over, and closes it with an
/// [MpvSettled].
///
/// mpv tells an event, and answers a write or a command, before it looks at what
/// has changed: that comes in the next pass of its loop. So when nothing more
/// comes behind one of these, mpv is asked a question first, and the batch is
/// over only behind its answer.
///
/// The question is to observe [properties] once more. mpv says a new observer's
/// value last, behind what has changed. A read won't do: mpv may answer it in the
/// same pass as the write before it, so too early (one time in a hundred).
///
/// Then mpv is asked the same again. What changes twice in a row, it holds back at
/// first and tells in the pass after (player/client.c, gen_property_change_event),
/// so behind the first answers. As a new track plays, its list does that one time
/// in eight. What changes again and again can still be late: it comes with a
/// settled of its own.
final class EventBatch {
  /// [_tell] sends a message to the app. [_ask] asks mpv for one of [properties],
  /// by its place there, and says whether mpv has taken the question.
  EventBatch(this._tell, this._ask);

  /// What mpv is asked for. It resets these at a start and at a seek without a
  /// word (player/playloop.c:273), so its answers can be news to the app.
  static const properties = ['paused-for-cache', 'cache-buffering-state'];

  /// The events that something may have changed with. The app has no use for the
  /// last two themselves.
  static const _changing = {
    MpvEventId.startFile,
    MpvEventId.fileLoaded,
    MpvEventId.seek,
    MpvEventId.playbackRestart,
    MpvEventId.endFile,
    MpvEventId.setPropertyReply,
    MpvEventId.commandReply,
    MpvEventId.videoReconfig,
    MpvEventId.audioReconfig,
  };

  final void Function(Object message) _tell;
  final bool Function(int index) _ask;

  /// Whether the app was told anything since the last [MpvSettled].
  bool _isOpen = false;

  /// How often mpv is still to be asked.
  int _roundsDue = 0;

  /// How many answers mpv still owes.
  int _answersDue = 0;

  /// The values of [properties] the app was told last. One that it doesn't
  /// observe isn't in here.
  final Map<String, Object?> _told = {};

  /// mpv has told an event of the kind [eventId]. [message] is what it says to
  /// the app, null for nothing.
  void add(int eventId, Object? message) {
    if (_changing.contains(eventId)) _roundsDue = 2;
    if (message == null) return;
    if (message case MpvPropertyChange(:final name, :final value)
        when properties.contains(name)) {
      // The app knows it from an answer already.
      if (_told.containsKey(name) && _told[name] == value) return;
      _told[name] = value;
    }
    _isOpen = true;
    _tell(message);
  }

  /// mpv has answered one question. [answer] is null if it can't be read.
  void answered(MpvPropertyChange? answer) {
    _answersDue--;
    if (_told.containsKey(answer?.name)) add(MpvEventId.propertyChange, answer);
  }

  /// mpv has nothing more to tell for now.
  void end() {
    if (_answersDue > 0) return;
    if (_roundsDue > 0) {
      _roundsDue--;
      for (var i = 0; i < properties.length; i++) {
        if (_ask(i)) _answersDue++;
      }
      if (_answersDue > 0) return;
      _roundsDue = 0; // It takes none.
    }
    if (!_isOpen) return;
    _isOpen = false;
    _tell(const MpvSettled());
  }
}
