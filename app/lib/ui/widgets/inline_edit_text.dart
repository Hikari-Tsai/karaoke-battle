// A line of text that a double click turns into a text field right where it
// is, e.g. a song's title on its library card.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shows [text]; a double click edits it in place. Enter or clicking
/// elsewhere keeps the new text, Esc (or leaving it empty) keeps the old.
/// [onChanged] gets the new text, trimmed, only when it differs.
class InlineEditText extends StatefulWidget {
  const InlineEditText({super.key, required this.text, required this.onChanged, this.style, this.tooltip});
  final String text;
  final ValueChanged<String> onChanged;
  final TextStyle? style;

  /// Shown on hover, e.g. that a double click edits it.
  final String? tooltip;

  @override
  State<InlineEditText> createState() => _InlineEditTextState();
}

class _InlineEditTextState extends State<InlineEditText> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _finish(keep: true);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _start() {
    _text.value = TextEditingValue(text: widget.text, selection: TextSelection(baseOffset: 0, extentOffset: widget.text.length));
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _finish({required bool keep}) {
    if (!_editing) return;
    setState(() => _editing = false);
    final t = _text.text.trim();
    if (keep && t.isNotEmpty && t != widget.text) widget.onChanged(t);
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) {
      Widget label = GestureDetector(
        onDoubleTap: _start,
        child: Text(widget.text, style: widget.style, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
      if (widget.tooltip != null) label = Tooltip(message: widget.tooltip, waitDuration: const Duration(milliseconds: 800), child: label);
      return label;
    }
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => _finish(keep: false)},
      // Exactly as tall as the text it replaces, so the card does not jump;
      // an underline shows it is being edited.
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5))),
        child: TextField(
          controller: _text,
          focusNode: _focus,
          style: widget.style,
          maxLines: 1,
          decoration: const InputDecoration.collapsed(hintText: ''),
          onSubmitted: (_) => _finish(keep: true),
          onTapOutside: (_) => _focus.unfocus(),
        ),
      ),
    );
  }
}
