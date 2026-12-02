// Duet parts: the lyrics split between two singers, A and B, and lines they
// sing together ([DuetPart.both]). Each singer picks A or B and sings their
// own lines and the together lines.
//
// The split comes from Duet Arranger (https://huggingface.co/aaatmy/duet-arranger,
// see duet_arranger.dart): two small models read the lyrics and their timing
// (which lines are sung together, where the singer changes) and a search
// picks the parts so both sing about as long, turns are not too short and
// switches fall at pauses. The models are downloaded the first time a duet
// is chosen; the result is kept in the song's folder (duet_plan.json) until
// the lyrics or the model change.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;

import '../services/model_registry.dart';
import '../services/song_library.dart';
import 'duet_arranger.dart';
import 'lyrics.dart';
import 'song_data.dart';

enum DuetPart {
  a,
  b,
  both;

  /// The part shown to a singer who chose [mine]: their own or both.
  bool sungBy(DuetPart mine) => this == both || this == mine;
}

class DuetPlan {
  DuetPlan({required this.parts, this.method = ''});

  /// Per lyric line, in the order given.
  final List<DuetPart> parts;

  /// How the search found it (`dp`, `dp+adjust`, ... ; see arrangeDuet).
  final String method;

  int get length => parts.length;

  /// The lines [mine] sings (their own part and the together lines).
  List<int> linesOf(DuetPart mine) => [for (var i = 0; i < parts.length; i++) if (parts[i].sungBy(mine)) i];

  /// Seconds of singing each part gets (both counted on its own).
  Map<DuetPart, double> secondsOf(List<LyricLine> lines) {
    final m = {for (final p in DuetPart.values) p: 0.0};
    for (var i = 0; i < parts.length; i++) {
      m[parts[i]] = m[parts[i]]! + (lines[i].end - lines[i].start);
    }
    return m;
  }

  static final empty = DuetPlan(parts: const []);
}

// Spans: lines of one part closer than this are one span.
const _blockGap = 3.0; // seconds

/// Fewer sung lines than this are all sung together (too few to split).
const _minLines = 4;

/// Splits [lines] into duet parts with the Duet Arranger [models]. Lines
/// without words take the part of the line before them (or after, at the
/// start).
DuetPlan planDuet(DuetArrangerModels models, List<LyricLine> lines) {
  final sung = [for (var i = 0; i < lines.length; i++) if (lines[i].text.trim().isNotEmpty) i];
  if (sung.length < _minLines) return DuetPlan(parts: List.filled(lines.length, DuetPart.both), method: 'too few lines');
  final song = ArrangeSong([for (final i in sung) lines[i].text], [for (final i in sung) lines[i].start], [for (final i in sung) lines[i].end]);
  final res = models.arrange(song);
  final parts = List<DuetPart?>.filled(lines.length, null);
  for (var k = 0; k < sung.length; k++) {
    parts[sung[k]] = switch (res.labels[k]) { DuetLabel.a => DuetPart.a, DuetLabel.b => DuetPart.b, DuetLabel.ab => DuetPart.both };
  }
  DuetPart? last;
  for (var i = 0; i < parts.length; i++) {
    parts[i] ??= last;
    last = parts[i];
  }
  final first = parts.firstWhere((x) => x != null)!;
  return DuetPlan(parts: [for (final x in parts) x ?? first], method: res.method);
}

/// The duet parts of a song's [lines] (its shown primary lyric lines):
/// kept in the song's folder, else worked out, downloading the model first
/// when it is missing ([onDownload] gets 0..1 meanwhile). Throws when the
/// model cannot be downloaded.
Future<DuetPlan> loadDuetPlan(
  ModelStore models,
  SongFiles files,
  List<LyricLine> lines, {
  void Function(double fraction)? onDownload,
  @visibleForTesting ModelSpec spec = ModelRegistry.duetArranger,
}) async {
  if (lines.isEmpty) return DuetPlan.empty;
  final key = jsonEncode([spec.revision, for (final l in lines) [l.start, l.end, l.text]]);
  final cache = File(p.join(files.dir, 'duet_plan.json'));
  try {
    final j = jsonDecode(await cache.readAsString()) as Map<String, dynamic>;
    final parts = [for (final x in j['parts'] as List) DuetPart.values.byName(x as String)];
    if (j['key'] == key && parts.length == lines.length) return DuetPlan(parts: parts, method: j['method'] as String? ?? '');
  } catch (_) {}
  if (!await models.isInstalled(spec)) {
    onDownload?.call(0);
    await models.install(spec, onProgress: (_, _, done, total) => onDownload?.call(total > 0 ? done / total : 0));
  }
  final chorus = await File(models.pathOf(spec, 'chorus.onnx')).readAsBytes();
  final sw = await File(models.pathOf(spec, 'switch.onnx')).readAsBytes();
  final config = jsonDecode(await File(models.pathOf(spec, 'config.json')).readAsString()) as Map<String, dynamic>;
  final plan = await _planInIsolate(chorus, sw, config, lines);
  try {
    await cache.writeAsString(jsonEncode({'key': key, 'method': plan.method, 'parts': [for (final x in plan.parts) x.name]}));
  } catch (_) {}
  return plan;
}

/// [planDuet] in another isolate. A function of its own: a closure sent to
/// an isolate carries everything its function can see, and the caller's
/// (a download callback holding widgets) cannot be sent.
Future<DuetPlan> _planInIsolate(Uint8List chorus, Uint8List sw, Map<String, dynamic> config, List<LyricLine> lines) =>
    Isolate.run(() => planDuet(DuetArrangerModels.load(chorus, sw, config), lines));

/// A stretch of the song sung by one part (consecutive lines of the same
/// part joined).
class DuetSpan {
  const DuetSpan(this.start, this.end, this.part);
  final double start, end;
  final DuetPart part;
}

extension DuetPlanSpans on DuetPlan {
  /// The parts over time: consecutive lines of one part joined into a span
  /// (from the first line's start to the last one's end).
  List<DuetSpan> spans(List<LyricLine> lines) {
    final out = <DuetSpan>[];
    for (var i = 0; i < length && i < lines.length; i++) {
      final l = lines[i];
      if (out.isNotEmpty && out.last.part == parts[i] && l.start - out.last.end < _blockGap) {
        out[out.length - 1] = DuetSpan(out.last.start, l.end, parts[i]);
      } else {
        out.add(DuetSpan(l.start, l.end, parts[i]));
      }
    }
    return out;
  }
}

/// The note indices that belong to the other singer: notes lying mostly in a
/// line of the part that is not [mine] (and not both). Notes outside every
/// line are left to both.
Set<int> partnerNotes(NoteList notes, List<LyricLine> lines, DuetPlan plan, DuetPart mine) {
  final out = <int>{};
  if (mine == DuetPart.both || plan.length != lines.length) return out;
  for (var n = 0; n < notes.length; n++) {
    final on = notes.onset[n], off = notes.offset[n];
    var best = -1;
    var bestOverlap = 0.0;
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (l.start >= off) break;
      final o = math.min(off, l.end) - math.max(on, l.start);
      if (o > bestOverlap) {
        bestOverlap = o;
        best = i;
      }
    }
    if (best >= 0 && bestOverlap >= 0.5 * (off - on) && !plan.parts[best].sungBy(mine)) out.add(n);
  }
  return out;
}

/// The song's notes.json without the other singer's notes (their spans
/// excluded, like notes deleted by hand), for a take sung as [mine]: the
/// take is judged on its own part and the lines sung together.
Map<String, dynamic> duetNotesJson(Map<String, dynamic> songNotes, List<LyricLine> lines, DuetPlan plan, DuetPart mine) {
  final notes = NoteList.fromJson(songNotes);
  final drop = partnerNotes(notes, lines, plan, mine);
  final raw = (songNotes['notes'] as List? ?? const []).cast<Map>();
  bool dropped(Map m) {
    final on = (m['onset'] as num).toDouble(), off = (m['offset'] as num).toDouble();
    return drop.any((n) => notes.onset[n] == on && notes.offset[n] == off);
  }

  return {
    ...songNotes,
    'notes': [for (final m in raw) if (!dropped(m)) m],
    'excluded_spans': [
      ...(songNotes['excluded_spans'] as List? ?? const []),
      for (final n in drop) [notes.onset[n], notes.offset[n]],
    ],
    'duet': mine.name,
    // The other part's lines, where neither the reference nor the take is
    // looked at (see scoring_bridge.dart): a voice there (a friend who sang
    // the whole song, humming along, the original leaking from speakers)
    // would otherwise pull the take's alignment onto the wrong lines.
    'duet_spans': [
      for (final s in plan.spans(lines))
        if (!s.part.sungBy(mine)) [s.start, s.end],
    ],
  };
}
