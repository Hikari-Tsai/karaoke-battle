// A duet's notes are drawn in the colour of the part singing them, as the
// lyrics show the parts: the singer's own yellow, the partner's light blue,
// the lines sung together green; notes outside the parts keep the theme's.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/state/duet_parts.dart';
import 'package:karaoke_battle/state/song_data.dart';
import 'package:karaoke_battle/ui/sing/piano_roll.dart';

void main() {
  testWidgets('duet notes take their part\'s colour', (tester) async {
    // Static roll over 0..8 s: x = 46 + t / 8 * 800; MIDI 60 sits at y = 200.
    // The last two notes lie past every part (the second one used to read
    // past the end of the parts and stop the painting).
    final notes = NoteList(Float64List.fromList([0.5, 2.0, 3.5, 5.0, 6.5]), Float64List.fromList([1.5, 3.0, 4.5, 6.0, 7.0]), Float64List.fromList([60, 60, 60, 60, 60]));
    final painter = PianoRollPainter(
      notes: notes,
      refF0: F0Curve.empty(),
      trace: null,
      colors: _colors,
      minMidi: 48,
      maxMidi: 72,
      totalDuration: 8,
      duetMine: DuetPart.a,
      duetSpans: const [DuetSpan(0.4, 1.6, DuetPart.a), DuetSpan(1.9, 3.1, DuetPart.b), DuetSpan(3.4, 4.6, DuetPart.both)],
    );
    final rec = ui.PictureRecorder();
    painter.paint(Canvas(rec), const Size(846, 400));
    final picture = rec.endRecording();
    final bytes = await tester.runAsync(() async {
      final img = await picture.toImage(846, 400);
      return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });
    Color at(double t) {
      final x = (46 + t / 8 * 800).round(), o = (200 * 846 + x) * 4;
      return Color.fromARGB(255, bytes!.getUint8(o), bytes.getUint8(o + 1), bytes.getUint8(o + 2));
    }

    int r(Color c) => (c.r * 255).round();
    int g(Color c) => (c.g * 255).round();
    int b(Color c) => (c.b * 255).round();
    final mine = at(1.0), partner = at(2.5), together = at(4.0), plain = at(5.5), last = at(6.75);
    expect(r(mine) > 150 && g(mine) > 120 && b(mine) < 60, isTrue, reason: 'yellow: $mine');
    expect(b(partner) > r(partner) + 20 && b(partner) > 40, isTrue, reason: 'light blue: $partner');
    expect(g(together) > r(together) + 60 && g(together) > b(together), isTrue, reason: 'green: $together');
    expect(r(plain) > 150 && g(plain) < 40 && b(plain) < 40, isTrue, reason: 'theme colour: $plain');
    expect(r(last) > 150 && g(last) < 40 && b(last) < 40, isTrue, reason: 'theme colour: $last');
  });
}

const _colors = PianoRollColors(
  background: Colors.black,
  rowBlack: Colors.black,
  grid: Colors.black,
  gridOctave: Colors.black,
  label: Colors.white,
  noteUpcoming: Color(0xFFFF0000),
  noteCurrent: Color(0xFFFF0000),
  notePast: Color(0xFFFF0000),
  refCurve: Colors.white,
  playhead: Colors.orange,
  good: Colors.green,
  near: Colors.yellow,
  off: Colors.red,
  none: Colors.grey,
);
