// Duet parts: the plan's spans and the notes each singer is judged on, and
// how a song's plan is worked out and kept (the split itself is tested
// against arrange.py in duet_arranger_test.dart).
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/app_paths.dart';
import 'package:karaoke_battle/services/downloader.dart';
import 'package:karaoke_battle/services/model_registry.dart';
import 'package:karaoke_battle/services/song_library.dart';
import 'package:karaoke_battle/state/duet_arranger.dart';
import 'package:karaoke_battle/state/duet_parts.dart';
import 'package:karaoke_battle/state/lyrics.dart';
import 'package:karaoke_battle/state/song_data.dart';
import 'package:karaoke_battle/state/tree_ensemble.dart';

const a = DuetPart.a, b = DuetPart.b, c = DuetPart.both;

/// Lines of 4 s with 0.5 s between, starting at [from]; a gap of 8 s
/// between [texts] groups.
List<LyricLine> song(List<List<String>> sections) {
  final out = <LyricLine>[];
  var t = 10.0;
  for (final sec in sections) {
    for (final text in sec) {
      out.add(LyricLine(t, t + 4, text));
      t += 4.5;
    }
    t += 8;
  }
  return out;
}

const verse1 = ['走在無人的街道上', '路燈一盞一盞亮起', '想起那年夏天的你', '笑著說要去遠方'];
const verse2 = ['翻開泛黃的日記本', '字跡早已模糊不清', '窗外下著綿綿細雨', '我還在原地等待'];
const chorus3 = ['我們唱吧大聲唱吧', '把所有煩惱都忘掉', '直到天亮也不停'];

/// [verse1, chorus3, verse2, chorus3] split by hand.
final plan14 = DuetPlan(parts: [a, b, a, b, a, b, c, a, b, a, b, a, b, c]);

void main() {
  final lines = song([verse1, chorus3, verse2, chorus3]);

  test('a singer sings their own lines and the together ones', () {
    expect(plan14.linesOf(a), [0, 2, 4, 6, 7, 9, 11, 13]);
    expect(plan14.linesOf(b), [1, 3, 5, 6, 8, 10, 12, 13]);
    expect(c.sungBy(a) && c.sungBy(b), isTrue);
  });

  test('the parts over time join a part\'s lines', () {
    final lines = song([verse1, chorus3, verse2, chorus3]);
    final spans = plan14.spans(lines);
    expect([for (final x in spans.take(7)) x.part], [a, b, a, b, a, b, c]);
    expect(spans.first.start, lines.first.start);
  });

  test('a part is judged without the other part\'s notes', () {
    final lines = song([verse1, chorus3, verse2, chorus3]);
    final plan = plan14;
    // One note in the middle of each line, and one between lines.
    final notesJson = {
      'notes': [
        for (final l in lines) {'onset': l.start + 1, 'offset': l.start + 3, 'pitch': 60},
        {'onset': 5.0, 'offset': 6.0, 'pitch': 62},
      ],
      'excluded_spans': [
        [1.0, 2.0],
      ],
    };
    final notes = NoteList.fromJson(notesJson);
    final drop = partnerNotes(notes, lines, plan, a);
    // B's lines (1, 3, 5 ...) go; A's, the together line and the stray note stay.
    final dropped = {for (final n in drop) lines.indexWhere((l) => l.start + 1 == notes.onset[n])};
    expect(dropped, {for (var i = 0; i < lines.length; i++) if (plan.parts[i] == b) i});
    final j = duetNotesJson(notesJson, lines, plan, a);
    expect((j['notes'] as List).length, (notesJson['notes'] as List).length - drop.length);
    expect((j['excluded_spans'] as List).length, 1 + drop.length);
    expect(j['duet'], 'a');
    // The other part's lines are left out of the reference and the take.
    expect(j['duet_spans'], [
      for (final x in plan.spans(lines))
        if (x.part == b) [x.start, x.end],
    ]);
    expect(partnerNotes(notes, lines, plan, b).intersection(drop), isEmpty);
  });

  group('a song\'s plan', () {
    late Directory tmp;
    late ModelStore models;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('duet_plan');
      models = ModelStore(AppPaths.forTest(tmp.path), downloader: _NoNetwork());
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    test('no lyrics, no parts', () async {
      expect((await loadDuetPlan(models, SongFiles(tmp.path), const [])).length, 0);
    });

    test('a kept plan is used while the lyrics and the model are the same', () async {
      final files = SongFiles(tmp.path);
      final key = jsonEncode([ModelRegistry.duetArranger.revision, for (final l in lines) [l.start, l.end, l.text]]);
      File('${tmp.path}/duet_plan.json').writeAsStringSync(jsonEncode({'key': key, 'method': 'dp', 'parts': [for (final p in plan14.parts) p.name]}));
      // Kept: no model needed (none is installed here).
      final plan = await loadDuetPlan(models, files, lines);
      expect(plan.parts, plan14.parts);
      expect(plan.method, 'dp');
      // Other lyrics: worked out again, which needs the model (downloads
      // are refused here).
      final moved = [for (final l in lines) LyricLine(l.start + 1, l.end + 1, l.text)];
      await expectLater(loadDuetPlan(models, files, moved), throwsA(anything));
    });

    test('a plan is worked out in the background and kept, whatever the caller holds', () async {
      // A stand-in for the model: the tiny tree as the chorus model, no
      // switch model, installed under its own spec.
      final tiny = File('test/fixtures/duet/tiny_tree.onnx').readAsBytesSync();
      final config = utf8.encode(jsonEncode({'features': arrangeFeatures}));
      final spec = ModelSpec(id: 'duet-test', repo: 'x/y', title: 't', license: 'MIT', files: [
        ModelFile('chorus.onnx', tiny.length, ''),
        ModelFile('switch.onnx', tiny.length, ''),
        ModelFile('config.json', config.length, ''),
      ]);
      Directory(models.dirOf(spec)).createSync(recursive: true);
      File(models.pathOf(spec, 'chorus.onnx')).writeAsBytesSync(tiny);
      File(models.pathOf(spec, 'switch.onnx')).writeAsBytesSync(tiny);
      File(models.pathOf(spec, 'config.json')).writeAsBytesSync(config);
      // The caller's callback holds something no isolate can take.
      final unsendable = ReceivePort();
      addTearDown(unsendable.close);
      final plan = await loadDuetPlan(models, SongFiles(tmp.path), lines, spec: spec, onDownload: (_) => unsendable.sendPort.send(null));
      expect(plan.length, lines.length);
      final kept = jsonDecode(File('${tmp.path}/duet_plan.json').readAsStringSync()) as Map<String, dynamic>;
      expect(kept['parts'], [for (final p in plan.parts) p.name]);
    });

    test('lines without words follow the line before; too few lines are sung together', () {
      // Any tree model will do for the shape of the result.
      final m = DuetArrangerModels(chorus: TreeEnsemble.parse(File('test/fixtures/duet/tiny_tree.onnx').readAsBytesSync()), switchModel: null, switchBaseRate: 0.25);
      final withGaps = [...lines.take(5), const LyricLine(33, 34, '  '), ...lines.skip(5)];
      final plan = planDuet(m, withGaps);
      expect(plan.length, withGaps.length);
      expect(plan.parts[5], plan.parts[4]);
      expect(plan.parts.toSet().length, greaterThan(1));
      final few = planDuet(m, [...lines.take(3), const LyricLine(40, 41, '')]);
      expect(few.parts, everyElement(c));
    });
  });
}

/// Refuses every download.
class _NoNetwork extends Downloader {
  final urls = <Uri>[];
  @override
  Future<void> download(Uri url, String destPath, {String? sha256, void Function(DownloadProgress)? onProgress, Future<void>? cancel, Map<String, String>? headers}) async {
    urls.add(url);
    throw const SocketException('no network in tests');
  }
}
