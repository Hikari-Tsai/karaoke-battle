// The other side of a battle take, as its replay and video show it: who the
// opponent was and their score, their sung line where they sang, their notes,
// the parts over time and, in a duet, their recorded voice.
//
// It comes from one of two places:
//  - the user's own battle take: battle.json in the take's folder names the
//    opponent's imported replay, whose take is loaded (on the part they sang);
//  - a shared replay that carried its opponent along (the sharer ticked
//    "include the opponent" and the opponent had agreed to that): the
//    replay's opponent/ folder, written on import.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../services/song_library.dart';
import 'app_services.dart';
import 'duet_parts.dart';
import 'live_trace.dart';
import 'lyrics.dart';
import 'shadow_battle.dart';
import 'sing_session.dart';
import 'song_data.dart';

class BattleView {
  const BattleView({
    required this.player,
    required this.total,
    required this.rank,
    required this.notes,
    required this.trace,
    required this.pitchShift,
    this.part,
    this.mine,
    this.spans = const [],
    this.voiceWav,
    this.voiceOffset = 0,
    this.shareConsent = false,
  });

  final String player;

  /// Their score in the battle (on their part in a duet).
  final double total;
  final String rank;

  /// The part they sang (null: the whole song) and the singer's.
  final DuetPart? part;
  final DuetPart? mine;

  /// Their notes (their part and the lines sung together) and their sung line.
  final NoteList notes;
  final LiveTrace trace;

  /// The key they sang in (semitones).
  final double pitchShift;

  /// The parts over time; empty for a whole-song battle.
  final List<DuetSpan> spans;

  /// Their recorded voice (a duet only) and where it starts on the track.
  final String? voiceWav;
  final double voiceOffset;

  /// The opponent agreed that the take sung against them may be shared with
  /// their part (accepted the challenge with the sharing notice).
  final bool shareConsent;

  bool get isDuet => part != null && spans.isNotEmpty;

  /// Where they sing: their part and the lines sung together.
  List<(double, double)> get theirSpans => [
        for (final s in spans)
          if (part != null && s.part.sungBy(part!)) (s.start, s.end),
      ];

  static String dirIn(String takeDir) => p.join(takeDir, 'opponent');

  /// The battle [take] of [song] was sung in, or null (not a battle, or the
  /// opponent's replay is gone).
  static Future<BattleView?> load(AppServices services, Song song, TakeInfo take) async {
    final embedded = await fromFolder(dirIn(take.dir));
    if (embedded != null) return embedded;
    final record = await BattleRecord.load(take.dir);
    if (record == null) return null;
    final r = services.replays.items.where((x) => x.id == record.replayId).firstOrNull;
    if (r == null) return null;
    final files = services.library.files(song);
    final part = record.part;
    BattleOpponent o;
    var spans = const <DuetSpan>[];
    final lines = part == null ? const <LyricLine>[] : (await services.pipeline.loadLyrics(song)).primaryTrack?.shownLines ?? const <LyricLine>[];
    if (part != null && lines.isNotEmpty) {
      final plan = await loadDuetPlan(services.models, files, lines);
      o = await BattleOpponent.loadPart(r, files: files, plan: plan, lines: lines, part: part, calibratedTiming: services.settings.latencySeconds != null);
      spans = plan.spans(lines);
    } else {
      o = await BattleOpponent.load(r);
    }
    final voice = spans.isNotEmpty && await File(r.take.wav).exists() ? r.take.wav : null;
    return BattleView(
      player: record.player.isNotEmpty ? record.player : r.player,
      total: record.total,
      rank: record.rank,
      part: spans.isEmpty ? null : part,
      mine: spans.isEmpty || part == null ? null : (part == DuetPart.a ? DuetPart.b : DuetPart.a),
      notes: o.notes,
      trace: o.trace,
      pitchShift: o.pitchShift,
      spans: spans,
      voiceWav: voice,
      voiceOffset: voice == null ? 0 : await SingSession.takeTimeOffset(r.take),
      shareConsent: r.shareConsent,
    );
  }

  /// Whether [take] was sung in a battle and, if so, whether its opponent may
  /// be shared with it and their name, without loading the battle itself.
  static Future<({String player, bool consent})?> sharing(AppServices services, TakeInfo take) async {
    final record = await BattleRecord.load(take.dir);
    if (record == null) return null;
    final r = services.replays.items.where((x) => x.id == record.replayId).firstOrNull;
    return (player: record.player.isNotEmpty ? record.player : (r?.player ?? ''), consent: r != null && r.shareConsent);
  }

  // ------------------------------------------------------------ sharing

  /// What travels in a shared replay (its `opponent` field), without the
  /// voice: that goes as its own MP3, already on the track timeline.
  Map<String, dynamic> toShareJson() => {
        'player': player,
        'total': total,
        'rank': rank,
        'part': ?part?.name,
        'mine': ?mine?.name,
        'pitch_shift': pitchShift,
        'spans': [for (final s in spans) [_r3(s.start), _r3(s.end), s.part.name]],
        'notes': [for (var i = 0; i < notes.length; i++) {'onset': notes.onset[i], 'offset': notes.offset[i], 'pitch': notes.pitch[i]}],
        'trace': traceToJson(trace),
      };

  /// Writes a shared opponent ([json] as checked by ReplayFile) into [dir];
  /// [voiceWav] is their voice on the track timeline, when it came along.
  static Future<void> writeFolder(String dir, Map<String, dynamic> json, {bool hasVoice = false}) async {
    await Directory(dir).create(recursive: true);
    await File(p.join(dir, 'opponent.json')).writeAsString(jsonEncode({...json, 'voice': hasVoice}));
  }

  static Future<BattleView?> fromFolder(String dir) async {
    try {
      final f = File(p.join(dir, 'opponent.json'));
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final notes = j['notes'] as List;
      final part = _part(j['part']);
      final spans = [
        for (final s in (j['spans'] as List? ?? const []))
          if (s is List && s.length == 3 && _part(s[2], both: true) != null) DuetSpan((s[0] as num).toDouble(), (s[1] as num).toDouble(), _part(s[2], both: true)!),
      ];
      final voice = p.join(dir, 'voice.wav');
      final hasVoice = j['voice'] == true && await File(voice).exists();
      return BattleView(
        player: j['player'] as String? ?? '',
        total: (j['total'] as num).toDouble(),
        rank: j['rank'] as String? ?? '',
        part: spans.isEmpty ? null : part,
        mine: spans.isEmpty ? null : _part(j['mine']),
        notes: NoteList(
          Float64List.fromList([for (final n in notes) ((n as Map)['onset'] as num).toDouble()]),
          Float64List.fromList([for (final n in notes) ((n as Map)['offset'] as num).toDouble()]),
          Float64List.fromList([for (final n in notes) ((n as Map)['pitch'] as num).toDouble()]),
        ),
        trace: traceFromJson(j['trace'] as Map<String, dynamic>),
        pitchShift: (j['pitch_shift'] as num?)?.toDouble() ?? 0,
        spans: spans,
        voiceWav: hasVoice ? voice : null,
      );
    } catch (_) {
      return null;
    }
  }

  static DuetPart? _part(Object? v, {bool both = false}) => DuetPart.values.where((x) => (both || x != DuetPart.both) && x.name == v).firstOrNull;

  static double _r3(double v) => (v * 1000).roundToDouble() / 1000;

  static Map<String, dynamic> traceToJson(LiveTrace t) => {
        't': [for (var i = 0; i < t.length; i++) _r3(t.timeAt(i))],
        'm': [for (var i = 0; i < t.length; i++) (t.midiAt(i) * 100).roundToDouble() / 100],
        'd': [for (var i = 0; i < t.length; i++) (t.displayAt(i) * 100).roundToDouble() / 100],
        'c': [for (var i = 0; i < t.length; i++) (t.centsAt(i) * 10).roundToDouble() / 10],
        'k': [for (var i = 0; i < t.length; i++) t.categoryAt(i)],
      };

  static LiveTrace traceFromJson(Map<String, dynamic> j) {
    final t = j['t'] as List, m = j['m'] as List, d = j['d'] as List, c = j['c'] as List, k = j['k'] as List;
    final out = LiveTrace(t.length + 1);
    for (var i = 0; i < t.length; i++) {
      out.add((t[i] as num).toDouble(), (m[i] as num).toDouble(), (d[i] as num).toDouble(), (c[i] as num).toDouble(), (k[i] as num).toInt());
    }
    return out;
  }
}

/// The singer's notes and the opponent's together, for the roll: the lines
/// sung together appear once.
NoteList mergeBattleNotes(NoteList mine, NoteList theirs) {
  final seen = {for (var i = 0; i < mine.length; i++) '${mine.onset[i].toStringAsFixed(3)}/${mine.pitch[i]}'};
  final all = <(double, double, double)>[
    for (var i = 0; i < mine.length; i++) (mine.onset[i], mine.offset[i], mine.pitch[i]),
    for (var i = 0; i < theirs.length; i++)
      if (!seen.contains('${theirs.onset[i].toStringAsFixed(3)}/${theirs.pitch[i]}')) (theirs.onset[i], theirs.offset[i], theirs.pitch[i]),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return NoteList(
    Float64List.fromList([for (final n in all) n.$1]),
    Float64List.fromList([for (final n in all) n.$2]),
    Float64List.fromList([for (final n in all) n.$3]),
  );
}

/// The part of each of [lines] from [spans] (the span around the line's
/// middle; lines between spans get the nearest one), for the lyrics' colours.
List<DuetPart>? partsOfLines(List<LyricLine> lines, List<DuetSpan> spans) {
  if (spans.isEmpty || lines.isEmpty) return null;
  return [
    for (final l in lines)
      () {
        final mid = (l.start + l.end) / 2;
        DuetSpan best = spans.first;
        var gap = double.infinity;
        for (final s in spans) {
          final g = mid < s.start ? s.start - mid : (mid > s.end ? mid - s.end : 0.0);
          if (g < gap) {
            gap = g;
            best = s;
          }
        }
        return best.part;
      }(),
  ];
}
