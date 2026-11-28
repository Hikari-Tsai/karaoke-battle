// A song's title edited in place: double click, type, Enter / Esc / click away.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/ui/widgets/inline_edit_text.dart';

void main() {
  Future<List<String>> pump(WidgetTester t) async {
    final got = <String>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          SizedBox(width: 300, child: InlineEditText(text: 'Track 01', tooltip: 'tip', onChanged: got.add)),
          const SizedBox(height: 200, width: 300, child: Text('elsewhere')),
        ]),
      ),
    ));
    return got;
  }

  Future<void> edit(WidgetTester t) async {
    final title = find.text('Track 01');
    // A mouse, as on the desktop.
    await t.tap(title, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(title, kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  }

  testWidgets('a single click does nothing; a double click edits in place, Enter keeps it', (t) async {
    final got = await pump(t);
    await t.tap(find.text('Track 01'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await edit(t);
    // The old title is selected, so typing replaces it.
    await t.enterText(find.byType(TextField), '  小幸運 ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(got, ['小幸運']);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('Esc, an empty title or the same title change nothing', (t) async {
    final got = await pump(t);
    await edit(t);
    await t.enterText(find.byType(TextField), 'other');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await edit(t);
    await t.enterText(find.byType(TextField), '   ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    await edit(t);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(got, isEmpty);
  });

  testWidgets('clicking elsewhere keeps the new title', (t) async {
    final got = await pump(t);
    await edit(t);
    await t.enterText(find.byType(TextField), '晴天');
    await t.tapAt(t.getCenter(find.text('elsewhere')));
    await t.pumpAndSettle();
    expect(got, ['晴天']);
    expect(find.byType(TextField), findsNothing);
  });
}
