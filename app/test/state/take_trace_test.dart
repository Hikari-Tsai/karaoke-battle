// The replay's sung line is drawn in the key the take was sung in, where the
// roll draws the notes (scoring's shift is towards the song's own key).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/state/live_trace.dart';
import 'package:karaoke_battle/state/song_data.dart';
import 'package:karaoke_battle/state/take_trace.dart';

void main() {
  final notes = NoteList(Float64List.fromList([0.0]), Float64List.fromList([1.0]), Float64List.fromList([64]));
  F0Curve sung(double midi) => F0Curve(Float64List.fromList([0.2, 0.5]), Float64List.fromList([midi, midi]), Float64List.fromList([1, 1]));

  test('5 keys down, sung on the notes: the line lies on the notes drawn 5 keys down', () {
    // Scoring compares with the original key: 59 + 5 = 64.
    final t = buildTakeTrace(notes, sung(59), shift: 5, pitchShift: -5);
    expect(t.displayAt(0), closeTo(59, 1e-4));
    expect(t.categoryAt(0), PitchCategory.good);
  });

  test('1 key up (scoring shift 11): on the notes drawn 1 key up', () {
    final t = buildTakeTrace(notes, sung(65), shift: 11, pitchShift: 1);
    expect(t.displayAt(0), closeTo(65, 1e-4));
    expect(t.categoryAt(0), PitchCategory.good);
  });

  test('5 keys down but sung a semitone flat: still shown flat', () {
    final t = buildTakeTrace(notes, sung(58), shift: 6, pitchShift: -5);
    expect(t.displayAt(0), closeTo(59, 1e-4), reason: 'scoring moved it; the line follows the score');
    final flat = buildTakeTrace(notes, sung(58), shift: 5, pitchShift: -5);
    expect(flat.displayAt(0), closeTo(58, 1e-4));
    expect(flat.categoryAt(0), isNot(PitchCategory.good));
  });

  test('no key change: as before', () {
    final t = buildTakeTrace(notes, sung(64.3));
    expect(t.displayAt(0), closeTo(64.3, 1e-4));
    expect(t.categoryAt(0), PitchCategory.good);
  });
}
