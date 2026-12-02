// The 兌換碼 dialog: it shows the player's ID, tells what a pasted code
// gives (or why it cannot be taken) before anything changes, and redeems it.
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/grant_code.dart';
import 'package:karaoke_battle/services/identity.dart';
import 'package:karaoke_battle/services/items.dart';
import 'package:karaoke_battle/state/i18n.dart';
import 'package:karaoke_battle/ui/profile/grant_dialog.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('a pasted code is shown, then redeemed', (tester) async {
    final dir = Directory.systemTemp.createTempSync('grant_dialog');
    addTearDown(() => dir.deleteSync(recursive: true));
    final earned = ValueNotifier(0);
    final (key, pub, items) = await tester.runAsync(() async {
      final key = await Ed25519().newKeyPair();
      final pub = (await key.extractPublicKey()).bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
      final items = ItemService(dataRoot: dir.path, earnedPoints: () => earned.value, points: earned, dailyBonus: 0, playerId: () => 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', grantPublicKeyHex: pub);
      await items.start();
      return (key, pub, items);
    }) as (SimpleKeyPair, String, ItemService);
    addTearDown(items.dispose);
    final identity = IdentityService(dataRoot: dir.path)..identity = Identity(userId: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', createdAt: DateTime(2026));
    Future<String> make(String? player) async {
      final code = GrantCode(kind: GrantKind.points, id: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, player == null ? 8 : 9]), amount: 250, player: player, note: '謝謝');
      return code.encode((await Ed25519().sign(code.payload(), keyPair: key)).bytes);
    }

    final mine = (await tester.runAsync(() => make(null)))!;
    final theirs = (await tester.runAsync(() => make('11111111-2222-4333-8444-555555555555')))!;
    expect(pub, isNotEmpty);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ItemService>.value(value: items),
          ChangeNotifierProvider<IdentityService>.value(value: identity),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(onPressed: () => showGrantDialog(context), child: const Text('open')),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee'), findsOneWidget, reason: 'the player\'s ID to send');
    FilledButton redeem() => tester.widget<FilledButton>(find.ancestor(of: find.text(tr('grant.redeem')), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(redeem().onPressed, isNull);

    // A code made for someone else: why not, and no redeeming.
    await tester.runAsync(() async {
      await tester.enterText(find.byType(TextField), theirs);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.text(tr('grant.notYours')), findsOneWidget);
    expect(redeem().onPressed, isNull);

    // A code for anyone: what it gives, then redeemed.
    await tester.runAsync(() async {
      await tester.enterText(find.byType(TextField), mine);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.text(tr('grant.points', {'n': 250})), findsOneWidget);
    expect(find.text('謝謝'), findsOneWidget);
    expect(redeem().onPressed, isNotNull);
    await tester.runAsync(() async {
      await tester.tap(find.text(tr('grant.redeem')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.text(tr('grant.title')), findsNothing, reason: 'closed after redeeming');
    expect(items.balance, 250);
  });
}
