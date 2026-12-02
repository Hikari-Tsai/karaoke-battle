// A scikit-learn tree ensemble exported to ONNX (skl2onnx): one
// `ai.onnx.ml` TreeEnsembleClassifier with two classes. The trees are read
// straight from the .onnx file and evaluated here, so these small models
// need neither the inference runtime nor the engine (they run in tests and
// isolates too). Matches onnxruntime: float32 inputs, NaN as missing, the
// leaf weights summed with the base value, then the logistic function.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

class TreeEnsembleFormatException implements Exception {
  TreeEnsembleFormatException(this.message);
  final String message;
  @override
  String toString() => 'TreeEnsembleFormatException: $message';
}

class TreeEnsemble {
  TreeEnsemble._(this._roots, this._feature, this._threshold, this._mode, this._missingTrue, this._true, this._false, this._leaf, this._base, this.featureCount);

  // Nodes of all trees in one array; children are indices into it.
  final List<int> _roots;
  final Int32List _feature;
  final Float32List _threshold;
  final Uint8List _mode; // _leafMode or a branch mode
  final Uint8List _missingTrue;
  final Int32List _true, _false;
  final Float64List _leaf; // summed weight of a leaf
  final double _base;

  /// Columns expected per row (one more than the highest feature used).
  final int featureCount;

  static const _leafMode = 0, _leq = 1, _lt = 2, _gte = 3, _gt = 4, _eq = 5, _neq = 6;
  static const _modes = {'LEAF': _leafMode, 'BRANCH_LEQ': _leq, 'BRANCH_LT': _lt, 'BRANCH_GTE': _gte, 'BRANCH_GT': _gt, 'BRANCH_EQ': _eq, 'BRANCH_NEQ': _neq};

  /// P(class 1) for each row of [x] (row-major, [featureCount] columns;
  /// NaN marks a missing value).
  Float64List predict(Float32List x, int rows) {
    final cols = x.length ~/ math.max(1, rows);
    if (rows > 0 && cols < featureCount) throw ArgumentError('rows have $cols values, the model reads $featureCount');
    final out = Float64List(rows);
    for (var r = 0; r < rows; r++) {
      final o = r * cols;
      var score = _base;
      for (final root in _roots) {
        var k = root;
        while (_mode[k] != _leafMode) {
          final v = x[o + _feature[k]];
          final t = _threshold[k];
          final bool go;
          if (v.isNaN) {
            go = _missingTrue[k] == 1;
          } else {
            go = switch (_mode[k]) {
              _leq => v <= t,
              _lt => v < t,
              _gte => v >= t,
              _gt => v > t,
              _eq => v == t,
              _ => v != t,
            };
          }
          k = go ? _true[k] : _false[k];
        }
        score += _leaf[k];
      }
      out[r] = 1 / (1 + math.exp(-score));
    }
    return out;
  }

  /// Reads the ensemble from the bytes of an .onnx file.
  static TreeEnsemble parse(Uint8List bytes) {
    final model = _Proto(bytes);
    Uint8List? graph;
    model.each((f, w, v) {
      if (f == 7 && w == 2) graph = v as Uint8List;
    });
    if (graph == null) throw TreeEnsembleFormatException('no graph');
    Map<String, _Attr>? attrs;
    _Proto(graph!).each((f, w, v) {
      if (f != 1 || w != 2) return;
      String? op;
      final a = <String, _Attr>{};
      _Proto(v as Uint8List).each((f, w, v) {
        if (f == 4 && w == 2) op = utf8.decode(v as Uint8List);
        if (f == 5 && w == 2) {
          final attr = _Attr.parse(v as Uint8List);
          a[attr.name] = attr;
        }
      });
      if (op == 'TreeEnsembleClassifier') attrs = a;
    });
    final at = attrs;
    if (at == null) throw TreeEnsembleFormatException('no TreeEnsembleClassifier');
    List<int> ints(String n) => at[n]?.ints ?? (throw TreeEnsembleFormatException('missing $n'));
    List<double> floats(String n) => at[n]?.floats ?? (throw TreeEnsembleFormatException('missing $n'));
    final post = at['post_transform']?.s ?? 'NONE';
    if (post != 'LOGISTIC') throw TreeEnsembleFormatException('post_transform $post');
    if ((at['classlabels_int64s']?.ints.length ?? 0) != 2) throw TreeEnsembleFormatException('not two classes');
    final treeIds = ints('nodes_treeids'), nodeIds = ints('nodes_nodeids');
    final n = treeIds.length;
    final index = <int, int>{}; // (tree, node) -> position
    int key(int tree, int node) => tree * 1000003 + node;
    for (var i = 0; i < n; i++) {
      index[key(treeIds[i], nodeIds[i])] = i;
    }
    final features = ints('nodes_featureids'), values = floats('nodes_values');
    final modes = at['nodes_modes']?.strings ?? (throw TreeEnsembleFormatException('missing nodes_modes'));
    final trues = ints('nodes_truenodeids'), falses = ints('nodes_falsenodeids');
    final missing = at['nodes_missing_value_tracks_true']?.ints ?? List.filled(n, 0);
    final feature = Int32List(n), tId = Int32List(n), fId = Int32List(n);
    final threshold = Float32List(n);
    final mode = Uint8List(n), missingTrue = Uint8List(n);
    var maxFeature = -1;
    for (var i = 0; i < n; i++) {
      final m = _modes[modes[i]] ?? (throw TreeEnsembleFormatException('mode ${modes[i]}'));
      mode[i] = m;
      if (m == _leafMode) continue;
      feature[i] = features[i];
      maxFeature = math.max(maxFeature, features[i]);
      threshold[i] = values[i];
      missingTrue[i] = missing[i] == 0 ? 0 : 1;
      tId[i] = index[key(treeIds[i], trues[i])] ?? (throw TreeEnsembleFormatException('bad child'));
      fId[i] = index[key(treeIds[i], falses[i])] ?? (throw TreeEnsembleFormatException('bad child'));
    }
    final leaf = Float64List(n);
    final cTree = ints('class_treeids'), cNode = ints('class_nodeids'), cWeight = floats('class_weights');
    final cIds = ints('class_ids');
    // Two classes scored by one value: the weights all go to one class.
    if (cIds.toSet().length > 1) throw TreeEnsembleFormatException('weights for both classes');
    for (var i = 0; i < cTree.length; i++) {
      final k = index[key(cTree[i], cNode[i])] ?? (throw TreeEnsembleFormatException('bad leaf'));
      leaf[k] += cWeight[i];
    }
    final roots = <int>[];
    final seen = <int>{};
    for (var i = 0; i < n; i++) {
      if (seen.add(treeIds[i])) roots.add(index[key(treeIds[i], 0)] ?? (throw TreeEnsembleFormatException('no root')));
    }
    final base = at['base_values']?.floats ?? const <double>[0];
    return TreeEnsemble._(roots, feature, threshold, mode, missingTrue, tId, fId, leaf, base.isEmpty ? 0 : base.first, maxFeature + 1);
  }
}

/// An ONNX AttributeProto: the fields these models use.
class _Attr {
  _Attr(this.name, this.ints, this.floats, this.strings, this.s);
  final String name;
  final List<int> ints;
  final List<double> floats;
  final List<String> strings;
  final String? s;

  static _Attr parse(Uint8List b) {
    var name = '';
    String? s;
    final ints = <int>[], floats = <double>[], strings = <String>[];
    _Proto(b).each((f, w, v) {
      switch ((f, w)) {
        case (1, 2):
          name = utf8.decode(v as Uint8List);
        case (4, 2):
          s = utf8.decode(v as Uint8List);
        case (7, 5):
          floats.add(v as double);
        case (7, 2):
          final d = ByteData.sublistView(v as Uint8List);
          for (var o = 0; o + 4 <= d.lengthInBytes; o += 4) {
            floats.add(d.getFloat32(o, Endian.little));
          }
        case (8, 0):
          ints.add(v as int);
        case (8, 2):
          final p = _Proto(v as Uint8List);
          while (!p.done) {
            ints.add(p.varint());
          }
        case (9, 2):
          strings.add(utf8.decode(v as Uint8List));
      }
    });
    return _Attr(name, ints, floats, strings, s);
  }
}

/// Protocol buffer wire format, just enough to walk messages.
class _Proto {
  _Proto(this._b);
  final Uint8List _b;
  int _o = 0;

  bool get done => _o >= _b.length;

  int varint() {
    var result = 0, shift = 0;
    while (true) {
      final byte = _b[_o++];
      if (shift < 63) result |= (byte & 0x7f) << shift;
      if (byte < 0x80) return result;
      shift += 7;
    }
  }

  /// Calls [f] with (field, wire type, value) for each field: an int for
  /// varints and fixed64, a double for fixed32, bytes for length-delimited.
  void each(void Function(int field, int wire, Object value) f) {
    final d = ByteData.sublistView(_b);
    while (!done) {
      final tag = varint();
      final field = tag >> 3, wire = tag & 7;
      switch (wire) {
        case 0:
          f(field, wire, varint());
        case 1:
          f(field, wire, d.getInt64(_o, Endian.little));
          _o += 8;
        case 2:
          final len = varint();
          f(field, wire, Uint8List.sublistView(_b, _o, _o + len));
          _o += len;
        case 5:
          f(field, wire, d.getFloat32(_o, Endian.little));
          _o += 4;
        default:
          throw TreeEnsembleFormatException('wire type $wire');
      }
    }
  }
}
