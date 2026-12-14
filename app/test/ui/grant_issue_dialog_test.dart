// 開發模式 › 配發兌換碼: with no key on the computer it takes one in (pasted),
// then makes a code that checks out against that key.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/grant_code.dart';
import 'package:karaoke_battle/services/grant_issuer.dart';
import 'package:karaoke_battle/services/identity.dart';
import 'package:karaoke_battle/state/i18n.dart';
import 'package:karaoke_battle/ui/profile/grant_issue_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

void main() {
  testWidgets('no key: one is pasted in, then a code is made', (tester) async {
    final dir = Directory.systemTemp.createTempSync('grant_issue');
    addTearDown(() => dir.deleteSync(recursive: true));
    final source = GrantIssuer(p.join(dir.path, 'source.json'));
    final pub = (await tester.runAsync(source.keygen))!;
    final issuer = GrantIssuer(p.join(dir.path, 'here', 'grant_key.json'));
    final identity = IdentityService(dataRoot: dir.path)..identity = Identity(userId: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', createdAt: DateTime(2026));
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<IdentityService>.value(
        value: identity,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showGrantIssueDialog(context, issuer: issuer),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    FilledButton button(String key) => tester.widget<FilledButton>(find.ancestor(of: find.text(tr(key)), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(find.textContaining(issuer.keyPath), findsOneWidget, reason: 'where the key belongs');
    expect(button('grantIssue.make').onPressed, isNull, reason: 'nothing to sign with');

    // The key file's content, pasted and saved.
    await tester.enterText(find.byType(TextField).first, source.keyFile.readAsStringSync());
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text(tr('grantIssue.saveKey')));
      for (var i = 0; i < 20 && !issuer.hasKey; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(issuer.hasKey, isTrue);
    expect(find.textContaining(tr('grantIssue.otherKey', {'path': issuer.keyPath}).substring(0, 4)), findsOneWidget, reason: 'a test key, not the app\'s: said so');
    expect(button('grantIssue.make').onPressed, isNotNull);

    // A code for this player: my ID filled in, made, shown and checked.
    await tester.tap(find.text(tr('grantIssue.forOne')));
    await tester.pump();
    await tester.tap(find.text(tr('grantIssue.useMine')));
    await tester.pump();
    // Too many days: said so, and the code ends on the last day it can hold.
    await tester.enterText(find.widgetWithText(TextField, tr('grantIssue.days')), '99999999');
    await tester.pump();
    expect(find.text(tr('grantIssue.daysCapped')), findsOneWidget);
    // A note past 40 characters is cut, and said so.
    final note = find.widgetWithText(TextField, tr('grantIssue.note'));
    await tester.enterText(note, '測' * 45);
    await tester.pump();
    expect(tester.widget<TextField>(note).controller!.text, '測' * 40);
    expect(find.text(tr('grantIssue.noteCut')), findsOneWidget);
    await tester.enterText(note, '測試');
    await tester.pump();
    expect(find.text(tr('grantIssue.noteCut')), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.text(tr('grantIssue.make')));
      for (var i = 0; i < 40 && !issuer.logFile.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    final shown = tester.widgetList<SelectableText>(find.byType(SelectableText)).map((t) => t.data ?? '').firstWhere((s) => s.startsWith(kGrantPrefix));
    final (code, sig) = GrantCode.decode(shown);
    expect((code.amount, code.player, code.note, code.expires), (100, 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee', '測試', kGrantLatestExpiry));
    expect((await tester.runAsync(() => code.verify(sig, publicKeyHex: pub)))!, isTrue);
    expect(issuer.logFile.readAsStringSync(), contains(code.idHex));
  });
}
