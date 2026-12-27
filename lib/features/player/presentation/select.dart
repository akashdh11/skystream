import 'package:flutter/widgets.dart';

/// Builds for what it [select]s out of something that changes more often.
class Select<T> extends StatefulWidget {
  const Select({
    super.key,
    required this.to,
    required this.select,
    required this.builder,
  });

  final Listenable to;
  final T Function() select;
  final Widget Function(BuildContext context, T selected) builder;

  @override
  State<Select<T>> createState() => _SelectState<T>();
}

class _SelectState<T> extends State<Select<T>> {
  late T _selected;

  @override
  void initState() {
    super.initState();
    widget.to.addListener(_changed);
    _selected = widget.select();
  }

  @override
  void didUpdateWidget(Select<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.to != widget.to) {
      oldWidget.to.removeListener(_changed);
      widget.to.addListener(_changed);
    }
    _selected = widget.select();
  }

  @override
  void dispose() {
    widget.to.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final selected = widget.select();
    if (selected == _selected) return;
    setState(() => _selected = selected);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _selected);
}
