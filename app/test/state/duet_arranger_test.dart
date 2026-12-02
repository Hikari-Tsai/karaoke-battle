// The Duet Arranger port gives the same features and the same parts as the
// model's python/arrange.py (fixture: made-up lyrics run through arrange.py
// with the published models; their outputs are fixed inputs here, so the
// models themselves are not needed).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/state/duet_arranger.dart';

void main() {
  final cases = jsonDecode(File('test/fixtures/duet/arranger_cases.json').readAsStringSync()) as List;
  ArrangeSong songOf(Map c) => ArrangeSong(
        [for (final t in c['texts'] as List) t as String],
        [for (final v in c['starts'] as List) (v as num).toDouble()],
        [for (final v in c['ends'] as List) (v as num).toDouble()],
      );
  String code(DuetLabel l) => switch (l) { DuetLabel.a => 'A', DuetLabel.b => 'B', DuetLabel.ab => 'AB' };

  test('the models\' inputs are computed as in arrange.py', () {
    for (final c in cases.cast<Map>()) {
      final song = songOf(c);
      final x = arrangeLineFeatures(song);
      final want = c['X'] as List;
      for (var i = 0; i < song.length; i++) {
        for (var k = 0; k < arrangeFeatures.length; k++) {
          expect(x[i * arrangeFeatures.length + k], closeTo(((want[i] as List)[k] as num).toDouble(), 1e-5), reason: '${arrangeFeatures[k]} of line $i');
        }
      }
      final wantB = c['Xb'] as List?;
      if (wantB == null) continue;
      final xb = arrangeBoundaryFeatures(song, x);
      final w = arrangeSwitchFeatures.length;
      for (var i = 0; i < song.length - 1; i++) {
        for (var k = 0; k < w; k++) {
          final v = (wantB[i] as List)[k];
          final got = xb[i * w + k];
          if (v == null) {
            expect(got.isNaN, isTrue, reason: '${arrangeSwitchFeatures[k]} of break $i');
          } else {
            expect(got, closeTo((v as num).toDouble(), 1e-5), reason: '${arrangeSwitchFeatures[k]} of break $i');
          }
        }
      }
    }
  });

  test('the search picks the parts arrange.py picks, through every fallback', () {
    final methods = <String>{};
    for (final c in cases.cast<Map>()) {
      final song = songOf(c)..pSwitch = Float64List.fromList([for (final v in c['p_sw'] as List) (v as num).toDouble()]);
      final pAb = Float64List.fromList([for (final v in c['p_ab'] as List) (v as num).toDouble()]);
      final res = arrangeDuet(song, pAb, const ArrangeRules().copyWith(switchBaseRate: (c['switch_base_rate'] as num).toDouble()));
      expect(res.labels.map(code).toList(), c['labels'], reason: '${song.length} lines');
      expect(res.method, c['method']);
      methods.add(res.method);
    }
    expect(methods, containsAll(['dp', 'dp+adjust', 'dp+relax', 'dp+rebalance']));
  });

  test('models trained on other features are refused', () {
    final bytes = File('test/fixtures/duet/tiny_tree.onnx').readAsBytesSync();
    expect(() => DuetArrangerModels.load(bytes, null, {'features': ['x']}), throwsFormatException);
  });
}
