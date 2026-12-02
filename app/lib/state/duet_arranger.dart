// Duet Arranger (https://huggingface.co/aaatmy/duet-arranger): splits a
// song's lyric lines between two singers, A, B and both together (AB).
// A port of the model's python/arrange.py; the same input gives the same
// parts.
//
//  * The chorus model scores each line for "both sing here", the switch
//    model each line break for "the singer changes here". Both read only
//    the lyrics and their timing (features() and boundaryFeatures()).
//  * An exact dynamic-programming search over runs of lines picks the parts:
//    solo turns long enough, switches at pauses and section ends rather than
//    mid-phrase, the chorus sung together.
//  * Two weights are tuned per song so A and B sing about as many seconds
//    (AB counts for both) and the chorus share stays in range; a song that
//    still fails a check is searched again with stronger costs, shorter
//    minimum turns, a plain template and last a rebalancing pass.
import 'dart:math' as math;
import 'dart:typed_data';

import 'tree_ensemble.dart';

enum DuetLabel { a, b, ab }

/// The search's rules and settings (arrange.py `Rules`).
class ArrangeRules {
  const ArrangeRules({
    this.minSoloS = 6.0,
    this.minAbS = 4.0,
    this.maxSoloS = 24.0,
    this.maxSpanLines = 32,
    this.balanceTol = 0.05,
    this.abLo = 0.15,
    this.abHi = 0.40,
    this.halfTol = 0.35,
    this.switchCost = 1.0,
    this.sectionBonus = 0.8,
    this.pauseBonus = 1.5,
    this.tightCost = 2.5,
    this.sameSoloCost = 0.3,
    this.shortCost = 8.0,
    this.longCost = 0.5,
    this.lamRange = 2.0,
    this.lamIters = 14,
    this.muRange = 3.0,
    this.muIters = 7,
    this.halfWeight = 0.3,
    this.maxAttempts = 4,
    this.splitHalves = false,
    this.switchWeight = 1.0,
    this.switchBaseRate = 0.25,
    this.consistencyWeight = 0.5,
  });

  final double minSoloS, minAbS, maxSoloS;
  final int maxSpanLines;
  final double balanceTol, abLo, abHi, halfTol;
  final double switchCost, sectionBonus, pauseBonus, tightCost, sameSoloCost, shortCost, longCost;
  final double lamRange;
  final int lamIters;
  final double muRange;
  final int muIters;
  final double halfWeight;
  final int maxAttempts;
  final bool splitHalves;
  final double switchWeight, switchBaseRate, consistencyWeight;

  ArrangeRules copyWith({
    double? minSoloS,
    double? minAbS,
    double? maxSoloS,
    double? shortCost,
    double? longCost,
    double? lamRange,
    int? lamIters,
    double? muRange,
    int? muIters,
    double? halfWeight,
    bool? splitHalves,
    double? switchBaseRate,
  }) =>
      ArrangeRules(
        minSoloS: minSoloS ?? this.minSoloS,
        minAbS: minAbS ?? this.minAbS,
        maxSoloS: maxSoloS ?? this.maxSoloS,
        maxSpanLines: maxSpanLines,
        balanceTol: balanceTol,
        abLo: abLo,
        abHi: abHi,
        halfTol: halfTol,
        switchCost: switchCost,
        sectionBonus: sectionBonus,
        pauseBonus: pauseBonus,
        tightCost: tightCost,
        sameSoloCost: sameSoloCost,
        shortCost: shortCost ?? this.shortCost,
        longCost: longCost ?? this.longCost,
        lamRange: lamRange ?? this.lamRange,
        lamIters: lamIters ?? this.lamIters,
        muRange: muRange ?? this.muRange,
        muIters: muIters ?? this.muIters,
        halfWeight: halfWeight ?? this.halfWeight,
        maxAttempts: maxAttempts,
        splitHalves: splitHalves ?? this.splitHalves,
        switchWeight: switchWeight,
        switchBaseRate: switchBaseRate ?? this.switchBaseRate,
        consistencyWeight: consistencyWeight,
      );

  /// In a short song one solo turn can cover half of it: shorter turns
  /// (about a sixth of the song) make the singers alternate.
  ArrangeRules _shortTurns(double tot) => copyWith(maxSoloS: math.min(maxSoloS, math.max(1.5 * minSoloS, tot / 6)));

  /// What to strengthen when a check fails (only costs and search ranges).
  ArrangeRules escalate(String problem, double tot) => switch (problem) {
        'balance' => copyWith(lamRange: lamRange * 4, lamIters: lamIters + 6, splitHalves: true)._shortTurns(tot),
        'ab_share' => copyWith(muRange: muRange * 3, muIters: muIters + 4),
        'short_solo' => copyWith(shortCost: shortCost * 3),
        'long_solo' => copyWith(longCost: longCost * 3),
        'half_balance' => copyWith(halfWeight: halfWeight * 3, splitHalves: true)._shortTurns(tot),
        _ => this,
      };

  /// Shorter minimum turns, when stronger costs are not enough.
  ArrangeRules relax() => copyWith(minSoloS: math.max(3, minSoloS * 0.67), minAbS: math.max(2, minAbS * 0.67));
}

/// One song prepared for the arranger: its lines, timing and the switch
/// model's output.
class ArrangeSong {
  ArrangeSong._(this.texts, this.starts, this.ends, this.dur, this.gap, this.sections, this.ja);

  /// [starts] / [ends] in seconds, one per line.
  factory ArrangeSong(List<String> texts, List<double> starts, List<double> ends) {
    final n = texts.length;
    final dur = Float64List.fromList([for (var i = 0; i < n; i++) math.max(0.3, ends[i] - starts[i])]);
    final gap = Float64List.fromList([0.0, for (var i = 1; i < n; i++) starts[i] - ends[i - 1]]);
    return ArrangeSong._(texts, starts, ends, dur, gap, _pauseSections(starts, ends), _langJa(texts));
  }

  final List<String> texts;
  final List<double> starts, ends;
  final Float64List dur, gap;
  final List<int> sections;
  final bool ja;

  /// P(the singer changes at line i); 0 for the first line. Null: rules only.
  Float64List? pSwitch;

  int get length => texts.length;

  late final List<List<int>> _chars = [for (final t in texts) t.runes.toList()];
  late final List<List<double>> sim = _simMatrix(texts);
  late final (List<double>, List<double>) _stripes = _stripesOf(sim);
  late final List<(int, int, int)> repeatPairs = _repeatPairs(sim);
}

// ------------------------------------------------------------------ features
const arrangeFeatures = [
  'rel_pos', 'rel_time', 'sec_rel', 'pos_in_sec', 'sec_len', 'sec_first', 'sec_last', 'char_len', //
  'max_sim', 'n_near', 'n_exact', 'stripe', 'stripe_count', 'sec_rep_frac', 'nb_stripe',
  'occ_rank', 'is_last_occ', 'log_dur', 'gap_prev', 'gap_next', 'same_start', 'has_time', 'ja',
];
const _boundaryFeatures = [
  'sim_prev', 'rep_change', 'gap', 'gap_rel', 'gap_rank', 'overlap', 'sec_change', 't_in_sec', 'pos_in_sec', //
  'pos_mod2', 'pos_mod4', 'len_ratio', 'dur_prev', 'dur_next', 'end_particle', 'end_question', 'start_conj',
  'first_prev', 'first_next', 'second_prev', 'second_next', 'rhyme_prev2', 'same_end_char', 'lines_left_sec',
];
final arrangeSwitchFeatures = [for (final f in arrangeFeatures) 'prev_$f', for (final f in arrangeFeatures) 'next_$f', ..._boundaryFeatures];

final _kana = RegExp('[぀-ヿ]');
final _strip = RegExp('[\\s,.!?，。！？、…~～\'"「」]');
final _endZh = RegExp(r'[了吧呢嗎吗啊呀喔哦啦嘛耶唷哟呐嗯]$');
final _endJa = RegExp(r'[よねのかわさぞぜなや]$');
final _question = RegExp(r'[?？]$');
final _startConj = RegExp(r'^(但|可是|而|因為|因为|所以|就|卻|却|還|还|也|如果|只是|然後|然后|不過|不过|于是|於是|でも|だけど|だから|そして)');
final _first = RegExp(r'我|僕|俺|私|あたし|うち');
final _second = RegExp(r'你|妳|君|あなた|お前');

bool _langJa(List<String> texts) => texts.where((t) => _kana.hasMatch(t)).length > 0.3 * math.max(1, texts.length);

double _median(List<double> v) {
  final s = [...v]..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

/// Sections split at long pauses.
List<int> _pauseSections(List<double> starts, List<double> ends) {
  final gaps = [for (var i = 1; i < starts.length; i++) math.max(0.0, starts[i] - ends[i - 1])];
  final pos = gaps.where((g) => g > 0).toList();
  final cut = pos.isEmpty ? 2.5 : math.max(2.5, 2 * _median(pos));
  var sec = 0;
  final out = [0];
  for (final g in gaps) {
    if (g >= cut) sec++;
    out.add(sec);
  }
  return out;
}

Set<String> _bigrams(String text) {
  final t = text.toLowerCase().replaceAll(_strip, '').runes.toList();
  final out = <String>{for (var i = 0; i + 1 < t.length; i++) String.fromCharCodes([t[i], t[i + 1]])};
  return out.isEmpty ? {String.fromCharCodes(t)} : out;
}

List<List<double>> _simMatrix(List<String> texts) {
  final g = [for (final t in texts) _bigrams(t)];
  final n = g.length;
  final s = [for (var i = 0; i < n; i++) List<double>.filled(n, 0)];
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final inter = g[i].intersection(g[j]).length;
      final u = g[i].length + g[j].length - inter;
      s[i][j] = s[j][i] = u > 0 ? inter / u : 0.0;
    }
  }
  return s;
}

/// Per line: the longest repeated block through it (the same lines in the
/// same order elsewhere) and how many times it repeats.
(List<double>, List<double>) _stripesOf(List<List<double>> s, [double thr = 0.6]) {
  final n = s.length;
  final best = List<double>.filled(n, 0), count = List<double>.filled(n, 0);
  for (var off = 1; off < n; off++) {
    var run = <int>[];
    for (var i = 0; i < n - off; i++) {
      final hit = s[i][i + off] > thr;
      if (hit) run.add(i);
      if (run.isNotEmpty && (!hit || i == n - off - 1)) {
        final l = run.length;
        for (final k in run) {
          for (final a in [k, k + off]) {
            best[a] = math.max(best[a], l.toDouble());
            if (l >= 2) count[a] += 1;
          }
        }
        run = [];
      }
    }
  }
  return (best, count);
}

/// (i, j, L): lines i..i+L-1 come back as j..j+L-1 (L >= 2), longest first.
List<(int, int, int)> _repeatPairs(List<List<double>> s, [double thr = 0.6, int maxPairs = 40]) {
  final n = s.length;
  final out = <(int, int, int)>[];
  for (var off = 1; off < n; off++) {
    var run = <int>[];
    for (var i = 0; i < n - off; i++) {
      final hit = s[i][i + off] > thr;
      if (hit) run.add(i);
      if (run.isNotEmpty && (!hit || i == n - off - 1)) {
        if (run.length >= 2) out.add((run.first, run.first + off, run.length));
        run = [];
      }
    }
  }
  out.sort((a, b) => a.$3 != b.$3 ? b.$3.compareTo(a.$3) : (a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2)));
  return out.length > maxPairs ? out.sublist(0, maxPairs) : out;
}

double _log1pClamp(double g) => math.log(1 + math.min(math.max(g, 0), 30));

/// The chorus model's input: [arrangeFeatures] per line, row-major.
Float32List arrangeLineFeatures(ArrangeSong song) {
  final n = song.length, f = arrangeFeatures.length;
  final s = song.sim;
  final (st, sc) = song._stripes;
  final secs = song.sections;
  final x = Float32List(n * f);
  final tCum = [0.0];
  for (final d in song.dur) {
    tCum.add(tCum.last + d);
  }
  final nsec = n == 0 ? 1 : secs.reduce(math.max) + 1;
  for (var i = 0; i < n; i++) {
    final idx = [for (var k = 0; k < n; k++) if (secs[k] == secs[i]) k];
    final j = idx.indexOf(i);
    final sims = [for (var k = 0; k < n; k++) if (s[i][k] > 0.6) k];
    final occ = [...sims, i]..sort();
    final rank = occ.indexOf(i);
    final gp = i > 0 && !song.gap[i].isNaN ? song.gap[i] : 3.0;
    final gn = i < n - 1 && !song.gap[i + 1].isNaN ? song.gap[i + 1] : 3.0;
    final nbFrom = math.max(0, i - 2), nbTo = math.min(n, i + 3);
    var nb = 0.0;
    for (var k = nbFrom; k < nbTo; k++) {
      nb += st[k];
    }
    nb /= nbTo - nbFrom;
    final rep = idx.where((k) => st[k] >= 2).length / idx.length;
    final row = [
      i / math.max(1, n - 1),
      tCum[i] / math.max(1e-6, tCum.last),
      secs[i] / math.max(1, nsec - 1),
      j / math.max(1, idx.length - 1),
      idx.length / 10,
      j == 0 ? 1.0 : 0.0,
      j == idx.length - 1 ? 1.0 : 0.0,
      song._chars[i].length / 20,
      n > 1 ? s[i].reduce(math.max) : 0.0,
      sims.length.toDouble(),
      (song.texts.where((u) => u == song.texts[i]).length - 1).toDouble(),
      st[i],
      sc[i],
      rep,
      nb,
      rank / math.max(1, occ.length - 1),
      occ.length > 1 && rank == occ.length - 1 ? 1.0 : 0.0,
      math.log(song.dur[i]),
      _log1pClamp(gp),
      _log1pClamp(gn),
      i > 0 && (song.starts[i] - song.starts[i - 1]).abs() < 0.05 ? 1.0 : 0.0,
      1.0, // has_time
      song.ja ? 1.0 : 0.0,
    ];
    for (var k = 0; k < f; k++) {
      x[i * f + k] = row[k];
    }
  }
  return x;
}

/// The switch model's input: row k is the break between lines k and k+1.
Float32List arrangeBoundaryFeatures(ArrangeSong song, Float32List lineX) {
  final n = song.length, f = arrangeFeatures.length, w = arrangeSwitchFeatures.length;
  final s = song.sim;
  final (st, _) = song._stripes;
  final secs = song.sections;
  final gap = song.gap;
  final posGaps = [for (var i = 1; i < n; i++) if (!gap[i].isNaN && gap[i] > 0) gap[i]];
  final med = posGaps.isEmpty ? double.nan : _median(posGaps);
  final valid = [for (var i = 1; i < n; i++) if (!gap[i].isNaN) gap[i]];
  final out = Float32List(math.max(0, n - 1) * w);
  var secStart = 0.0, t = 0.0;
  for (var i = 1; i < n; i++) {
    final a = song.texts[i - 1], b = song.texts[i];
    final ca = song._chars[i - 1], cb = song._chars[i];
    t += song.dur[i - 1];
    if (secs[i] != secs[i - 1]) secStart = t;
    final idx = [for (var k = 0; k < n; k++) if (secs[k] == secs[i]) k];
    final j = idx.indexOf(i);
    final g = gap[i];
    final has = !g.isNaN;
    final ea = ca.isEmpty ? null : ca.last, eb = cb.isEmpty ? null : cb.last;
    final e2 = i >= 2 && song._chars[i - 2].isNotEmpty ? song._chars[i - 2].last : null;
    final tail = <double>[
      s[i - 1][i],
      (st[i] >= 2 ? 1.0 : 0.0) - (st[i - 1] >= 2 ? 1.0 : 0.0),
      has ? math.min(math.max(g, -2.0), 10.0) : double.nan,
      has && !med.isNaN && med > 0 ? g / med : double.nan,
      has && valid.isNotEmpty ? valid.where((v) => v <= g).length / valid.length : double.nan,
      has && g < 0 ? 1.0 : 0.0,
      secs[i] != secs[i - 1] ? 1.0 : 0.0,
      t - secStart,
      j.toDouble(),
      (j % 2).toDouble(),
      (j % 4).toDouble(),
      cb.length / math.max(1, ca.length),
      math.log(song.dur[i - 1]),
      math.log(song.dur[i]),
      _endZh.hasMatch(a) || _endJa.hasMatch(a) ? 1.0 : 0.0,
      _question.hasMatch(a) ? 1.0 : 0.0,
      _startConj.hasMatch(b) ? 1.0 : 0.0,
      _first.hasMatch(a) ? 1.0 : 0.0,
      _first.hasMatch(b) ? 1.0 : 0.0,
      _second.hasMatch(a) ? 1.0 : 0.0,
      _second.hasMatch(b) ? 1.0 : 0.0,
      ea != null && ea == e2 ? 1.0 : 0.0,
      ea != null && ea == eb ? 1.0 : 0.0,
      (idx.length - j).toDouble(),
    ];
    final o = (i - 1) * w;
    for (var k = 0; k < f; k++) {
      out[o + k] = lineX[(i - 1) * f + k];
      out[o + f + k] = lineX[i * f + k];
    }
    for (var k = 0; k < tail.length; k++) {
      out[o + 2 * f + k] = tail[k];
    }
  }
  return out;
}

// ------------------------------------------------------------------ search
const _labels = [DuetLabel.a, DuetLabel.b, DuetLabel.ab];
const _swap = {DuetLabel.a: DuetLabel.b, DuetLabel.b: DuetLabel.a, DuetLabel.ab: DuetLabel.ab};

/// Cost of a switch at line i: rules for sections and pauses, moved by the
/// switch model.
Float64List _switchCosts(ArrangeSong song, ArrangeRules r) {
  final n = song.length;
  final c = Float64List(n)..fillRange(0, n, r.switchCost);
  for (var i = 1; i < n; i++) {
    if (song.sections[i] != song.sections[i - 1]) c[i] -= r.sectionBonus;
    final g = song.gap[i];
    if (!g.isNaN) {
      if (g >= 1.0) {
        c[i] -= r.pauseBonus;
      } else if (g < 0.15) {
        c[i] += r.tightCost;
      }
    }
  }
  final p = song.pSwitch;
  if (p != null && r.switchWeight != 0) {
    final base = math.log(r.switchBaseRate / (1 - r.switchBaseRate));
    for (var i = 1; i < n; i++) {
      final q = math.min(math.max(p[i], 1e-3), 1 - 1e-3);
      c[i] -= r.switchWeight * (math.log(q / (1 - q)) - base);
    }
  }
  return c;
}

/// One A/B weight, or one per half of the song (the second half from [mid]).
class _Lam {
  const _Lam.one(this.first) : second = first, mid = -1;
  const _Lam.halves(this.first, this.second, this.mid);
  final double first, second;
  final int mid;
}

/// Exact DP over runs. State: (end line, label of the last run, last solo
/// singer).
List<DuetLabel> _solve(ArrangeSong song, Float64List pAb, ArrangeRules r, _Lam lam, double mu) {
  final n = pAb.length;
  final dur = song.dur;
  final cd = Float64List(n + 1), lc = Float64List(n + 1), eAb = Float64List(n + 1), eSo = Float64List(n + 1);
  const eps = 1e-3;
  for (var k = 0; k < n; k++) {
    cd[k + 1] = cd[k] + dur[k];
    lc[k + 1] = lc[k] + (lam.mid < 0 ? 0 : (k < lam.mid ? lam.first : lam.second) * dur[k]);
    eAb[k + 1] = eAb[k] - math.log(math.min(math.max(pAb[k], eps), 1));
    eSo[k + 1] = eSo[k] - math.log(math.min(math.max(1 - pAb[k], eps), 1));
  }
  final sw = _switchCosts(song, r);
  // best[j]: (label, last solo) -> (cost, from line, previous label, previous last solo)
  final best = List.generate(n + 1, (_) => <(DuetLabel?, DuetLabel?), (double, int, DuetLabel?, DuetLabel?)>{});
  best[0][(null, null)] = (0.0, -1, null, null);
  for (var j = 1; j <= n; j++) {
    final bj = best[j];
    for (var i = math.max(0, j - r.maxSpanLines); i < j; i++) {
      final bi = best[i];
      if (bi.isEmpty) continue;
      final secs = cd[j] - cd[i];
      for (final y in _labels) {
        double c;
        if (y == DuetLabel.ab) {
          c = eAb[j] - eAb[i] + mu * secs;
          if (secs < r.minAbS && !(i == 0 || j == n)) c += r.shortCost;
        } else {
          final w = lam.mid >= 0 ? lc[j] - lc[i] : lam.first * secs;
          c = eSo[j] - eSo[i] + (y == DuetLabel.a ? w : -w);
          if (secs < r.minSoloS) c += r.shortCost + (r.minSoloS - secs);
          if (secs > r.maxSoloS) c += r.longCost * (secs - r.maxSoloS);
        }
        for (final e in bi.entries) {
          final (py, pl) = e.key;
          if (py == y) continue;
          var cc = e.value.$1 + c + (i > 0 ? sw[i] : 0.0);
          var nl = pl;
          if (y != DuetLabel.ab) {
            if (pl == y && py == DuetLabel.ab) cc += r.sameSoloCost;
            nl = y;
          }
          final key = (y, nl);
          final prev = bj[key];
          if (prev == null || cc < prev.$1) bj[key] = (cc, i, py, pl);
        }
      }
    }
  }
  var key = best[n].keys.first;
  for (final k in best[n].keys) {
    if (best[n][k]!.$1 < best[n][key]!.$1) key = k;
  }
  final labels = List<DuetLabel>.filled(n, DuetLabel.a);
  var j = n;
  while (j > 0) {
    final (_, i, py, pl) = best[j][key]!;
    labels.fillRange(i, j, key.$1!);
    j = i;
    key = (py, pl);
  }
  return labels;
}

(double, double, double) _seconds(List<DuetLabel> labels, Float64List dur, [int from = 0, int? to]) {
  var a = 0.0, b = 0.0, ab = 0.0;
  for (var i = from; i < (to ?? labels.length); i++) {
    final l = labels[i];
    if (l != DuetLabel.b) a += dur[i];
    if (l != DuetLabel.a) b += dur[i];
    if (l == DuetLabel.ab) ab += dur[i];
  }
  return (a, b, ab);
}

/// First line of the second half (by sung seconds).
int _halfMid(Float64List dur) {
  final total = dur.fold(0.0, (a, b) => a + b);
  var c = 0.0;
  for (var k = 0; k < dur.length; k++) {
    c += dur[k];
    if (c >= total / 2) return k;
  }
  return dur.length;
}

class _Stats {
  _Stats(this.balance, this.abShare, this.shortSolo, this.maxSolo, this.halfBalance, this.consistency, this.problems);
  final double balance, abShare;
  final int shortSolo;
  final double maxSolo, halfBalance, consistency;
  final List<String> problems;
}

double _inconsistency(ArrangeSong song, List<DuetLabel> labels) {
  var tot = 0, bad = 0;
  for (final (i, j, l) in song.repeatPairs) {
    var same = 0, swap = 0;
    for (var k = 0; k < l; k++) {
      if (labels[i + k] != labels[j + k]) same++;
      if (labels[i + k] != _swap[labels[j + k]]) swap++;
    }
    bad += math.min(same, swap);
    tot += l;
  }
  return tot > 0 ? bad / tot : 0.0;
}

_Stats _describe(ArrangeSong song, List<DuetLabel> labels, ArrangeRules r) {
  final dur = song.dur, n = labels.length;
  final (a, b, ab) = _seconds(labels, dur);
  final tot = dur.fold(0.0, (x, y) => x + y);
  final solo = <double>[], innerSolo = <double>[];
  var start = 0;
  for (var i = 1; i <= n; i++) {
    if (i == n || labels[i] != labels[start]) {
      if (labels[start] != DuetLabel.ab) {
        var s = 0.0;
        for (var k = start; k < i; k++) {
          s += dur[k];
        }
        solo.add(s);
        if (start > 0 && i < n) innerSolo.add(s);
      }
      start = i;
    }
  }
  final mid = _halfMid(dur);
  var halfBalance = 0.0;
  for (final (s0, s1) in [(0, mid), (mid, n)]) {
    final (ha, hb, _) = _seconds(labels, dur, s0, s1);
    halfBalance = math.max(halfBalance, (ha - hb).abs() / math.max(1e-6, ha + hb));
  }
  final balance = (a - b).abs() / math.max(1e-6, a + b);
  final abShare = ab / math.max(1e-6, tot);
  final shortSolo = innerSolo.where((s) => s < r.minSoloS).length;
  final maxSolo = solo.isEmpty ? 0.0 : solo.reduce(math.max);
  final problems = <String>[
    if (balance > 2 * r.balanceTol) 'balance',
    if (!(r.abLo - 0.05 <= abShare && abShare <= r.abHi + 0.05)) 'ab_share',
    if (shortSolo > 0) 'short_solo',
    if (halfBalance > r.halfTol && tot >= 8 * r.minSoloS) 'half_balance',
    if (maxSolo > 2 * r.maxSoloS) 'long_solo',
  ];
  return _Stats(balance, abShare, shortSolo, maxSolo, halfBalance, 1.0 - _inconsistency(song, labels), problems);
}

/// Picks the AB weight (chorus share in range), then the A/B weight.
List<DuetLabel> _tune(ArrangeSong song, Float64List pAb, ArrangeRules r) {
  final dur = song.dur;
  final n = pAb.length, mid = _halfMid(dur);
  double bal(List<DuetLabel> lab, [int s0 = 0, int? s1]) {
    final (a, b, _) = _seconds(lab, dur, s0, s1);
    return (a - b) / math.max(1e-6, a + b);
  }

  List<DuetLabel> balanced(double mu) {
    var lo = -r.lamRange, hi = r.lamRange;
    (double, List<DuetLabel>)? best;
    for (var k = 0; k < r.lamIters; k++) {
      final lam = (lo + hi) / 2;
      final lab = _solve(song, pAb, r, _Lam.one(lam), mu);
      final b = bal(lab);
      if (best == null || b.abs() < best.$1.abs()) best = (b, lab);
      if (b.abs() <= r.balanceTol) break;
      if (b > 0) {
        lo = lam;
      } else {
        hi = lam;
      }
    }
    return best!.$2;
  }

  List<DuetLabel> balancedHalves(double mu) {
    var lv = [0.0, 0.0];
    (double, List<DuetLabel>, List<double>)? best;
    for (var round = 0; round < 3; round++) {
      for (final h in [0, 1]) {
        var lo = -r.lamRange, hi = r.lamRange;
        for (var k = 0; k < r.lamIters; k++) {
          final v = (lo + hi) / 2;
          final cand = h == 1 ? [lv[0], v] : [v, lv[1]];
          final lab = _solve(song, pAb, r, _Lam.halves(cand[0], cand[1], mid), mu);
          final b0 = bal(lab, 0, mid), b1 = bal(lab, mid, n);
          final sc = math.max(b0.abs(), b1.abs());
          if (best == null || sc < best.$1) best = (sc, lab, cand);
          final bh = h == 1 ? b1 : b0;
          if (bh.abs() <= r.balanceTol) break;
          if (bh > 0) {
            lo = v;
          } else {
            hi = v;
          }
        }
        lv = best!.$3;
      }
      if (best!.$1 <= r.balanceTol) break;
    }
    return best!.$2;
  }

  final pick = r.splitHalves ? balancedHalves : balanced;
  final tot = dur.fold(0.0, (a, b) => a + b);
  var lab = pick(0.0);
  var share = _seconds(lab, dur).$3 / tot;
  if (share > r.abHi || share < r.abLo) {
    var (lo, hi) = share > r.abHi ? (0.0, r.muRange) : (-r.muRange, 0.0);
    for (var k = 0; k < r.muIters; k++) {
      final mu = (lo + hi) / 2;
      lab = pick(mu);
      share = _seconds(lab, dur).$3 / tot;
      if (r.abLo <= share && share <= r.abHi) break;
      if (share > r.abHi) {
        lo = mu;
      } else {
        hi = mu;
      }
    }
  }
  return lab;
}

/// Fallback: sections alternate A / B; lines likely sung together are AB.
List<DuetLabel> _template(ArrangeSong song, Float64List pAb) {
  final out = <DuetLabel>[];
  var who = DuetLabel.a;
  for (var i = 0; i < pAb.length; i++) {
    if (i > 0 && song.sections[i] != song.sections[i - 1]) who = who == DuetLabel.a ? DuetLabel.b : DuetLabel.a;
    out.add(pAb[i] > 0.5 ? DuetLabel.ab : who);
  }
  return out;
}

int _cmpScore((int, double) a, (int, double) b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2);

bool _sameList(List<DuetLabel> a, List<DuetLabel> b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Greedy fine-tuning after the search (arrange.py `repair`).
List<DuetLabel> _repair(ArrangeSong song, List<DuetLabel> labels, ArrangeRules r, [int rounds = 30]) {
  final sw = _switchCosts(song, r);
  ((int, double), List<String>) score(List<DuetLabel> lab) {
    final st = _describe(song, lab, r);
    var c = 0.0;
    for (var i = 1; i < lab.length; i++) {
      if (lab[i] != lab[i - 1]) c += sw[i];
    }
    var v = st.balance + r.halfWeight * st.halfBalance + 0.02 * c;
    if (r.consistencyWeight != 0) v += r.consistencyWeight * (1.0 - st.consistency);
    return ((st.problems.length, v), st.problems);
  }

  var cur = [...labels];
  var (cs, cprob) = score(cur);
  for (var round = 0; round < rounds; round++) {
    ((int, double), List<DuetLabel>)? best;
    void consider((int, double) c, List<DuetLabel> cand) {
      if (_cmpScore(c, cs) < 0 && (best == null || _cmpScore(c, best!.$1) < 0)) best = (c, cand);
    }

    for (var i = 1; i < cur.length; i++) {
      final a = cur[i - 1], b = cur[i];
      if (a == b || a == DuetLabel.ab || b == DuetLabel.ab) continue;
      final c1 = [...cur]..[i - 1] = b;
      consider(score(c1).$1, c1);
      final c2 = [...cur]..[i] = a;
      consider(score(c2).$1, c2);
    }
    if (r.consistencyWeight != 0) {
      for (final (i, j, l) in song.repeatPairs) {
        for (final (src, dst) in [(i, j), (j, i)]) {
          for (final swap in [false, true]) {
            final cand = [...cur];
            for (var k = 0; k < l; k++) {
              cand[dst + k] = swap ? _swap[cur[src + k]]! : cur[src + k];
            }
            if (_sameList(cand, cur)) continue;
            final (c, prob) = score(cand);
            if (prob.every(cprob.contains)) consider(c, cand);
          }
        }
      }
    }
    if (cs.$1 > 0) {
      var start = 0;
      for (var i = 1; i <= cur.length; i++) {
        if (i < cur.length && cur[i] == cur[start]) continue;
        for (final y in _labels) {
          if (y == cur[start]) continue;
          final cand = [...cur]..fillRange(start, i, y);
          final (c, prob) = score(cand);
          final fixes = c.$1 < cs.$1 && prob.every(cprob.contains);
          if (fixes && (best == null || _cmpScore(c, best!.$1) < 0)) best = (c, cand);
        }
        start = i;
      }
    }
    final b = best;
    if (b == null) break;
    cs = b.$1;
    cur = b.$2;
    cprob = _describe(song, cur, r).problems;
  }
  return cur;
}

/// Last resort when the two singers are still uneven: give any stretch of
/// up to [maxLen] lines another part, keeping the best change.
List<DuetLabel> _rebalance(ArrangeSong song, List<DuetLabel> labels, ArrangeRules r, [int rounds = 30, int maxLen = 12]) {
  final sw = _switchCosts(song, r);
  List<double> key(List<DuetLabel> lab) {
    final st = _describe(song, lab, r);
    var c = 0.0;
    for (var i = 1; i < lab.length; i++) {
      if (lab[i] != lab[i - 1]) c += sw[i];
    }
    var v = st.balance + r.halfWeight * st.halfBalance + 0.02 * c;
    if (r.consistencyWeight != 0) v += r.consistencyWeight * (1.0 - st.consistency);
    final p = st.problems;
    return [p.contains('balance') ? 1 : 0, p.contains('ab_share') ? 1 : 0, p.length.toDouble(), st.balance > r.balanceTol ? 1 : 0, v];
  }

  int cmp(List<double> a, List<double> b) {
    for (var k = 0; k < a.length; k++) {
      final c = a[k].compareTo(b[k]);
      if (c != 0) return c;
    }
    return 0;
  }

  var cur = [...labels];
  var cs = key(cur);
  final n = cur.length;
  for (var round = 0; round < rounds; round++) {
    (List<double>, List<DuetLabel>)? best;
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j <= math.min(n, i + maxLen); j++) {
        for (final y in _labels) {
          var all = true;
          for (var k = i; k < j; k++) {
            if (cur[k] != y) {
              all = false;
              break;
            }
          }
          if (all) continue;
          final cand = [...cur]..fillRange(i, j, y);
          final c = key(cand);
          if (cmp(c, cs) < 0 && (best == null || cmp(c, best.$1) < 0)) best = (c, cand);
        }
      }
    }
    if (best == null) break;
    cs = best.$1;
    cur = best.$2;
  }
  return cur;
}

class _Result {
  _Result(this.labels, this.stats, this.method);
  final List<DuetLabel> labels;
  final _Stats stats;
  final String method;
}

(int, double) _key(_Stats st) => (st.problems.length, st.balance + 0.3 * st.halfBalance);

_Result _search(ArrangeSong song, Float64List pAb, ArrangeRules r) {
  _Result? res;
  var cur = r;
  final tot = song.dur.fold(0.0, (a, b) => a + b);
  for (var k = 0; k < r.maxAttempts; k++) {
    final lab = _repair(song, _tune(song, pAb, cur), cur);
    final st = _describe(song, lab, r);
    if (res == null || _cmpScore(_key(st), _key(res.stats)) < 0) res = _Result(lab, st, k > 0 ? 'dp+adjust' : 'dp');
    if (st.problems.isEmpty) break;
    var next = cur;
    for (final p in st.problems) {
      next = next.escalate(p, tot);
    }
    cur = next;
  }
  return res!;
}

/// The parts of [song] from the chorus model's [pAb] per line, and how they
/// were found (`dp`, `dp+adjust`, `dp+relax`, `template`, `+rebalance`).
({List<DuetLabel> labels, String method, List<String> problems}) arrangeDuet(ArrangeSong song, Float64List pAb, [ArrangeRules r = const ArrangeRules()]) {
  var res = _search(song, pAb, r);
  var used = r, rr = r;
  for (var k = 0; k < 2; k++) {
    if (res.stats.problems.isEmpty) break;
    rr = rr.relax();
    final r2 = _search(song, pAb, rr);
    if (r2.stats.problems.length < res.stats.problems.length) {
      res = _Result(r2.labels, r2.stats, 'dp+relax');
      used = rr;
    }
  }
  if (res.stats.problems.isNotEmpty) {
    final t = _template(song, pAb);
    final ts = _describe(song, t, r);
    if (ts.problems.length < res.stats.problems.length) res = _Result(t, ts, 'template');
  }
  if (res.stats.problems.contains('balance')) {
    final rb = res.method == 'template' ? r : used;
    final lab = _rebalance(song, res.labels, rb);
    final st = _describe(song, lab, rb);
    if (!st.problems.contains('balance') || st.balance < res.stats.balance) res = _Result(lab, st, '${res.method}+rebalance');
  }
  return (labels: res.labels, method: res.method, problems: res.stats.problems);
}

/// The two models and their settings (the repo's config.json).
class DuetArrangerModels {
  DuetArrangerModels({required this.chorus, required this.switchModel, required this.switchBaseRate});

  final TreeEnsemble chorus;
  final TreeEnsemble? switchModel;
  final double switchBaseRate;

  /// From the bytes of chorus.onnx, switch.onnx and the decoded config.json;
  /// refuses a model trained on other features than these.
  factory DuetArrangerModels.load(Uint8List chorus, Uint8List? switchOnnx, Map<String, dynamic> config) {
    bool same(Object? a, List<String> b) => a is List && a.length == b.length && [for (var i = 0; i < b.length; i++) a[i] == b[i]].every((x) => x);
    if (!same(config['features'], arrangeFeatures)) throw const FormatException('duet-arranger: the chorus model reads other features');
    final hasSwitch = config['switch_features'] != null && switchOnnx != null;
    if (hasSwitch && !same(config['switch_features'], arrangeSwitchFeatures)) throw const FormatException('duet-arranger: the switch model reads other features');
    return DuetArrangerModels(
      chorus: TreeEnsemble.parse(chorus),
      switchModel: hasSwitch ? TreeEnsemble.parse(switchOnnx) : null,
      switchBaseRate: (config['switch_base_rate'] as num?)?.toDouble() ?? 0.25,
    );
  }

  /// The parts of [song] (lines with their timing).
  ({List<DuetLabel> labels, String method, List<String> problems}) arrange(ArrangeSong song) {
    final x = arrangeLineFeatures(song);
    // As onnxruntime gives them: float32.
    Float64List f32(Float64List p) => Float64List.fromList(Float32List.fromList(p));
    final pAb = f32(chorus.predict(x, song.length));
    final sw = switchModel;
    var r = const ArrangeRules();
    if (sw != null && song.length >= 2) {
      final p = f32(sw.predict(arrangeBoundaryFeatures(song, x), song.length - 1));
      song.pSwitch = Float64List.fromList([0.0, ...p]);
      r = r.copyWith(switchBaseRate: switchBaseRate);
    }
    return arrangeDuet(song, pAb, r);
  }
}
