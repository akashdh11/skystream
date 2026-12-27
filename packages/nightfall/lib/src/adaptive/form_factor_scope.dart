import 'package:flutter/rendering.dart' show MouseTracker, RendererBinding;
import 'package:flutter/widgets.dart';

import 'form_factor.dart';

/// Resolves the [FormFactor] of the window below it and publishes it, so that
/// [FormFactor.of] and [FormFactor.maybeOf] answer from one place.
///
/// The app builds one above its router. [isTv] and [isDesktopOs] are facts of
/// the device, which the platform reports. The size and the covered edges of
/// the window come from the nearest [MediaQuery]. There is a pointer on a
/// desktop OS, and elsewhere once a mouse is connected: the scope listens to
/// the mouse tracker, so a mouse plugged into a tablet gives the next frame a
/// pointer, and unplugging it takes the pointer away.
///
/// A window that has no size keeps the layout of its last one: Windows says 0 × 0
/// of a window that is minimised, and a computer isn't a phone meanwhile, nor is
/// anything below built for one and back again.
///
/// The scope reads [MediaQuery.sizeOf] and [MediaQuery.viewPaddingOf] and
/// nothing else, so an open keyboard, which changes the view insets, never
/// reaches it. Its dependents rebuild only when the resolved [FormFactor]
/// differs from the last one.
class FormFactorScope extends StatefulWidget {
  const FormFactorScope({
    super.key,
    required this.isTv,
    required this.isDesktopOs,
    required this.child,
  });

  /// Whether the device is a TV.
  final bool isTv;

  /// Whether the OS is macOS, Windows or Linux.
  final bool isDesktopOs;

  /// The widget below this scope.
  final Widget child;

  @override
  State<FormFactorScope> createState() => _FormFactorScopeState();
}

class _FormFactorScopeState extends State<FormFactorScope> {
  late final MouseTracker _mouseTracker;
  late bool _mouseConnected;

  /// The last size that was one, or null before the first.
  Size? _windowSize;

  @override
  void initState() {
    super.initState();
    _mouseTracker = RendererBinding.instance.mouseTracker;
    _mouseConnected = _mouseTracker.mouseIsConnected;
    _mouseTracker.addListener(_onMouseTrackerChanged);
  }

  @override
  void dispose() {
    _mouseTracker.removeListener(_onMouseTrackerChanged);
    super.dispose();
  }

  // The tracker notifies when a mouse connects or the last one leaves, and not
  // when one moves.
  void _onMouseTrackerChanged() {
    setState(() => _mouseConnected = _mouseTracker.mouseIsConnected);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (!size.isEmpty) _windowSize = size;
    return _FormFactorInherited(
      value: FormFactor.resolve(
        isTv: widget.isTv,
        isDesktopOs: widget.isDesktopOs,
        windowSize: _windowSize ?? size,
        hasPointer: widget.isDesktopOs || _mouseConnected,
        safeArea: MediaQuery.viewPaddingOf(context),
      ),
      child: widget.child,
    );
  }
}

class _FormFactorInherited extends InheritedWidget {
  const _FormFactorInherited({required this.value, required super.child});

  final FormFactor value;

  @override
  bool updateShouldNotify(_FormFactorInherited oldWidget) =>
      value != oldWidget.value;
}

/// The form factor of the nearest [FormFactorScope] above [context], or null
/// when there is none. It makes [context] depend on the scope.
///
/// This is the body of [FormFactor.maybeOf]. It sits here because the widget
/// that carries the value is private to this file, and `nightfall.dart`
/// exports [FormFactorScope] alone from it.
FormFactor? scopedFormFactor(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_FormFactorInherited>()?.value;

/// [scopedFormFactor] without following it: [context] depends on nothing. The
/// body of [FormFactor.peek].
FormFactor? peekScopedFormFactor(BuildContext context) =>
    context.getInheritedWidgetOfExactType<_FormFactorInherited>()?.value;
