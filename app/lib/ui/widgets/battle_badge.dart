// A take sung in a battle says so on its row in the library: "對戰" and how
// it ended, with the opponent and their score on hover.
import 'package:flutter/material.dart';

import '../../services/song_library.dart';
import '../../state/battle_view.dart';
import '../../state/duet_parts.dart';
import '../../state/i18n.dart';
import '../../state/shadow_battle.dart';
import '../sing/piano_roll.dart' show PianoRollPainter;

class BattleBadge extends StatefulWidget {
  const BattleBadge({super.key, required this.take, this.leadingGap = 0});
  final TakeInfo take;

  /// Space before the badge, only when it shows.
  final double leadingGap;

  @override
  State<BattleBadge> createState() => _BattleBadgeState();
}

class _BattleBadgeState extends State<BattleBadge> {
  BattleRecord? _record;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(BattleBadge old) {
    super.didUpdateWidget(old);
    if (old.take.dir != widget.take.dir) _load();
  }

  Future<void> _load() async {
    final r = await BattleRecord.load(widget.take.dir);
    if (mounted) setState(() => _record = r);
  }

  @override
  Widget build(BuildContext context) {
    final r = _record;
    if (r == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    const c = PianoRollPainter.ghostColor;
    final total = widget.take.total;
    final outcome = total == null ? null : r.outcome(total);
    final name = r.player.isEmpty ? tr('replays.unknownPlayer') : r.player;
    final result = switch (outcome) { 1 => tr('battle.badgeWin'), -1 => tr('battle.badgeLose'), 0 => tr('battle.badgeDraw'), _ => null };
    final vs = r.part == null ? tr('battle.vs', {'player': name}) : tr('battle.vsPart', {'player': name, 'part': r.part == DuetPart.a ? 'A' : 'B'});
    return Padding(
      padding: EdgeInsets.only(left: widget.leadingGap),
      child: Tooltip(
        message: '$vs · ${tr('battle.badgeTheirs', {'total': r.total.toStringAsFixed(1)})}',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.withValues(alpha: 0.6)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.sports_kabaddi, size: 14, color: c),
            const SizedBox(width: 4),
            Text(tr('battle.badge'), style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w700)),
            if (result != null) ...[
              const SizedBox(width: 4),
              Text(result, style: theme.textTheme.labelMedium?.copyWith(color: outcome == 1 ? const Color(0xFF30D158) : (outcome == -1 ? theme.colorScheme.onSurfaceVariant : c), fontWeight: FontWeight.w800)),
            ],
          ]),
        ),
      ),
    );
  }
}

/// "vs 小明 85.0": a battle's opponent and their score beside the singer's,
/// lit green when the singer won. On the replay and in the video.
class BattleVsChip extends StatelessWidget {
  const BattleVsChip({super.key, required this.battle, required this.mine, this.large = false});
  final BattleView battle;
  final double mine;

  /// Bigger, with a shadow, for the exported video.
  final bool large;

  @override
  Widget build(BuildContext context) {
    const c = PianoRollPainter.ghostColor;
    final name = battle.player.isEmpty ? tr('replays.unknownPlayer') : battle.player;
    final outcome = (mine - battle.total).abs() < 0.05 ? 0 : (mine > battle.total ? 1 : -1);
    final result = switch (outcome) { 1 => tr('battle.badgeWin'), -1 => tr('battle.badgeLose'), _ => tr('battle.badgeDraw') };
    final size = large ? 18.0 : 13.0;
    const shadow = [Shadow(color: Colors.black, blurRadius: 6)];
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 14 : 10, vertical: large ? 6 : 4),
      decoration: BoxDecoration(
        color: (large ? Colors.black : c).withValues(alpha: large ? 0.55 : 0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: 0.7)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.sports_kabaddi, size: size + 2, color: c),
        const SizedBox(width: 6),
        Text(
          '${tr('battle.vs', {'player': name})}  ${battle.total.toStringAsFixed(1)}',
          style: TextStyle(fontSize: size, color: c, fontWeight: FontWeight.w700, shadows: large ? shadow : null),
        ),
        const SizedBox(width: 8),
        Text(result, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: outcome == 1 ? const Color(0xFF30D158) : (outcome == -1 ? Colors.white70 : c), shadows: large ? shadow : null)),
      ]),
    );
  }
}
