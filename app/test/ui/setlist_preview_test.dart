import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/ui/history/setlist_preview.dart';

void main() {
  Future<void> pump(WidgetTester t, SetlistPreview p) => t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: p))));

  testWidgets('follows the options: how many, which order, scores or not', (t) async {
    await pump(t, const SetlistPreview(max: 5, newestFirst: false, theme: 'glass', scale: 1, scores: true, range: 'R'));
    expect(find.text('演員'), findsOneWidget, reason: 'the latest');
    expect(find.text('稻香'), findsOneWidget);
    expect(find.text('夜に駆ける'), findsNothing, reason: 'only the last 5');
    expect(find.text('96.2'), findsOneWidget);
    expect(t.getTopLeft(find.text('稻香')).dy, lessThan(t.getTopLeft(find.text('演員')).dy));

    await pump(t, const SetlistPreview(max: 5, newestFirst: true, theme: 'light', scale: 1.5, scores: false, range: 'R'));
    expect(find.text('96.2'), findsNothing);
    expect(t.getTopLeft(find.text('稻香')).dy, greaterThan(t.getTopLeft(find.text('演員')).dy));
    expect(t.takeException(), isNull);
  });
}
