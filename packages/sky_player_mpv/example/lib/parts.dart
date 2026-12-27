import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// A control that asks the engine for [method]: one of the port's, or
/// `window.` and one of its window's. Null when it asks for nothing. It is off
/// while it has nothing to call.
abstract interface class Control implements Widget {
  String? get method;
}

/// A button.
class Press extends StatelessWidget implements Control {
  const Press(
    this.method, {
    super.key,
    this.label,
    this.isOn = false,
    required this.onPressed,
  });

  @override
  final String? method;

  /// What stands on it, if not [method].
  final String? label;

  /// Whether what it asks for is so already.
  final bool isOn;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final text = Text(label ?? method!);
    return isOn
        ? FilledButton.tonal(onPressed: onPressed, child: text)
        : OutlinedButton(onPressed: onPressed, child: text);
  }
}

/// Something that is on or off.
class Toggle extends StatelessWidget implements Control {
  const Toggle(
    this.method, {
    super.key,
    this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  final String? method;

  /// What stands on it, if not [method].
  final String? label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => FilterChip(
    label: Text(label ?? method!, style: const TextStyle(fontSize: 12)),
    selected: value,
    onSelected: onChanged,
  );
}

/// One of several values, each with its name.
class Choice<T> extends StatelessWidget implements Control {
  const Choice(
    this.method, {
    super.key,
    this.label,
    required this.value,
    required this.of,
    this.can,
    required this.onChanged,
  });

  @override
  final String? method;

  /// What stands before it, if not [method].
  final String? label;
  final T value;
  final Map<String, T> of;

  /// Which of them can be chosen. Null means all.
  final bool Function(T value)? can;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label ?? method!, overflow: TextOverflow.ellipsis)),
      DropdownButton<T>(
        value: value,
        isDense: true,
        style: DefaultTextStyle.of(context).style,
        // For a null that is none of the values.
        hint: const Text('as usual', style: TextStyle(fontSize: 12)),
        items: [
          for (final MapEntry(key: name, :value) in of.entries)
            DropdownMenuItem(
              value: value,
              enabled: can?.call(value) ?? true,
              child: Text(name),
            ),
        ],
        onChanged: onChanged == null ? null : (value) => onChanged!(value as T),
      ),
    ],
  );
}

/// A number between two others.
class Dial extends StatefulWidget implements Control {
  const Dial(
    this.method, {
    super.key,
    this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.words,
    this.onStart,
    this.onDrag,
    required this.onDone,
  });

  @override
  final String? method;

  /// What stands before it, if not [method].
  final String? label;
  final double value;
  final double min;
  final double max;
  final String Function(double value) words;

  /// Called as a drag begins, at every step of it, and with what it ended on.
  final VoidCallback? onStart;
  final ValueChanged<double>? onDrag;
  final ValueChanged<double>? onDone;

  @override
  State<Dial> createState() => _DialState();
}

class _DialState extends State<Dial> {
  /// Null while nobody drags it.
  double? _dragged;

  void _drag(double value) {
    setState(() => _dragged = value);
    widget.onDrag?.call(value);
  }

  void _end(double value) {
    setState(() => _dragged = null);
    widget.onDone?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final value = (_dragged ?? widget.value).clamp(widget.min, widget.max);
    return Row(
      children: [
        SizedBox(width: 125, child: Text(widget.label ?? widget.method!)),
        Expanded(
          child: Slider(
            value: value,
            min: widget.min,
            max: widget.max,
            onChangeStart: (_) => widget.onStart?.call(),
            onChanged: widget.onDone == null ? null : _drag,
            onChangeEnd: _end,
          ),
        ),
        SizedBox(width: 55, child: Text(widget.words(value))),
      ],
    );
  }
}

/// A line to type into, or several.
class Field extends StatelessWidget {
  const Field(
    this.label,
    this.controller, {
    super.key,
    this.hint,
    this.lines = 1,
    this.isSecret = false,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final int lines;

  /// Whether what is typed is hidden.
  final bool isSecret;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    maxLines: lines,
    obscureText: isSecret,
    autocorrect: false,
    enableSuggestions: false,
    style: const TextStyle(fontSize: 12),
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 12),
      hintText: hint,
      isDense: true,
      border: const OutlineInputBorder(),
    ),
  );
}

/// Controls one after the other, in as many lines as they need.
class Controls extends StatelessWidget {
  const Controls(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: children,
  );
}

/// What belongs together, under a title.
class Group extends StatelessWidget {
  const Group(this.title, this.children, {super.key});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        ...children,
      ],
    ),
  );
}

/// A part of the screen that scrolls by itself.
class ScrollingColumn extends StatelessWidget {
  const ScrollingColumn(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: false,
    padding: const EdgeInsets.all(10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: children,
    ),
  );
}

/// Builds [builder] anew ten times a second, while [isMoving]: often enough for
/// a clock, and little work beside a film.
class Moving extends StatefulWidget {
  const Moving({super.key, required this.isMoving, required this.builder});
  final bool isMoving;
  final WidgetBuilder builder;

  @override
  State<Moving> createState() => _MovingState();
}

class _MovingState extends State<Moving> {
  Timer? _timer;

  void _followWidget() {
    if (widget.isMoving == (_timer != null)) return;
    _timer?.cancel();
    _timer = widget.isMoving
        ? Timer.periodic(
            const Duration(milliseconds: 100),
            (_) => setState(() {}),
          )
        : null;
  }

  @override
  void initState() {
    super.initState();
    _followWidget();
  }

  @override
  void didUpdateWidget(Moving old) {
    super.didUpdateWidget(old);
    _followWidget();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
