// The sung pitch line of a recorded take, ready for the piano roll: pitches
// are moved by the scoring shift, folded to the octave of the reference note
// and coloured by distance (good <= 50 cents, near <= 100, off beyond; times
// the Resonance Field's lenience when the take was sung under it).
import 'live_trace.dart';
import 'song_data.dart';

/// [shift]: the score's chroma shift, which brings the take to the song's
/// own key (scoring compares with the original). [pitchShift]: the key the
/// take was sung in, where the roll draws the notes; the line is drawn
/// there too, so a take sung 5 keys down lies on notes drawn 5 keys down.
LiveTrace buildTakeTrace(NoteList notes, F0Curve takeF0, {double shift = 0, double pitchShift = 0, double lenience = 1}) {
  shift += pitchShift;
  final trace = LiveTrace(takeF0.length + 1);
  for (var i = 0; i < takeF0.length; i++) {
    final m = takeF0.midi[i];
    if (m.isNaN) continue;
    final refRaw = notes.pitchAt(takeF0.times[i]);
    final ref = refRaw.isNaN ? double.nan : refRaw + pitchShift;
    var display = m + shift;
    var cents = double.nan;
    var cat = PitchCategory.none;
    if (!ref.isNaN) {
      display = foldToOctaveOf(m + shift, ref);
      cents = (display - ref) * 100;
      cat = PitchCategory.of(cents, lenience: lenience);
    }
    trace.add(takeF0.times[i], m, display, cents, cat);
  }
  return trace;
}
