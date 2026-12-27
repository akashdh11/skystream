import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/semantics.dart' show SemanticsBinding;

/// Whether an assistive technology is driving navigation: TalkBack, VoiceOver on
/// an iPhone, Switch Access. On a computer Flutter never says so by itself: the
/// binding is asked, for the app's own may know (`system_access.dart`): VoiceOver,
/// Narrator, NVDA, JAWS and Orca.
///
/// The same bit `MediaQuery.accessibleNavigationOf` reports. Read off the binding
/// rather than a context because the player's clocks live outside the widget
/// tree. Ask on every decision and keep no answer: a viewer can turn a screen
/// reader on in the middle of a film.
bool get screenReaderIsOn =>
    SemanticsBinding.instance.accessibilityFeatures.accessibleNavigation;

/// Whether one may be on: [screenReaderIsOn], or on Windows, where one may run
/// that has no name there, that somebody has asked the app's window for its
/// words. Other tools ask too, so this is a weaker sign: good only beside one of
/// the viewer's.
bool get screenReaderIsLikely =>
    screenReaderIsOn ||
    defaultTargetPlatform == TargetPlatform.windows &&
        SemanticsBinding.instance.platformDispatcher.semanticsEnabled;

/// Whether [screenReaderIsOn] is only a guess. A phone and a TV know it for
/// sure. A computer can say yes where nobody listens, and goes on saying it: what
/// would then be in a film's way for good needs a sign of the viewer's too.
bool get screenReaderIsGuessed => switch (defaultTargetPlatform) {
  TargetPlatform.macOS ||
  TargetPlatform.windows ||
  TargetPlatform.linux => true,
  _ => false,
};
