import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart';

/// A column of three text fields, as the stops `a`, `b` and `c` of a TV page:
/// [middle] is `b`, the field under test, and it has somewhere to go on both
/// sides, so that a move to the next or the previous field has a place to land.
///
/// [first] and [last] are the focus nodes of `a` and `c`, for a test whose
/// handler moves focus there itself. `a` and `c` are plain fields.
Widget threeFields(Widget middle, {FocusNode? first, FocusNode? last}) =>
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NfTextField(
          controller: TextEditingController(),
          stopId: 'a',
          focusNode: first,
        ),
        const SizedBox(height: 12),
        middle,
        const SizedBox(height: 12),
        NfTextField(
          controller: TextEditingController(),
          stopId: 'c',
          focusNode: last,
        ),
      ],
    );
