import 'dart:ui' show Color;

import 'package:flutter/widgets.dart' show WidgetState, WidgetStateProperty;

import '../../tokens/nf_states.dart' show NfStates;

/// The state layer of a control: its content colour laid over its surface at
/// the alpha of the state it is in (IX-03, IX-06).
///
/// A state is never a new surface. A hovered, focused or pressed control keeps
/// its fill and gains a veil of its own content colour, so the same four alphas
/// work on every step of the surface ladder, and over artwork. The alphas are
/// [NfStates]: hover 8 %, focus 10 %, pressed 10 % and dragged 16 %. They are
/// the only hover layer there is (IX-06), so a control takes its layer from
/// here and never sets a hover colour of its own.
///
/// A control shows one layer at a time. When it is in several states the
/// strongest wins, in this order: dragged, pressed, focused, hovered. A
/// disabled control shows none, whatever else it is in: it dims its container
/// and content instead ([NfStates.disabledContainer],
/// [NfStates.disabledContent]).
///
/// The layer fades in and out over `NfMotion.stateLayer`, 50 ms. That belongs
/// to the control that paints it, not to the colour.
abstract final class NfStateLayer {
  /// The colour of the layer for a control that is in [states], or null when
  /// there is none to paint: the control is disabled, or is in none of the
  /// states that have a layer.
  ///
  /// [content] is the colour of the control's content (text and glyphs), laid
  /// at the state's alpha from [alphas]. Its own alpha is replaced, not
  /// multiplied: content colours are opaque.
  ///
  /// Lay the result over the control's surface:
  /// `Color.alphaBlend(layer, surface)`.
  static Color? colorFor(
    Set<WidgetState> states, {
    required Color content,
    required NfStates alphas,
  }) {
    if (states.contains(WidgetState.disabled)) return null;
    final double alpha;
    if (states.contains(WidgetState.dragged)) {
      alpha = alphas.dragged;
    } else if (states.contains(WidgetState.pressed)) {
      alpha = alphas.pressed;
    } else if (states.contains(WidgetState.focused)) {
      alpha = alphas.focus;
    } else if (states.contains(WidgetState.hovered)) {
      alpha = alphas.hover;
    } else {
      return null;
    }
    return content.withValues(alpha: alpha);
  }

  /// [colorFor] as a [WidgetStateProperty], for the `overlayColor` of an ink
  /// and the like.
  ///
  /// There is one property for each pair of [content] and [alphas], and the
  /// same object comes back every time: a widget that is given an equal
  /// property finds it unchanged and does not update.
  static WidgetStateProperty<Color?> property({
    required Color content,
    required NfStates alphas,
  }) {
    final property = _properties.putIfAbsent(
      (content, alphas),
      () => WidgetStateProperty.resolveWith<Color?>(
        (states) => colorFor(states, content: content, alphas: alphas),
      ),
    );
    assert(
      _properties.length < _cacheBound,
      'the state layer cache holds ${_properties.length} properties: a '
      'content colour is made anew on every build',
    );
    return property;
  }

  // Held for the life of the app, keyed by the content colour and the alphas.
  // A key is equal for equal values, and a kit has a handful of content
  // colours, the token colours that controls draw in, and one set of alphas,
  // the theme's: the cache stays small. A colour worked out on every build,
  // an animated one, would grow it without end, which the assert above
  // catches.
  static final Map<(Color, NfStates), WidgetStateProperty<Color?>> _properties =
      {};

  /// The most properties the cache may hold: the kit's content colours,
  /// several times over.
  static const int _cacheBound = 32;
}
