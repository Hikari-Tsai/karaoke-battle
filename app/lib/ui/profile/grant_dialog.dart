// 兌換碼 (a double click on the singer on the profile page): the dialog where
// a gift code from the developer is pasted and
// redeemed (services/grant_code.dart). It shows the player's ID to send to
// the developer for a code made for them only, what a pasted code gives (or
// why it cannot be redeemed) before anything changes, and the codes taken.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../services/identity.dart';
import '../../services/items.dart';
import '../../state/i18n.dart';
import '../widgets/app_dialog.dart';

Future<void> showGrantDialog(BuildContext context) => showDialog<void>(context: context, builder: (_) => const GrantDialog());

class GrantDialog extends StatefulWidget {
  const GrantDialog({super.key});

  @override
  State<GrantDialog> createState() => _GrantDialogState();
}

class _GrantDialogState extends State<GrantDialog> {
  final _text = TextEditingController();
  GrantCheck? _check;
  int _gen = 0;
  bool _busy = false;
  bool _copied = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _onChanged(String s) async {
    final gen = ++_gen;
    if (s.trim().isEmpty) {
      setState(() => _check = null);
      return;
    }
    final c = await context.read<ItemService>().checkGrant(s);
    if (mounted && gen == _gen) setState(() => _check = c);
  }

  Future<void> _redeem() async {
    final items = context.read<ItemService>();
    setState(() => _busy = true);
    final c = await items.redeemGrant(_text.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (c.ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _check = c);
    }
  }

  static String _date(DateTime t) {
    final l = t.toLocal();
    return '${l.year}/${l.month}/${l.day} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final items = context.watch<ItemService>();
    final id = context.watch<IdentityService>().identity?.userId;
    final muted = theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final c = _check;
    final code = c?.code;
    final total = items.grants.fold<int>(0, (s, g) => s + g.points);

    Widget preview() {
      if (c == null) return const SizedBox.shrink();
      if (c.problem != null) {
        return Row(
          children: [
            Icon(Icons.error_outline, size: 20, color: cs.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('grant.${c.problem!.name}'), style: theme.textTheme.bodyMedium?.copyWith(color: cs.error)),
            ),
          ],
        );
      }
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0x33E5A823),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x66E5A823)),
        ),
        child: Row(
          children: [
            const Icon(Icons.card_giftcard, size: 32, color: Color(0xFFFFD66B)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('grant.points', {'n': code!.amount}),
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: const Color(0xFFFFD66B)),
                  ),
                  if (code.note.isNotEmpty) Text(code.note, style: theme.textTheme.bodyMedium),
                  Text(
                    [
                      tr(code.player == null ? 'grant.forAnyone' : 'grant.forYou'),
                      if (code.expires != null) tr('grant.expires', {'at': _date(code.expires!)}),
                    ].join(' · '),
                    style: muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return AppDialog(
      icon: const Icon(Icons.card_giftcard, size: 32),
      title: Text(tr('grant.title')),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The player's ID, for a code made for them only.
            Text(tr('grant.myId'), style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: SelectableText(id ?? '…', style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace')),
                ),
                TextButton.icon(
                  onPressed: id == null
                      ? null
                      : () async {
                          await Clipboard.setData(ClipboardData(text: id));
                          if (!mounted) return;
                          setState(() => _copied = true);
                          unawaited(
                            Future<void>.delayed(const Duration(seconds: 2), () {
                              if (mounted) setState(() => _copied = false);
                            }),
                          );
                        },
                  icon: Icon(_copied ? Icons.check : Icons.copy, size: 18),
                  label: Text(tr(_copied ? 'grant.copied' : 'grant.copy')),
                ),
              ],
            ),
            Text(tr('grant.myIdHint'), style: muted),
            const SizedBox(height: 18),
            TextField(
              controller: _text,
              autofocus: true,
              minLines: 3,
              maxLines: 5,
              onChanged: _onChanged,
              style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
              decoration: InputDecoration(border: const OutlineInputBorder(), hintText: tr('grant.paste')),
            ),
            const SizedBox(height: 12),
            preview(),
            if (items.grants.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(tr('grant.history', {'n': items.grants.length, 'points': total}), style: muted),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('cancel'))),
        FilledButton.icon(onPressed: c != null && c.ok && !_busy ? _redeem : null, icon: const Icon(Icons.redeem, size: 18), label: Text(tr('grant.redeem'))),
      ],
    );
  }
}
