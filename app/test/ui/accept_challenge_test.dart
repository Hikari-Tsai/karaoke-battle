// Accepting challenges asks to agree to what it allows first.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/ui/replays/export_replay_dialog.dart';

void main() {
  Future<bool?> ask(WidgetTester t, String press) async {
    bool? got;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(onPressed: () async => got = await confirmAcceptChallenge(c), child: const Text('go')))));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.textContaining('直播'), findsOneWidget, reason: 'says it may be used on a stream');
    expect(find.textContaining('包含你的聲音'), findsOneWidget, reason: 'says it may be shared on with the voice');
    await t.tap(find.text(press));
    await t.pumpAndSettle();
    return got;
  }

  testWidgets('cancel says no, agree says yes', (t) async {
    expect(await ask(t, '取消'), isFalse);
    expect(await ask(t, '同意並接受挑戰'), isTrue);
  });

  testWidgets('the opponent can be included only when they agreed', (t) async {
    Future<void> pump(bool consent) => t.pumpWidget(MaterialApp(home: Scaffold(body: OpponentTile(player: '小明', consent: consent, value: true, onChanged: (_) {}))));
    await pump(false);
    expect(t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).onChanged, isNull);
    expect(t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isFalse);
    expect(find.textContaining('沒有同意再次分享'), findsOneWidget);
    await pump(true);
    expect(t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isTrue);
  });
}
