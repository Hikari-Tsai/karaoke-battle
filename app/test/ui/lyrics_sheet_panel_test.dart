import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/ui/lyrics/lyrics_actions.dart';
import 'package:karaoke_battle/ui/sing/lyrics_sheet_panel.dart';

void main() {
  test('pasted text: line ends trimmed, one blank line between verses', () {
    expect(cleanLyricsSheet('\n\n[段落一]  \r\n第一句\n\n\n\n第二句   \n\n'), '[段落一]\n第一句\n\n第二句');
    expect(cleanLyricsSheet('  \n \n'), '');
  });

  test('section headings', () {
    expect(isSheetHeading('[段落一]'), isTrue);
    expect(isSheetHeading(' 【副歌】 '), isTrue);
    expect(isSheetHeading('(Chorus)'), isTrue);
    expect(isSheetHeading('我不該 我不該'), isFalse);
    expect(isSheetHeading('(啊) 想當時'), isFalse);
  });

  testWidgets('the drawer slides out from its tab and back; without a sheet it offers to paste', (tester) async {
    var shown = false, pasted = 0;
    String? text;
    Future<void> pump() => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SizedBox(
                width: 800,
                height: 600,
                child: Stack(children: [
                  Positioned.fill(
                    child: LyricsSheetDrawer(text: text, shown: shown, onToggle: () => setState(() => shown = !shown), onPaste: () => pasted++),
                  ),
                ]),
              ),
            ),
          ),
        ));
    await pump();
    final tab = find.byKey(const Key('sheet.tab'));
    final closedX = tester.getTopLeft(tab).dx;
    expect(tester.getTopRight(tab).dx, closeTo(800, 4), reason: 'only the tab shows, at the right edge');
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(shown, isTrue);
    expect(tester.getTopLeft(tab).dx, lessThan(closedX - 200), reason: 'pulled out with the panel');
    await tester.tap(find.byKey(const Key('sheet.paste')));
    expect(pasted, 1);
    text = '第一句\n第二句';
    await pump();
    expect(find.text('第二句'), findsOneWidget);
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(shown, isFalse);
    expect(tester.getTopLeft(tab).dx, closeTo(closedX, 1));
  });

  testWidgets('scrolls by hand, marks a tapped line, closes', (tester) async {
    var closed = false;
    final text = ['[段落一]', for (var i = 0; i < 40; i++) '第 $i 句', '', '[段落二]', '最後一句'].join('\n');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(child: SizedBox(width: 360, height: 400, child: LyricsSheetPanel(text: text, onClose: () => closed = true))),
      ),
    ));
    expect(find.text('全曲歌詞'), findsOneWidget);
    expect(find.text('[段落一]'), findsOneWidget);
    expect(find.text('最後一句'), findsNothing, reason: 'below the fold until scrolled');

    Color colorOf(String s) => tester.widget<Text>(find.text(s)).style!.color!;
    final plain = colorOf('第 0 句');
    await tester.tap(find.text('第 0 句'));
    await tester.pump();
    expect(colorOf('第 0 句'), isNot(plain), reason: 'marked');
    await tester.tap(find.text('第 0 句'));
    await tester.pump();
    expect(colorOf('第 0 句'), plain, reason: 'tapped again: unmarked');

    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('最後一句'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sheet.close')));
    expect(closed, isTrue);
  });
}
