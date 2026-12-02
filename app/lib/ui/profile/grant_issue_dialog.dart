// 開發模式: 配發兌換碼, making a gift code in the app (as tool/grant_code.dart
// does). It signs with the key file on this computer (services/grant_issuer.dart);
// without that file it says where the key belongs and takes one in: the key
// file's content pasted, or the file picked (an existing key is never
// replaced here).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../services/grant_code.dart';
import '../../services/grant_issuer.dart';
import '../../services/identity.dart';
import '../../state/i18n.dart';
import '../widgets/app_dialog.dart';

Future<void> showGrantIssueDialog(BuildContext context, {GrantIssuer? issuer}) =>
    showDialog<void>(context: context, builder: (_) => GrantIssueDialog(issuer: issuer ?? GrantIssuer()));

class GrantIssueDialog extends StatefulWidget {
  const GrantIssueDialog({super.key, required this.issuer});
  final GrantIssuer issuer;

  @override
  State<GrantIssueDialog> createState() => _GrantIssueDialogState();
}

class _GrantIssueDialogState extends State<GrantIssueDialog> {
  final _points = TextEditingController(text: '100');
  final _player = TextEditingController();
  final _days = TextEditingController();
  final _note = TextEditingController();
  final _keyText = TextEditingController();
  String? _importError;
  bool _forOne = false;

  /// null: still reading the key; else whether it is the app's own.
  bool? _matches;
  String? _keyError;
  String? _error;
  String? _made;
  GrantCode? _madeCode;
  bool _busy = false;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readKey());
  }

  Future<void> _readKey() async {
    final i = widget.issuer;
    if (!i.hasKey) {
      setState(() => _keyError = tr('grantIssue.noKey', {'path': i.keyPath}));
      return;
    }
    _keyError = null;
    try {
      final ok = await i.matchesApp();
      if (mounted) setState(() => _matches = ok);
    } catch (e) {
      if (mounted) setState(() => _keyError = '$e');
    }
  }

  @override
  void dispose() {
    for (final c in [_points, _player, _days, _note, _keyText]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Puts the pasted (or picked) key in place, then reads it.
  Future<void> _importKey(String text) async {
    try {
      await widget.issuer.importKey(text);
      _keyText.clear();
      setState(() => _importError = null);
      await _readKey();
    } catch (e) {
      if (mounted) setState(() => _importError = tr('grantIssue.importFailed', {'why': '$e'}));
    }
  }

  Future<void> _pickKey() async {
    final picked = await FilePicker.pickFiles(dialogTitle: tr('grantIssue.pickKey'), type: FileType.any);
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null || !mounted) return;
    try {
      await _importKey(await File(path).readAsString());
    } catch (e) {
      if (mounted) setState(() => _importError = tr('grantIssue.importFailed', {'why': '$e'}));
    }
  }

  int get _noteBytes => utf8.encode(_note.text.trim()).length;

  Future<void> _make() async {
    final points = int.tryParse(_points.text.trim());
    final daysText = _days.text.trim();
    final days = daysText.isEmpty ? null : int.tryParse(daysText);
    String? problem;
    if (points == null || points <= 0) problem = tr('grantIssue.badPoints');
    if (daysText.isNotEmpty && (days == null || days <= 0)) problem = tr('grantIssue.badDays');
    if (_forOne && _player.text.trim().isEmpty) problem = tr('grantIssue.needPlayer');
    if (_noteBytes > kGrantNoteMax) problem = tr('grantIssue.longNote');
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final (code, text) = await widget.issuer.make(points: points!, player: _forOne ? _player.text : null, days: days, note: _note.text);
      if (!mounted) return;
      setState(() {
        _made = text;
        _madeCode = code;
        _copied = false;
      });
    } on ArgumentError {
      if (mounted) setState(() => _error = tr('grantIssue.badPlayer'));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final ready = _keyError == null && _matches != null;
    final myId = context.watch<IdentityService>().identity?.userId;

    Widget notice(IconData icon, Color color, String text) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: SelectableText(text, style: theme.textTheme.bodySmall?.copyWith(color: color))),
        ]);

    return AppDialog(
      icon: const Icon(Icons.card_giftcard, size: 32),
      title: Text(tr('grantIssue.title')),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // The key: found and the app's own, found but another, or missing.
          if (_keyError != null) ...[
            notice(Icons.key_off, cs.error, _keyError!),
            // No key here: take one in.
            const SizedBox(height: 10),
            TextField(
              controller: _keyText,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
              decoration: InputDecoration(border: const OutlineInputBorder(), hintText: tr('grantIssue.pasteKey')),
            ),
            const SizedBox(height: 8),
            Row(children: [
              OutlinedButton.icon(onPressed: _pickKey, icon: const Icon(Icons.folder_open, size: 18), label: Text(tr('grantIssue.pickKey'))),
              const Spacer(),
              FilledButton.icon(
                onPressed: _keyText.text.trim().isEmpty ? null : () => _importKey(_keyText.text),
                icon: const Icon(Icons.key, size: 18),
                label: Text(tr('grantIssue.saveKey')),
              ),
            ]),
            if (_importError != null) ...[
              const SizedBox(height: 6),
              notice(Icons.error_outline, cs.error, _importError!),
            ],
          ] else if (_matches == false)
            notice(Icons.warning_amber, const Color(0xFFFFB020), tr('grantIssue.otherKey', {'path': widget.issuer.keyPath}))
          else if (_matches == true)
            notice(Icons.key, cs.onSurfaceVariant, tr('grantIssue.key', {'path': widget.issuer.keyPath})),
          const SizedBox(height: 16),
          TextField(
            controller: _points,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: tr('grantIssue.points'), border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(tr('grantIssue.anyone')), icon: const Icon(Icons.groups, size: 18)),
              ButtonSegment(value: true, label: Text(tr('grantIssue.forOne')), icon: const Icon(Icons.person, size: 18)),
            ],
            selected: {_forOne},
            onSelectionChanged: (v) => setState(() => _forOne = v.first),
          ),
          if (_forOne) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _player,
              style: const TextStyle(fontFamily: 'monospace'),
              decoration: InputDecoration(
                labelText: tr('grantIssue.player'),
                helperText: tr('grantIssue.playerHint'),
                border: const OutlineInputBorder(),
                suffixIcon: myId == null
                    ? null
                    : TextButton(onPressed: () => setState(() => _player.text = myId), child: Text(tr('grantIssue.useMine'))),
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _days,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: tr('grantIssue.days'), helperText: tr('grantIssue.daysHint'), border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _note,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr('grantIssue.note'),
              border: const OutlineInputBorder(),
              counterText: '$_noteBytes / $kGrantNoteMax bytes',
              counterStyle: _noteBytes > kGrantNoteMax ? TextStyle(color: cs.error) : null,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            notice(Icons.error_outline, cs.error, _error!),
          ],
          if (_made != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0x2236C98A), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x6636C98A))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text(
                      tr('grantIssue.made', {
                        'points': _madeCode!.amount,
                        'who': _madeCode!.player == null ? tr('grant.forAnyone') : tr('grantIssue.madeFor', {'id': _madeCode!.player!}),
                      }),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _made!));
                      if (mounted) setState(() => _copied = true);
                    },
                    icon: Icon(_copied ? Icons.check : Icons.copy, size: 18),
                    label: Text(tr(_copied ? 'grant.copied' : 'grant.copy')),
                  ),
                ]),
                const SizedBox(height: 6),
                SelectableText(_made!, style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace')),
                const SizedBox(height: 6),
                Text(tr('grantIssue.logged', {'path': widget.issuer.logFile.path}), style: muted),
              ]),
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('close'))),
        FilledButton.icon(
          onPressed: ready && !_busy ? _make : null,
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: Text(tr('grantIssue.make')),
        ),
      ],
    );
  }
}
