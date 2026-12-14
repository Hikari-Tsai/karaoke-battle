// Everything a take's replay shows, loaded once: the replay screen plays it
// and the video export renders it, so both draw exactly the same picture.
import 'dart:convert';
import 'dart:io';

import '../../services/app_log.dart';
import '../../services/replay_mix.dart';
import '../../services/song_library.dart';
import '../../state/app_services.dart';
import '../../state/battle_view.dart';
import '../../state/duet_parts.dart';
import '../../state/live_trace.dart';
import '../../state/lyrics.dart';
import '../../state/note_edits.dart';
import '../../state/scoring_bridge.dart';
import '../../state/sing_session.dart';
import '../../state/song_data.dart';
import '../../state/take_trace.dart';
import '../../state/tuning_wand.dart';
import '../widgets/judgement_popups.dart';

class ReplayData {
  ReplayData({
    required this.notes,
    required this.refF0,
    required this.trace,
    required this.lyrics,
    required this.score,
    required this.judgements,
    required this.pitchShift,
    required this.stems,
    required this.takeSeconds,
    NoteList? shownNotes,
    this.duetSpans = const [],
    this.duetMine,
    this.battle,
    this.battleBacking,
    this.mixWav,
  }) : shownNotes = shownNotes ?? notes;

  /// The notes on the roll: in a battle shown with its opponent, theirs too.
  final NoteList shownNotes;

  /// A duet take: the parts over time and the singer's part.
  final List<DuetSpan> duetSpans;
  final DuetPart? duetMine;

  /// The battle shown with the take (null: none, or left out).
  final BattleView? battle;

  /// The backing stem with the opponent's voice on it (a duet battle).
  final String? battleBacking;

  /// What plays under the singer's voice.
  String get playBacking => battleBacking ?? stems.backing;

  /// The song's original mix, when the replay can switch to it (the backing
  /// is the accompaniment and no opponent is mixed into it).
  final String? mixWav;

  final NoteList notes;
  final F0Curve refF0;
  final LiveTrace trace;
  final Lyrics? lyrics;
  final ScoreData? score;
  final List<JudgementMark> judgements;

  /// Key the take was sung in (semitones).
  final double pitchShift;

  /// Backing and voice on the track timeline.
  final ReplayStems stems;

  /// How long the take was recorded (from the track start); null if unknown.
  final double? takeSeconds;
}

/// Loads a take for replay. [notesJsonPath] overrides the notes (an
/// imported replay carries the sharer's). A battle take is shown with its
/// opponent unless [opponent] is false.
Future<ReplayData> loadReplayData(AppServices services, Song song, TakeInfo take, {String? notesJsonPath, bool opponent = true}) async {
  final files = services.library.files(song);
  var pitchShift = 0.0;
  double? takeSeconds;
  DuetPart? mine;
  try {
    final info = jsonDecode(await File(take.infoJson).readAsString()) as Map<String, dynamic>;
    pitchShift = (info['pitch_shift'] as num?)?.toDouble() ?? 0;
    takeSeconds = (info['duration'] as num?)?.toDouble();
    mine = DuetPart.values.where((x) => x != DuetPart.both && x.name == info['duet']).firstOrNull;
  } catch (_) {}
  // Replays always play the accompaniment, whatever was heard while singing
  // (the take keeps that in `track_timeline` for a later, faithful replay).
  final backing = await File(files.backingWav).exists() ? files.backingWav : files.mixWav;
  final offset = await SingSession.takeTimeOffset(take);

  final notesPath = notesJsonPath ?? await take.notesFor(files.notesJson);
  final notes = await NoteList.load(notesPath);
  final refF0 = await F0Curve.load(files.refF0Json, confidenceThreshold: 0.5);
  try {
    final nj = jsonDecode(await File(notesPath).readAsString()) as Map<String, dynamic>;
    maskCurve(refF0, excludedSpansFromJson(nj));
  } catch (_) {}
  final score = await ScoringBridge.load(take.scoreJson);
  final takeF0 = await F0Curve.load(take.f0Json, confidenceThreshold: 0.4, timeOffset: offset);
  // Under the Resonance Field the colours and pop-ups judge as wide as the
  // score did (as the live ones did while singing).
  final lenience = lenienceOfScore(score?.raw);
  final trace = buildTakeTrace(notes, takeF0, shift: (score?.shift ?? 0).toDouble(), pitchShift: pitchShift, lenience: lenience);
  Lyrics? lyrics;
  try {
    final lf = File(files.lyricsJson);
    if (await lf.exists()) {
      final l = Lyrics.fromJson(jsonDecode(await lf.readAsString()) as Map<String, dynamic>);
      if (!l.isEmpty) lyrics = l;
    }
  } catch (_) {}
  // Judgement pop-ups at the notes' onsets: the onset's rhythm judgement
  // combined with the note's pitch (see JudgementMark.forNote).
  final judgements = <JudgementMark>[];
  final rj = score?.raw['rhythm'];
  if (rj is Map) {
    final errors = <int, double>{};
    final cents = <int, double>{};
    final nm = score?.raw['note_metrics'];
    if (nm is Map) {
      for (final e in (nm['per_note'] as List? ?? const [])) {
        if (e is! Map || e['index'] is! num) continue;
        final i = (e['index'] as num).toInt();
        if (e['onset_error_ms'] is num) errors[i] = (e['onset_error_ms'] as num).toDouble();
        if (e['cents_deviation'] is num) cents[i] = (e['cents_deviation'] as num).toDouble();
      }
    }
    for (final n in (rj['notes'] as List? ?? const [])) {
      final i = (n['index'] as num).toInt();
      if (i < 0 || i >= notes.length) continue;
      judgements.add(JudgementMark.forNote(
        time: notes.onset[i],
        midi: notes.pitch[i] + pitchShift,
        timing: n['onset'] as String,
        onsetErrorMs: errors[i],
        cents: cents[i] == null ? null : cents[i]! / lenience,
      ));
    }
    judgements.sort((a, b) => a.time.compareTo(b.time));
  }

  final stems = await ensureReplayStems(
    services.sidecars,
    takeDir: take.dir,
    voiceWav: take.wav,
    backingWav: backing,
    offsetSeconds: offset,
    pitchShift: pitchShift,
  );
  // A battle: the opponent's line, notes and (in a duet) voice.
  BattleView? battle;
  if (opponent) {
    try {
      battle = await BattleView.load(services, song, take);
    } catch (e, st) {
      AppLog.warn('replay battle: $e\n$st');
    }
  }
  var spans = battle?.spans ?? const <DuetSpan>[];
  var duetMine = battle?.mine ?? mine;
  // A duet take of the user's own without its opponent: the parts still show.
  if (spans.isEmpty && mine != null && notesJsonPath == null) {
    try {
      final lines = (await services.pipeline.loadLyrics(song)).primaryTrack?.shownLines ?? const <LyricLine>[];
      if (lines.isNotEmpty) spans = (await loadDuetPlan(services.models, files, lines)).spans(lines);
    } catch (_) {}
  }
  if (spans.isEmpty) duetMine = null;
  String? battleBacking;
  final b = battle;
  if (b != null && b.isDuet && b.voiceWav != null) {
    try {
      battleBacking = await ensureBattleReplayBacking(
        services.sidecars,
        takeDir: take.dir,
        backingStem: stems.backing,
        voiceWav: b.voiceWav!,
        offsetSeconds: b.voiceOffset,
        shift: pitchShift - b.pitchShift,
        keep: b.theirSpans,
      );
    } catch (_) {}
  }
  return ReplayData(
    shownNotes: b != null && b.notes.length > 0 ? mergeBattleNotes(notes, b.notes) : null,
    duetSpans: spans,
    duetMine: duetMine,
    battle: battle,
    battleBacking: battleBacking,
    notes: notes,
    refF0: refF0,
    trace: trace,
    lyrics: lyrics,
    score: score,
    judgements: judgements,
    pitchShift: pitchShift,
    stems: stems,
    takeSeconds: takeSeconds,
    mixWav: battleBacking == null && backing != files.mixWav && await File(files.mixWav).exists() ? files.mixWav : null,
  );
}
