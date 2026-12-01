// A take sung in a battle is marked on its library row.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/song_library.dart';
import 'package:karaoke_battle/state/duet_parts.dart';
import 'package:karaoke_battle/state/shadow_battle.dart';
import 'package:karaoke_battle/ui/widgets/battle_badge.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('badge'));
  tearDown(() => dir.delete(recursive: true));

  Future<void> pump(WidgetTester t, double? total) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: BattleBadge(key: UniqueKey(), take: TakeInfo(id: 'x', dir: dir.path, createdAt: DateTime(2026), total: total))))));
    // The record is read from disk: let the real file reads finish.
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
    }
  }

  testWidgets('a battle take says 對戰 and how it ended; others show nothing', (t) async {
    await pump(t, 90);
    expect(find.text('對戰'), findsNothing);
    await t.runAsync(() => const BattleRecord(replayId: 'r', player: '小明', total: 85, rank: 'A', part: DuetPart.b).save(dir.path));
    await pump(t, 88);
    expect(find.text('對戰'), findsOneWidget);
    expect(find.text('勝'), findsOneWidget);
    expect(find.byTooltip('對戰 小明（唱 B 分部） · 對方 85.0 分'), findsOneWidget);
  });
}
