// The opponent shown with a battle take: kept in a folder, notes merged,
// lyric lines given their parts.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/state/battle_view.dart';
import 'package:karaoke_battle/state/duet_parts.dart';
import 'package:karaoke_battle/state/live_trace.dart';
import 'package:karaoke_battle/state/lyrics.dart';
import 'package:karaoke_battle/state/song_data.dart';

NoteList _notes(List<(double, double)> on) => NoteList(
      Float64List.fromList([for (final n in on) n.$1]),
      Float64List.fromList([for (final n in on) n.$1 + 0.5]),
      Float64List.fromList([for (final n in on) n.$2]),
    );

void main() {
  test('the sung line survives the trip as JSON', () {
    final t = LiveTrace()
      ..add(1.0, 60.04, 60.0, 4.2, PitchCategory.good)
      ..add(1.016, 61.5, 61.5, 55.0, PitchCategory.near);
    final back = BattleView.traceFromJson(BattleView.traceToJson(t));
    expect(back.length, 2);
    expect(back.timeAt(1), closeTo(1.016, 1e-5));
    expect(back.midiAt(0), closeTo(60.04, 1e-4));
    expect(back.centsAt(1), 55.0);
    expect(back.categoryAt(1), PitchCategory.near);
  });

  test('a shared opponent is written to a folder and read back', () async {
    final dir = await Directory.systemTemp.createTemp('opp');
    addTearDown(() => dir.delete(recursive: true));
    final v = BattleView(
      player: '小明',
      total: 85,
      rank: 'A',
      part: DuetPart.b,
      mine: DuetPart.a,
      notes: _notes([(15, 62)]),
      trace: LiveTrace()..add(15, 62, 62, 0, PitchCategory.good),
      pitchShift: 1,
      spans: const [DuetSpan(10, 14, DuetPart.a), DuetSpan(14.5, 18, DuetPart.b), DuetSpan(19, 22, DuetPart.both)],
    );
    await BattleView.writeFolder(BattleView.dirIn(dir.path), v.toShareJson());
    final back = (await BattleView.fromFolder(BattleView.dirIn(dir.path)))!;
    expect((back.player, back.total, back.part, back.mine, back.pitchShift), ('小明', 85.0, DuetPart.b, DuetPart.a, 1.0));
    expect(back.isDuet, isTrue);
    expect(back.theirSpans, [(14.5, 18.0), (19.0, 22.0)], reason: 'their part and the lines sung together');
    expect(back.voiceWav, isNull, reason: 'no voice came along');
    expect(back.shareConsent, isFalse, reason: 'a shared opponent is not shared on');
    expect(await BattleView.fromFolder('${dir.path}/none'), isNull);
  });

  test('both sides\' notes on one roll, the together ones once', () {
    final m = mergeBattleNotes(_notes([(1, 60), (5, 64)]), _notes([(3, 62), (5, 64)]));
    expect(m.onset, [1, 3, 5]);
  });

  test('each lyric line takes the part of the span around it', () {
    final lines = [LyricLine(10, 13, 'a'), LyricLine(15, 17, 'b'), LyricLine(18.2, 18.6, 'gap'), LyricLine(20, 21, 'c')];
    const spans = [DuetSpan(10, 14, DuetPart.a), DuetSpan(14.5, 18, DuetPart.b), DuetSpan(19, 22, DuetPart.both)];
    expect(partsOfLines(lines, spans), [DuetPart.a, DuetPart.b, DuetPart.b, DuetPart.both]);
    expect(partsOfLines(lines, const []), isNull);
  });
}
