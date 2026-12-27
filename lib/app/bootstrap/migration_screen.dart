import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show Material, MaterialType;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        InitialFocus,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfSectionReveal,
        NfSpinner,
        NfSpinnerSize;
import 'package:sky_data/sky_data.dart' show ImportProgress, ImportStep;
import 'package:skystream/app/storage/reset_note.dart' show ResetUnfinished;
import 'package:skystream/common/diagnostics/error_display.dart'
    show describeErrorForDisplay;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The focus stops of the screens' buttons, and the group they sit in. The focus
/// memory and the tests know them by these ids.
const String _retryStop = 'migration-retry';
const String _skipStop = 'migration-skip';
const String _laterStop = 'migration-later';
const String _failureRetryStop = 'startup-retry';
const String _failureSettingsStop = 'startup-settings';
const String _failureFactoryStop = 'startup-factory';
const String _groupId = 'startup';

/// What the app shows while the import of the person's v2 data runs, and when
/// it cannot run: the screen of `StartupMigrating`, `StartupMigrationStalled`
/// and `StartupMigrationFailed`.
///
/// ## Before it shows
///
/// It shows the base colour and nothing else for [revealDelay], and then fades
/// its content in over the section fade, 150 ms, through the kit's
/// `NfSectionReveal`. Under Reduce Motion the content appears at once, with no
/// fade. A fresh install, whose import finds no v2 data in milliseconds, is
/// taken off the screen before the delay is up, so it never flashes.
///
/// ## Running
///
/// The title, a line that says this happens once and that the person's data
/// comes with them, a spinner and, once the importer has reported, which step it
/// is on: "Step 3 of 6", a live region, so a screen reader says each new step.
/// The rows of a step count again from 0 in each step, so the screen counts
/// steps and never rows (decision 56).
///
/// ## Failed, and stalled
///
/// The import has stopped, and the person chooses. The title says what is
/// missing or in the way, and the line under it what the buttons do about it
/// (plan 7A, Task 2):
///
/// - A failure ([error] set) in a [step] names the part; one for want of room
///   ([noRoom]) says that; and one outside the steps says that v2's library
///   couldn't be looked for.
/// - A stalled import ([stalled]: it began on each of the last two launches and
///   did not finish) says that, before it runs a third time, and names the
///   [step] once it is known. [error] takes precedence if both are set.
///
/// The first button is **Try again**, filled, which runs the import again
/// ([onRetry]). Beside it stands, tonal, the one whose callback is given
/// (`migrationChoicesOf` decides which), or none:
///
/// - **Skip this part** gives up that part and goes on with the others, or
///   **Skip the rest** all that is left ([again]). The files of the old version
///   stay on the device ([onSkip]).
/// - **Not now** opens the app and gives nothing up ([onLater]).
///
/// Nothing runs while the choice is open, so there is no spinner. The title and
/// the line are live regions: a screen reader says them when they come and when
/// they change, as they do when a stalled import's part is found out.
///
/// ## Where it stands
///
/// Above the router's navigator, where the shell is not up. So it builds no
/// `Scaffold`, since finding one means the shell is up (contract 3.5: the
/// player's device suites and the integration tests wait on one); it paints the
/// base colour itself; and its content is under a transparent `Material`, which
/// gives text the theme's style where `MaterialApp` would give it the fallback
/// with the double yellow underline. It keeps clear of the system bars, and of the
/// window's buttons on Windows and Linux, by the view's padding. It takes its
/// colours, type and sizes from the Nightfall theme (`NfTheme.build`), which must be
/// above it.
///
/// ## Focus
///
/// The content is in a focus scope of its own, `Start-up`, which takes focus as
/// it mounts, as `WidgetsApp` wraps its navigator in one. The gate takes the
/// router out of the tree, and with it the navigator's own scope, so without
/// this nothing under the app's shortcuts has focus, and on a desktop or a
/// tablet with a keyboard Tab and Enter do nothing. With it, Tab goes to Try
/// again and then to the second button, and Enter presses the one that has focus.
/// Try again has no `autofocus`: the first Tab would then land on the second.
///
/// On a TV focus starts on Try again (the stop `migration-retry`), through
/// `InitialFocus` once the buttons mount, and the arrows go to the second (the
/// stop `migration-skip` or `migration-later`) and back. A stalled import whose
/// part is found out leaves the focus where it is, and a new failure starts on
/// Try again anew: after a skip, a second press of OK would otherwise skip the
/// next part too. The buttons are a panel of focus, `startup`: stops above the
/// navigator share one unrouted root, and each host groups its own (decision
/// 89). The running screen has no stop.
class MigrationScreen extends StatefulWidget {
  const MigrationScreen({
    super.key,
    this.progress,
    this.error,
    this.stalled = false,
    this.step,
    this.noRoom = false,
    this.again = false,
    this.onRetry,
    this.onSkip,
    this.onLater,
  });

  /// How long the screen shows nothing but the base colour: 300 ms.
  static const Duration revealDelay = Duration(milliseconds: 300);

  /// How long the second button of a new choice takes no press: 500 ms.
  static const Duration settleDelay = Duration(milliseconds: 500);

  /// The importer's latest event, or null until it has reported. Only a running
  /// screen shows it.
  final ImportProgress? progress;

  /// What stopped the import, or null while it runs or has not begun. Setting it
  /// makes this the failure screen.
  final Object? error;

  /// Whether the import began on each of the last two launches and did not
  /// finish, so that nothing runs until the person chooses.
  final bool stalled;

  /// The step that failed, or that a stalled import stopped at: the part that
  /// the text names. Null when there is none, or it isn't known.
  final ImportStep? step;

  /// Whether the device had no room for what the import wrote.
  final bool noRoom;

  /// Whether the person has skipped a step before, so that [onSkip] gives up
  /// all that is left: Skip the rest.
  final bool again;

  /// Runs the import again: Try again. A failed or stalled screen needs it.
  final VoidCallback? onRetry;

  /// Goes on without the step, or without the rest ([again]). Without it there
  /// is no such button.
  final VoidCallback? onSkip;

  /// Opens the app and gives nothing up: Not now. Without it there is no such
  /// button.
  final VoidCallback? onLater;

  @override
  State<MigrationScreen> createState() => _MigrationScreenState();
}

class _MigrationScreenState extends State<MigrationScreen> {
  late final Timer _delay;
  Timer? _settling;
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _delay = Timer(MigrationScreen.revealDelay, _reveal);
  }

  void _reveal() => setState(() => _revealed = true);

  /// [press], but not within [MigrationScreen.settleDelay] of a new choice: the
  /// next step can fail while a finger is still in a double tap on the button
  /// that gave up the one before, and that button stands there again.
  VoidCallback? _onceSettled(VoidCallback? press) => press == null
      ? null
      : () {
          if (!(_settling?.isActive ?? false)) press();
        };

  @override
  void didUpdateWidget(MigrationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final error = widget.error;
    if (!identical(error, oldWidget.error) || widget.again != oldWidget.again) {
      _settling?.cancel();
      _settling = Timer(MigrationScreen.settleDelay, () {});
    }
    if (error == null || identical(error, oldWidget.error)) return;
    // The choice before this one has ended, and with it where its focus was.
    FocusMemory.of(context).forget(FocusMemory.routeKeyOf(context));
  }

  @override
  void dispose() {
    _delay.cancel();
    _settling?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.nf.colors.base,
    child: NfSectionReveal(
      loading: !_revealed,
      skeleton: const SizedBox.expand(),
      child: _MigrationContent(
        progress: widget.progress,
        error: widget.error,
        stalled: widget.stalled,
        step: widget.step,
        noRoom: widget.noRoom,
        again: widget.again,
        onRetry: widget.onRetry,
        onSkip: _onceSettled(widget.onSkip),
        onLater: _onceSettled(widget.onLater),
      ),
    ),
  );
}

/// What [MigrationScreen] shows once it has revealed itself.
class _MigrationContent extends StatelessWidget {
  const _MigrationContent({
    required this.progress,
    required this.error,
    required this.stalled,
    required this.step,
    required this.noRoom,
    required this.again,
    required this.onRetry,
    required this.onSkip,
    required this.onLater,
  });

  final ImportProgress? progress;
  final Object? error;
  final bool stalled;
  final ImportStep? step;
  final bool noRoom;
  final bool again;
  final VoidCallback? onRetry;
  final VoidCallback? onSkip;
  final VoidCallback? onLater;

  /// The title and the line of an import that waits for the person.
  (String, String) _choiceTexts(AppLocalizations l10n) {
    final part = step?.name;
    if (error == null) {
      return (
        l10n.migrationStalled,
        again
            ? l10n.migrationStoppedAgain
            : part == null
            ? l10n.migrationPartHint
            : l10n.migrationStoppedAt(part),
      );
    }
    if (noRoom) {
      // The line speaks of opening the app only over the button that does it.
      return (
        l10n.migrationNoRoom,
        onLater == null ? l10n.migrationNoRoomOnly : l10n.migrationNoRoomHint,
      );
    }
    return part == null
        ? (l10n.migrationNotRead, l10n.migrationNotReadHint)
        : (l10n.migrationPartFailed(part), l10n.migrationPartHint);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final choosing = error != null || stalled;
    final (title, line) = choosing
        ? _choiceTexts(l10n)
        : (l10n.migrationTitle, l10n.migrationBody);
    final (secondStop, secondLabel, onSecond) = onSkip != null
        ? (
            _skipStop,
            again ? l10n.migrationContinueRest : l10n.migrationContinue,
            onSkip,
          )
        : (_laterStop, l10n.migrationNotNow, onLater);
    final progress = this.progress;
    final counted = progress == null
        ? null
        : l10n.migrationProgress(progress.stepIndex + 1, progress.stepCount);
    return _StartupBody(
      children: [
        _Heading(title, live: choosing),
        SizedBox(height: sizes.emptyGapTitle),
        Semantics(liveRegion: choosing, child: _Line(line)),
        SizedBox(height: sizes.emptyGapBody),
        if (choosing) ...[
          InitialFocus(
            // Each failure is a choice of its own, and starts on Try again.
            key: ObjectKey(error),
            stopId: _retryStop,
            child: _Choices(
              buttons: [
                NfButton(
                  label: l10n.migrationTryAgain,
                  onPressed: onRetry,
                  style: NfButtonStyle.filled,
                  size: NfButtonSize.l,
                  stopId: _retryStop,
                ),
                if (onSecond != null)
                  NfButton(
                    label: secondLabel,
                    onPressed: onSecond,
                    style: NfButtonStyle.tonal,
                    size: NfButtonSize.l,
                    stopId: secondStop,
                  ),
              ],
            ),
          ),
        ] else ...[
          const NfSpinner(size: NfSpinnerSize.l),
          if (counted != null) ...[
            SizedBox(height: tokens.spacing.s16),
            Semantics(
              liveRegion: true,
              child: Text(
                counted,
                textAlign: TextAlign.center,
                style: tokens.typography.label.copyWith(
                  color: tokens.colors.text2,
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// What the app shows in place of itself when the data layer cannot be opened:
/// the screen of `StartupStorageFailed` and `StartupStorageNewerVersion`, and,
/// before the first frame, of 1G-14's `StartupFailureApp`.
///
/// ## A failure
///
/// The title, Startup Error; one line that says what went wrong, which is
/// [describeErrorForDisplay]'s redacted summary of [error] and no more (the
/// screen is shown to a person, and the line is what they quote in a bug
/// report); and Retry, filled, when [onRetry] is given. Retry has
/// `autofocus`, so a TV remote reaches it in the first frame even where no
/// `FocusEngine` is above the screen, as in `StartupFailureApp`. It is a stop,
/// `startup-retry`, in the same panel of focus, `startup`, as the migration
/// screen's buttons, and the content is in the same focus scope, `Start-up`,
/// so that Tab and Enter work with the router out of the tree.
///
/// A summary that cannot be made, because the error's `runtimeType` throws,
/// leaves the title and the buttons as they are.
///
/// Under Retry stand the ways out of a failure that stays (plan 6F, R13): "Reset
/// settings" when [onResetSettings] is given, and Factory Reset when
/// [onFactoryReset] is. Whoever gives them asks first.
///
/// A Factory Reset that this start couldn't finish ([ResetUnfinished]) says so
/// in its own words, over Retry alone. So does a device that is full ([noRoom]):
/// with room everything is there again, and nobody is offered to delete it.
///
/// ## A library from a newer version
///
/// With [newerVersion] the screen says that the library was written by a newer
/// version of SkyStream and to install the latest to open it, and that nothing
/// on the device has been changed. It offers no Retry whatever [onRetry] is: no
/// retry on this device can open the file, which is left untouched, and Back
/// leaves the app (1G Ruling 24). Factory Reset stands there too, for a person
/// who can't have that version any more, and never has the focus by itself. It shows no summary: [error] is the file's
/// refusal, kept for the caller's log, and the two lines say all the person can
/// act on.
///
/// ## Where it stands
///
/// As [MigrationScreen] does, above the router's navigator: no `Scaffold`, its
/// own base colour, a transparent `Material`, the view's padding, and the
/// Nightfall theme (`NfTheme.build`) above it.
class StartupFailureView extends StatelessWidget {
  const StartupFailureView({
    super.key,
    required this.error,
    this.onRetry,
    this.onResetSettings,
    this.onFactoryReset,
    this.newerVersion = false,
    this.noRoom = false,
  });

  /// What stopped the data layer.
  final Object error;

  /// Opens the data layer again: Retry. Without it the screen has no Retry.
  final VoidCallback? onRetry;

  /// Asks whether the settings may go, and deletes them. It is given the
  /// button's context, to ask above this screen.
  final void Function(BuildContext context)? onResetSettings;

  /// Asks for a Factory Reset, in the same way.
  final void Function(BuildContext context)? onFactoryReset;

  /// Whether the library was written by a newer version of the app, so that
  /// there is nothing to retry.
  final bool newerVersion;

  /// Whether the device has no room left.
  final bool noRoom;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final retry = newerVersion ? null : onRetry;
    final (title, line) = switch (error) {
      _ when newerVersion => (l10n.storageNewerTitle, l10n.storageNewerBody),
      ResetUnfinished() => (l10n.factoryReset, l10n.settingsFactoryUnfinished),
      _ when noRoom => (l10n.migrationNoRoom, l10n.migrationNoRoomOnly),
      _ => (l10n.startupError, null),
    };
    final summary = line == null ? _summaryOf(error) : '';
    final buttons = [
      if (retry != null)
        NfButton(
          // As the import's screen has it under the same two sentences.
          label: noRoom ? l10n.migrationTryAgain : l10n.retry,
          onPressed: retry,
          style: NfButtonStyle.filled,
          size: NfButtonSize.l,
          autofocus: true,
          stopId: _failureRetryStop,
        ),
      if (onResetSettings case final ask?)
        NfButton(
          label: l10n.settingsResetOnly,
          onPressed: () => ask(context),
          style: NfButtonStyle.tonal,
          size: NfButtonSize.l,
          stopId: _failureSettingsStop,
        ),
      if (onFactoryReset case final ask?)
        NfButton(
          label: l10n.factoryReset,
          onPressed: () => ask(context),
          style: NfButtonStyle.text,
          size: NfButtonSize.l,
          danger: true,
          stopId: _failureFactoryStop,
        ),
    ];
    return ColoredBox(
      color: tokens.colors.base,
      child: _StartupBody(
        children: [
          // It takes the app's place, and nobody has asked for it.
          _Heading(title, live: true),
          if (line != null) ...[
            SizedBox(height: sizes.emptyGapTitle),
            Semantics(liveRegion: true, child: _Line(line)),
          ] else if (summary.isNotEmpty) ...[
            SizedBox(height: sizes.emptyGapTitle),
            _Note(summary),
          ],
          if (buttons.isNotEmpty) ...[
            SizedBox(height: sizes.emptyGapBody),
            _Choices(buttons: buttons),
          ],
        ],
      ),
    );
  }

  /// What [describeErrorForDisplay] says of [error], or nothing when it cannot
  /// say anything: the title and the buttons do not depend on it.
  static String _summaryOf(Object error) {
    try {
      return describeErrorForDisplay(FlutterErrorDetails(exception: error));
    } catch (_) {
      return '';
    }
  }
}

/// What the app shows in place of itself while a reset clears its data: that it
/// does, and nothing to press. It takes a Back, on a phone and on a remote,
/// because leaving would end the app in the middle.
class ClearingView extends StatelessWidget {
  const ClearingView({super.key});

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: ColoredBox(
      color: context.nf.colors.base,
      child: _StartupBody(
        children: [
          _Heading(
            AppLocalizations.of(context)!.settingsResetClearing,
            live: true,
          ),
          SizedBox(height: context.nf.sizes.emptyGapBody),
          const NfSpinner(size: NfSpinnerSize.l),
        ],
      ),
    ),
  );
}

/// What the app shows for a moment before it ends itself after a Factory Reset,
/// where an app that just vanishes looks like a crash (plan 6F, R12).
class ResetDoneView extends StatelessWidget {
  const ResetDoneView({super.key});

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: ColoredBox(
      color: context.nf.colors.base,
      child: _StartupBody(
        children: [
          _Heading(
            AppLocalizations.of(context)!.settingsFactoryDone,
            live: true,
          ),
        ],
      ),
    ),
  );
}

/// The page of the screens: a focus scope that takes focus, a transparent
/// `Material`, the view's padding, and [children] in a column in the middle of
/// what is left, as wide as the kit's status text goes, and wider with larger
/// text, so that its lines and its buttons hold as many words. A column too tall
/// for the window scrolls, as a phone held sideways at large text makes it.
///
/// The scope is the focus owner. The gate takes the router out of the tree, and
/// with it the navigator's own autofocused scope; with nothing under the app's
/// shortcuts focused, Tab and Enter went nowhere on a desktop, and a click on a
/// button did not give it focus. `WidgetsApp` wraps its navigator in a scope of
/// the same kind, and no `FocusTraversalGroup` is needed beside it.
class _StartupBody extends StatelessWidget {
  const _StartupBody({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final safe = MediaQuery.viewPaddingOf(context);
    final size = tokens.typography.body.fontSize!;
    final larger = MediaQuery.textScalerOf(context).scale(size) / size;
    return FocusScope(
      debugLabel: 'Start-up',
      autofocus: true,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            safe.left,
            safe.top,
            safe.right,
            safe.bottom,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.spacing.gutter,
                      vertical: tokens.spacing.s24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth:
                            tokens.sizes.emptyBodyMax * math.max(1, larger),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: children,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A screen's title: the page's heading, in the first text colour. A screen
/// reader says it by itself when it is [live]. That mark stands inside the
/// heading: round it, it would be on a node without words, for a heading is a
/// node of its own.
class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.live = false});

  final String text;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Semantics(
      container: true,
      header: true,
      headingLevel: 1,
      child: Semantics(
        liveRegion: live,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: tokens.typography.titleL.copyWith(color: tokens.colors.text1),
        ),
      ),
    );
  }
}

/// The line under a title: running text, in the second text colour.
class _Line extends StatelessWidget {
  const _Line(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Text(
      text,
      textAlign: TextAlign.center,
      style: tokens.typography.body.copyWith(color: tokens.colors.text2),
    );
  }
}

/// Small print: a note under the buttons, or the one-line summary of an error.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Text(
      text,
      textAlign: TextAlign.center,
      style: tokens.typography.caption.copyWith(color: tokens.colors.text2),
    );
  }
}

/// The buttons of a screen, one panel of focus: two [buttons] in a row on every
/// device but a phone, where their labels fit side by side. On a phone they are
/// stacked, one width, with the first above, and so are more than two
/// everywhere, and two whose labels are too long for a row, as at large text. A
/// phone's 280 dp stack is the kit's own, as the empty state stacks its two
/// buttons, and goes wider for a longer label; and one button stands as it is.
///
/// In the row only the last button is flexible: the first is as wide as its
/// label, and the last has what is left. Two flexible buttons each get half of
/// the free width, which cut a long second label short at 1x text on a tablet
/// and a desktop. A `Wrap` would not do: it breaks a TV's arrow from the first
/// button to the second. One [Flex] lies either way, so that a label that grows
/// past the row leaves the focused button its focus.
class _Choices extends StatelessWidget {
  const _Choices({required this.buttons});

  final List<NfButton> buttons;

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: _groupId,
    kind: FocusGroupKind.panel,
    child: buttons.length == 1 ? buttons.single : _several(context),
  );

  Widget _several(BuildContext context) {
    final tokens = context.nf;
    final gap = tokens.sizes.emptyGapButtons;
    final widths = [
      for (final button in buttons)
        NfButton.widthOf(
          context,
          button.label,
          style: button.style,
          size: button.size,
        ),
    ];
    final row = widths.fold(0.0, (sum, width) => sum + width) + gap;
    return LayoutBuilder(
      builder: (context, room) {
        final stacked =
            tokens.device == DeviceClass.phone ||
            buttons.length > 2 ||
            row > room.maxWidth;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: stacked
                ? widths.fold(tokens.sizes.emptyStackWidth, math.max)
                : double.infinity,
          ),
          child: Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: stacked
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.center,
            children: [
              for (final (i, button) in buttons.indexed) ...[
                // On a TV the focused button grows by a tenth, and the gap is
                // wide enough for the one beside it.
                if (i > 0) SizedBox.square(dimension: gap),
                Flexible(
                  flex: !stacked && i == buttons.length - 1 ? 1 : 0,
                  child: button,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
