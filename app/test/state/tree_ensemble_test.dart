// A scikit-learn tree ensemble read from its ONNX file gives what
// onnxruntime gives (fixture: a tiny model made like Duet Arranger's, with
// missing values, and onnxruntime's output for it).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/state/tree_ensemble.dart';

void main() {
  test('the trees give onnxruntime\'s probabilities, NaN as missing', () {
    final model = TreeEnsemble.parse(File('test/fixtures/duet/tiny_tree.onnx').readAsBytesSync());
    final fx = jsonDecode(File('test/fixtures/duet/tiny_tree.json').readAsStringSync()) as Map<String, dynamic>;
    final rows = fx['x'] as List;
    final x = Float32List.fromList([
      for (final r in rows)
        for (final v in r as List) v == null ? double.nan : (v as num).toDouble(),
    ]);
    expect(x.where((v) => v.isNaN), isNotEmpty);
    final p = model.predict(x, rows.length);
    for (var i = 0; i < rows.length; i++) {
      expect(p[i], closeTo((fx['p'] as List)[i] as num, 1e-6), reason: 'row $i');
    }
  });

  test('a file without a tree ensemble is refused', () {
    expect(() => TreeEnsemble.parse(Uint8List.fromList([0x3a, 0x00])), throwsA(isA<TreeEnsembleFormatException>()));
  });
}
