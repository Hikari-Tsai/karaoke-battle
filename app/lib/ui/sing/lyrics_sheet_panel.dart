// The lyrics sheet: lyrics pasted without timing, shown as a see-through
// notebook over the right of the stage. Nothing follows the song: the
// singer scrolls it, and can tap a line to mark where they are. It slides in
// and out from a pull tab on the right edge, like the dashboard on the left.
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../state/i18n.dart';

/// A line like 「[段落一]」, 「【副歌】」 or "(Chorus)": a section heading.
bool isSheetHeading(String line) =>
    RegExp(r'^\s*[\[【(（〔「].*[\]】)）〕」]\s*$').hasMatch(line);

/// The notebook with its pull tab, filling the stage (only the tab and the
/// panel take pointer events). [text] null: no sheet yet, the panel offers
/// [onPaste] instead.
class LyricsSheetDrawer extends StatelessWidget {
  const LyricsSheetDrawer({
    super.key,
    required this.text,
    required this.shown,
    required this.onToggle,
    this.onPaste,
    this.top = 52,
  });
  final String? text;
  final bool shown;
  final VoidCallback onToggle;
  final VoidCallback? onPaste;

  /// Below the buttons in the stage's top right corner.
  final double top;

  static const tabWidth = 26.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth * 0.4).clamp(240.0, 440.0);
        return Stack(
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              right: shown ? 6 : -width,
              top: top,
              bottom: 8,
              width: width + tabWidth + 2,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Material(
                      color: cs.surface.withValues(alpha: 0.88),
                      elevation: 4,
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(10),
                      ),
                      child: InkWell(
                        key: const Key('sheet.tab'),
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(10),
                        ),
                        onTap: onToggle,
                        child: Tooltip(
                          message: tr(shown ? 'sheet.hide' : 'sheet.show'),
                          child: SizedBox(
                            width: tabWidth,
                            height: 56,
                            child: Icon(
                              shown ? Icons.chevron_right : Icons.menu_book,
                              size: 20,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  SizedBox(
                    width: width,
                    // Off stage it takes no clicks or focus.
                    child: IgnorePointer(
                      ignoring: !shown,
                      child: LyricsSheetPanel(text: text, onPaste: onPaste),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class LyricsSheetPanel extends StatefulWidget {
  const LyricsSheetPanel({
    super.key,
    required this.text,
    this.onClose,
    this.onPaste,
  });
  final String? text;

  /// A close button in the header; none when null (the drawer's tab closes).
  final VoidCallback? onClose;

  /// No sheet yet: a button to paste one; disabled when null.
  final VoidCallback? onPaste;

  @override
  State<LyricsSheetPanel> createState() => _LyricsSheetPanelState();
}

class _LyricsSheetPanelState extends State<LyricsSheetPanel> {
  final _scroll = ScrollController();

  /// The line tapped last (where the singer is); null = none.
  int? _mark;

  static const _white = Color(0xF2FFFFFF);
  static const _muted = Color(0x99FFFFFF);
  static const _amber = Color(0xFFFFC857);

  @override
  void didUpdateWidget(LyricsSheetPanel old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _mark = null;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _lines(String text) {
    final lines = text.split('\n');
    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        itemCount: lines.length,
        itemBuilder: (context, i) {
          final line = lines[i];
          if (line.trim().isEmpty) return const SizedBox(height: 18);
          if (isSheetHeading(line)) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line.trim(),
                style: const TextStyle(color: _muted, fontSize: 14),
              ),
            );
          }
          final marked = _mark == i;
          return InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() => _mark = marked ? null : i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                line.trim(),
                style: TextStyle(
                  color: marked ? _amber : _white,
                  fontSize: 19,
                  height: 1.3,
                  fontWeight: marked ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _empty() => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('sheet.empty'),
          style: const TextStyle(
            color: _white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr('sheet.emptyHint'),
          style: const TextStyle(color: _muted, fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 16),
        FilledButton.tonalIcon(
          key: const Key('sheet.paste'),
          onPressed: widget.onPaste,
          icon: const Icon(Icons.content_paste, size: 18),
          label: Text(tr('sheet.paste')),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    // The wheel over the sheet scrolls only the sheet: claim every scroll
    // signal here, even at the top or bottom of the list where its own
    // Scrollable declines it, so the piano roll behind does not zoom.
    return Listener(
      onPointerSignal: (e) {
        if (e is PointerScrollEvent) {
          GestureBinding.instance.pointerSignalResolver.register(e, (_) {});
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x99141420),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x33FFFFFF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    widget.onClose == null ? 14 : 8,
                    6,
                    widget.onClose == null ? 12 : 6,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.menu_book, size: 20, color: _white),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr('sheet.title'),
                          style: const TextStyle(
                            color: _white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (widget.onClose != null)
                        IconButton(
                          key: const Key('sheet.close'),
                          tooltip: tr('sheet.hide'),
                          onPressed: widget.onClose,
                          icon: const Icon(
                            Icons.close,
                            color: _white,
                            size: 20,
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0x26FFFFFF)),
                Expanded(
                  child: text == null || text.trim().isEmpty
                      ? _empty()
                      : _lines(text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
