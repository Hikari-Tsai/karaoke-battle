// A day's setlist as text for a stream: numbered with clock times, or as a
// timeline of video timestamps from when the stream started. Copy it, save
// it, or point OBS at today.txt, which the app keeps up to date.
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/settings.dart';
import '../../services/sing_history.dart';
import '../../state/app_services.dart';
import '../../state/i18n.dart';
import '../widgets/app_dialog.dart';
import '../widgets/private_text.dart';
import '../../services/setlist_overlay.dart';
import 'setlist_preview.dart';

/// A day's setlist, or with [range] the OBS setlist: the History's range
/// (from [since], or all takes), the same as the OBS text file.
Future<void> showSetlistDialog(BuildContext context, {required DateTime day, required List<HistoryEntry> entries, bool range = false, DateTime? since}) {
  return showDialog<void>(context: context, builder: (_) => _SetlistDialog(day: day, entries: entries, range: range, since: since));
}

class _SetlistDialog extends StatefulWidget {
  const _SetlistDialog({required this.day, required this.entries, this.range = false, this.since});
  final DateTime day;
  final List<HistoryEntry> entries;
  final bool range;
  final DateTime? since;

  @override
  State<_SetlistDialog> createState() => _SetlistDialogState();
}

class _SetlistDialogState extends State<_SetlistDialog> {
  bool _timeline = false;
  late DateTime _start = _defaultStart();

  /// The first song's start, to the minute (most streams start a bit earlier).
  DateTime _defaultStart() {
    if (widget.entries.isEmpty) return widget.day.add(const Duration(hours: 20));
    final first = widget.entries.map((e) => e.startedAt.toLocal()).reduce((a, b) => a.isBefore(b) ? a : b);
    return DateTime(first.year, first.month, first.day, first.hour, first.minute);
  }

  String _text(AppSettings s) =>
      formatSetlist(widget.entries, day: widget.day, since: widget.since, range: widget.range, scores: s.setlistScores, timelineStart: _timeline ? _start : null);

  /// The OBS setlist's range, as on the History's stats card.
  String get _rangeLabel => widget.since != null ? tr('history.since', {'date': formatStart(widget.since!)}) : tr('history.startAll');

  void _snack(String msg) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _pickStart() async {
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start));
    if (picked == null) return;
    // On the sing day: hours before the day starts belong to the next date.
    final base = widget.range ? dayOf(_defaultStart()) : widget.day;
    var d = DateTime(base.year, base.month, base.day, picked.hour, picked.minute);
    if (picked.hour < kDayStartHour) d = d.add(const Duration(days: 1));
    setState(() => _start = d);
  }

  Future<void> _save(String text) async {
    // No colons in file names (the start's time).
    final name = widget.range ? '${tr('setlist.fileName')} ${_rangeLabel.replaceAll(':', '.')}' : '${tr('setlist.fileName')} ${formatDay(widget.day)}';
    final uri = await FilePicker.saveFile(fileName: '$name.txt', bytes: utf8.encode(text));
    if (uri == null || !mounted) return;
    _snack(tr('setlist.saved', {'path': uri.toFilePath()}));
  }

  /// The OBS setlist: the web page (default) or the text file.
  bool _web = true;

  @override
  Widget build(BuildContext context) {
    final services = context.read<AppServices>();
    final settings = context.watch<AppSettings>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final text = _text(settings);
    // The OBS setlist (the History's range) comes as a web page or a text file.
    final obs = widget.range;
    final scores = SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(tr('setlist.scores')),
      value: settings.setlistScores,
      onChanged: (v) async {
        await settings.setSetlistScores(v);
        services.setlistLog.update();
      },
    );
    return AppDialog(
      title: Text(widget.range ? '${tr('setlist.today')}・$_rangeLabel' : tr('setlist.title', {'date': formatDay(widget.day)})),
      scrollable: true,
      content: SizedBox(
        width: widget.range && _web ? 640 : 560,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (obs) ...[
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, icon: const Icon(Icons.auto_awesome, size: 18), label: Text(tr('setlist.web'))),
                ButtonSegment(value: false, icon: const Icon(Icons.notes, size: 18), label: Text(tr('setlist.plain'))),
              ],
              selected: {_web},
              onSelectionChanged: (v) => setState(() => _web = v.first),
            ),
            const SizedBox(height: 4),
            scores,
          ],
          if (obs && _web)
            const _OverlayUrl()
          else ...[
            if (!obs) scores,
            _textSection(context, text),
            if (obs) ...[
              const SizedBox(height: 16),
              Text(tr('setlist.fileHint'), style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              PrivateText.selectable(services.setlistLog.todayFile, style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              Wrap(spacing: 4, children: [
                TextButton.icon(
                  onPressed: () async {
                    await services.setlistLog.write();
                    await revealPath(services.setlistLog.todayFile);
                  },
                  icon: const Icon(Icons.folder_open, size: 16),
                  label: Text(tr('setlist.reveal')),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: services.setlistLog.todayFile));
                    _snack(tr('setlist.pathCopied'));
                  },
                  icon: const Icon(Icons.link, size: 16),
                  label: Text(tr('setlist.copyPath')),
                ),
              ]),
            ],
          ],
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('close')))],
    );
  }

  /// The setlist as text (clock times or a stream timeline), to copy or save.
  Widget _textSection(BuildContext context, String text) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = _start;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, icon: const Icon(Icons.schedule, size: 18), label: Text(tr('setlist.clock'))),
            ButtonSegment(value: true, icon: const Icon(Icons.timeline, size: 18), label: Text(tr('setlist.timeline'))),
          ],
          selected: {_timeline},
          onSelectionChanged: (v) => setState(() => _timeline = v.first),
        ),
        const SizedBox(width: 12),
        if (_timeline)
          OutlinedButton.icon(
            onPressed: _pickStart,
            icon: const Icon(Icons.play_circle_outline, size: 18),
            label: Text(tr('setlist.streamStart', {'time': '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'})),
          ),
      ]),
      if (_timeline) ...[
        const SizedBox(height: 6),
        Text(tr('setlist.timelineHint'), style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ],
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxHeight: 260),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
        child: SingleChildScrollView(child: SelectableText(text.trimRight(), style: theme.textTheme.bodyMedium?.copyWith(height: 1.5))),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            _snack(tr('setlist.copied'));
          },
          icon: const Icon(Icons.copy, size: 18),
          label: Text(tr('setlist.copy')),
        ),
        OutlinedButton.icon(onPressed: () => _save(text), icon: const Icon(Icons.save_alt, size: 18), label: Text(tr('setlist.save'))),
      ]),
    ]);
  }
}

/// The OBS setlist as a web page: options picked with buttons build the URL
/// (kept in the settings), to copy into an OBS Browser Source.
class _OverlayUrl extends StatelessWidget {
  const _OverlayUrl();

  static const _maxes = ['', '5', '10'];
  static const _themes = ['', 'dark', 'light'];
  static const _scales = ['', '1.25', '1.5'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final server = context.watch<SetlistOverlayServer>();
    final settings = context.watch<AppSettings>();
    final q = Uri.splitQueryString(settings.setlistPageQuery);
    String get(String k) => q[k] ?? '';
    void set(String k, String v) {
      final next = {...q}..remove(k);
      if (v.isNotEmpty) next[k] = v;
      settings.setSetlistPageQuery(Uri(queryParameters: next.isEmpty ? null : next).query);
    }

    final url = next(server.url, q);
    Widget pick(String label, String key, List<String> values, List<String> names) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            SizedBox(width: 72, child: Text(label, style: theme.textTheme.labelLarge)),
            Wrap(spacing: 6, children: [
              for (final (i, v) in values.indexed)
                ChoiceChip(label: Text(names[i]), selected: get(key) == v, onSelected: (_) => set(key, v), visualDensity: VisualDensity.compact),
            ]),
          ]),
        );

    final change = TextButton.icon(
      onPressed: () => showDialog<void>(context: context, builder: (_) => _PortDialog(server: server)),
      icon: const Icon(Icons.swap_horiz, size: 18),
      label: Text(tr('setlist.portChange')),
    );
    if (!server.running) {
      return Row(children: [
        Expanded(child: Text(tr('setlist.pageOff'), style: theme.textTheme.bodySmall?.copyWith(color: cs.error))),
        change,
      ]);
    }
    final moved = server.movedFrom;
    final since = settings.historyClearedAt;
    final preview = SetlistPreview(
      max: int.tryParse(get('max')) ?? 0,
      newestFirst: get('order') == 'new',
      theme: get('theme').isEmpty ? 'glass' : get('theme'),
      scale: double.tryParse(get('scale')) ?? 1,
      scores: settings.setlistScores,
      range: since != null ? tr('history.since', {'date': formatStart(since)}) : tr('history.startAll'),
      width: 168,
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (moved != null)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 4, bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.amber.withValues(alpha: 0.5))),
          child: Row(children: [
            const Icon(Icons.warning_amber_rounded, size: 18, color: Colors.amber),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('setlist.portMoved', {'old': moved, 'port': server.port}), style: theme.textTheme.bodySmall)),
          ]),
        ),
      const SizedBox(height: 4),
      // The options, with a small picture of the page that follows them.
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            pick(tr('setlist.opt.show'), 'max', _maxes, [tr('setlist.opt.all'), tr('setlist.opt.last', {'n': 5}), tr('setlist.opt.last', {'n': 10})]),
            pick(tr('setlist.opt.order'), 'order', const ['', 'new'], [tr('setlist.opt.oldFirst'), tr('setlist.opt.newFirst')]),
            pick(tr('setlist.opt.style'), 'theme', _themes, [tr('setlist.opt.glass'), tr('setlist.opt.dark'), tr('setlist.opt.light')]),
            pick(tr('setlist.opt.size'), 'scale', _scales, [tr('setlist.opt.normal'), tr('setlist.opt.large'), tr('setlist.opt.xlarge')]),
          ]),
        ),
        const SizedBox(width: 16),
        Column(children: [
          preview,
          const SizedBox(height: 4),
          Text(tr('setlist.previewLabel'), style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
      ]),
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
        child: SelectableText(url, style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace', color: cs.primary)),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        FilledButton.icon(
          onPressed: () async {
            final messenger = ScaffoldMessenger.maybeOf(context);
            await Clipboard.setData(ClipboardData(text: url));
            messenger?.showSnackBar(SnackBar(content: Text(tr('setlist.pageCopied'))));
          },
          icon: const Icon(Icons.link, size: 18),
          label: Text(tr('setlist.pageCopy')),
        ),
        OutlinedButton.icon(onPressed: () => launchUrl(Uri.parse(url)), icon: const Icon(Icons.open_in_new, size: 18), label: Text(tr('setlist.pagePreview'))),
        TextButton.icon(onPressed: () => launchUrl(Uri.parse(next(server.url, {...q, 'demo': '1'}))), icon: const Icon(Icons.play_circle_outline, size: 18), label: Text(tr('setlist.pageDemo'))),
        change,
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Text(tr('setlist.pageHint'), style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant))),
        if (server.clientCount > 0) ...[
          const SizedBox(width: 8),
          const Icon(Icons.circle, size: 9, color: Colors.green),
          const SizedBox(width: 4),
          Text(tr('setlist.pageOn', {'n': server.clientCount}), style: theme.textTheme.labelSmall?.copyWith(color: Colors.green)),
        ],
      ]),
    ]);
  }

  /// [base] with the options [q] (none: as it is).
  static String next(String base, Map<String, String> q) => q.isEmpty ? base : '$base?${Uri(queryParameters: q).query}';
}

/// Picks the setlist page's port, for when another program has it.
class _PortDialog extends StatefulWidget {
  const _PortDialog({required this.server});
  final SetlistOverlayServer server;

  @override
  State<_PortDialog> createState() => _PortDialogState();
}

class _PortDialogState extends State<_PortDialog> {
  late final _port = TextEditingController(text: widget.server.running ? '${widget.server.port}' : '');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _port.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    setState(() => _busy = true);
    final err = await widget.server.usePort(int.tryParse(_port.text.trim()) ?? 0);
    if (!mounted) return;
    if (err == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(tr('setlist.portDone', {'port': widget.server.port}))));
      Navigator.pop(context);
      return;
    }
    setState(() {
      _busy = false;
      _error = tr('setlist.port.$err');
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: Text(tr('setlist.portTitle')),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('setlist.portHint'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(
            controller: _port,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            decoration: InputDecoration(labelText: tr('setlist.port'), hintText: '$kSetlistDefaultPort', errorText: _error, border: const OutlineInputBorder()),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _busy ? null : _apply(),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
        FilledButton(onPressed: _busy ? null : _apply, child: Text(tr('setlist.portApply'))),
      ],
    );
  }
}
